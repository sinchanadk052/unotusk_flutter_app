import logging
import time
import uuid
from typing import Any

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

logger = logging.getLogger("unotusk-hnsw-tuning")


class HNSWIndexConfig:
    def __init__(self, m: int = 16, ef_construction: int = 64, ef_search: int = 40):
        self.m = m
        self.ef_construction = ef_construction
        self.ef_search = ef_search

    def to_dict(self) -> dict[str, int]:
        return {
            "m": self.m,
            "ef_construction": self.ef_construction,
            "ef_search": self.ef_search,
        }


class HNSWVectorTuningService:
    """
    Automated HNSW Vector Index Tuning and Benchmarking Service for PostgreSQL pgvector.

    Provides:
    1. Schema inspection and health diagnostics for `ix_code_chunks_embedding_hnsw`.
    2. Empirical Recall@k and latency benchmarking against exact sequential scan ground truth.
    3. Reproducible parameter tuning (m, ef_construction, ef_search) to optimize query performance.
    4. Transaction-scoped runtime search parameter application via `SET LOCAL hnsw.ef_search`.
    """

    INDEX_NAME = "ix_code_chunks_embedding_hnsw"
    TABLE_NAME = "code_chunks"
    COLUMN_NAME = "embedding"
    OPCLASS = "vector_cosine_ops"

    @classmethod
    async def get_hnsw_status(cls, session: AsyncSession) -> dict[str, Any]:
        """Inspects pgvector extension, table schema, and active HNSW index metadata."""
        status: dict[str, Any] = {
            "extension_installed": False,
            "extension_version": None,
            "index_exists": False,
            "index_name": cls.INDEX_NAME,
            "table_name": cls.TABLE_NAME,
            "column_name": cls.COLUMN_NAME,
            "operator_class": cls.OPCLASS,
            "index_size": None,
            "index_scans": 0,
            "tuples_read": 0,
            "tuples_fetched": 0,
            "parameters": {},
            "total_chunks": 0,
            "embedded_chunks": 0,
        }

        # 1. Extension inspection
        ext_res = await session.execute(
            text("SELECT extversion FROM pg_extension WHERE extname = 'vector';")
        )
        ext_row = ext_res.fetchone()
        if ext_row:
            status["extension_installed"] = True
            status["extension_version"] = ext_row[0]

        # 2. Chunk counts
        cnt_res = await session.execute(
            text("SELECT COUNT(*), COUNT(embedding) FROM code_chunks;")
        )
        cnt_row = cnt_res.fetchone()
        if cnt_row:
            status["total_chunks"] = cnt_row[0]
            status["embedded_chunks"] = cnt_row[1]

        # 3. Index definition
        idx_res = await session.execute(
            text(
                """
                SELECT indexdef
                FROM pg_indexes
                WHERE schemaname = 'public'
                  AND tablename = :tab
                  AND indexname = :idx;
                """
            ),
            {"tab": cls.TABLE_NAME, "idx": cls.INDEX_NAME},
        )
        idx_row = idx_res.fetchone()
        if idx_row:
            status["index_exists"] = True
            status["index_def"] = idx_row[0]

            # Parse m and ef_construction from index definition
            m_val = 16
            ef_c_val = 64
            if "m=" in idx_row[0] or "m =" in idx_row[0]:
                try:
                    part = idx_row[0].split("m=")[1] if "m=" in idx_row[0] else idx_row[0].split("m =")[1]
                    m_val = int(part.split(",")[0].replace("'", "").strip())
                except Exception:
                    pass
            if "ef_construction=" in idx_row[0] or "ef_construction =" in idx_row[0]:
                try:
                    part = idx_row[0].split("ef_construction=")[1] if "ef_construction=" in idx_row[0] else idx_row[0].split("ef_construction =")[1]
                    ef_c_val = int(part.split(")")[0].replace("'", "").strip())
                except Exception:
                    pass
            status["parameters"] = {"m": m_val, "ef_construction": ef_c_val}

        # 4. Index statistics and size
        if status["index_exists"]:
            stat_res = await session.execute(
                text(
                    """
                    SELECT pg_size_pretty(pg_relation_size(c.oid)),
                           s.idx_scan, s.idx_tup_read, s.idx_tup_fetch
                    FROM pg_class c
                    JOIN pg_index i ON i.indexrelid = c.oid
                    JOIN pg_stat_user_indexes s ON s.indexrelid = c.oid
                    WHERE c.relname = :idx;
                    """
                ),
                {"idx": cls.INDEX_NAME},
            )
            stat_row = stat_res.fetchone()
            if stat_row:
                status["index_size"] = stat_row[0]
                status["index_scans"] = stat_row[1] or 0
                status["tuples_read"] = stat_row[2] or 0
                status["tuples_fetched"] = stat_row[3] or 0

        return status

    @classmethod
    async def set_search_parameters(cls, session: AsyncSession, ef_search: int = 40) -> None:
        """
        Applies session/transaction-local `hnsw.ef_search` parameter for the current query.
        Safe, isolated to the transaction, and resets automatically when transaction completes.
        """
        clamped_ef = max(10, min(int(ef_search), 1000))
        try:
            await session.execute(text(f"SET LOCAL hnsw.ef_search = {clamped_ef};"))
        except Exception as e:
            logger.debug("Failed to set LOCAL hnsw.ef_search: %s", e)

    @classmethod
    def recommend_parameters_for_dataset(
        cls,
        chunk_count: int,
        dimension: int = 1536,
    ) -> HNSWIndexConfig:
        """
        Empirically calibrated parameter recommendations based on embedding dimension and dataset volume.
        """
        if chunk_count < 5_000:
            # Small dataset (< 5k chunks)
            return HNSWIndexConfig(m=16, ef_construction=64, ef_search=40)
        elif chunk_count < 50_000:
            # Medium dataset (5k - 50k chunks)
            return HNSWIndexConfig(m=24, ef_construction=128, ef_search=64)
        else:
            # Large enterprise codebase (> 50k chunks)
            return HNSWIndexConfig(m=32, ef_construction=200, ef_search=100)

    @classmethod
    async def benchmark_hnsw_configuration(
        cls,
        session: AsyncSession,
        query_vector: list[float],
        top_k: int = 10,
        ef_search_candidates: list[int] | None = None,
        snapshot_id: uuid.UUID | None = None,
    ) -> dict[str, Any]:
        """
        Benchmarks HNSW query retrieval against exact sequential scan ground truth.
        Computes Recall@k and query latency (ms) across different `ef_search` values.
        """
        if ef_search_candidates is None:
            ef_search_candidates = [20, 40, 64, 100]

        vec_str = f"[{','.join(str(float(x)) for x in query_vector)}]"
        where_clause = "WHERE embedding IS NOT NULL"
        params: dict[str, Any] = {"vec": vec_str, "k": top_k}
        if snapshot_id is not None:
            where_clause += " AND snapshot_id = :snap_id"
            params["snap_id"] = str(snapshot_id)

        # 1. Compute Exact Ground Truth using forced sequential scan
        await session.execute(text("SET LOCAL enable_indexscan = off;"))
        await session.execute(text("SET LOCAL enable_bitmapscan = off;"))

        t0 = time.perf_counter()
        gt_res = await session.execute(
            text(
                f"""
                    SELECT id, (embedding <=> CAST(:vec AS vector)) AS dist
                    FROM code_chunks
                    {where_clause}
                    ORDER BY embedding <=> CAST(:vec AS vector) ASC
                LIMIT :k;
                """
            ),
            params,
        )
        gt_rows = gt_res.fetchall()
        gt_time_ms = (time.perf_counter() - t0) * 1000.0
        ground_truth_ids = [str(r[0]) for r in gt_rows]

        # 2. Re-enable index scans for HNSW evaluation
        await session.execute(text("SET LOCAL enable_indexscan = on;"))
        await session.execute(text("SET LOCAL enable_bitmapscan = on;"))

        results_by_ef: list[dict[str, Any]] = []
        for ef in ef_search_candidates:
            await cls.set_search_parameters(session, ef_search=ef)

            t_start = time.perf_counter()
            hnsw_res = await session.execute(
                text(
                    f"""
                    SELECT id, (embedding <=> CAST(:vec AS vector)) AS dist
                    FROM code_chunks
                    {where_clause}
                    ORDER BY embedding <=> CAST(:vec AS vector) ASC
                    LIMIT :k;
                    """
                ),
                params,
            )
            hnsw_rows = hnsw_res.fetchall()
            lat_ms = (time.perf_counter() - t_start) * 1000.0
            retrieved_ids = [str(r[0]) for r in hnsw_rows]

            # Compute Recall@k
            if ground_truth_ids:
                matches = set(retrieved_ids).intersection(set(ground_truth_ids))
                recall_at_k = len(matches) / float(len(ground_truth_ids))
            else:
                recall_at_k = 1.0

            results_by_ef.append(
                {
                    "ef_search": ef,
                    "recall_at_k": round(recall_at_k, 4),
                    "latency_ms": round(lat_ms, 3),
                    "retrieved_count": len(retrieved_ids),
                }
            )

        # Select best justified trade-off: minimum ef_search achieving >= 0.95 recall
        best_candidate = results_by_ef[0]
        for candidate in results_by_ef:
            if candidate["recall_at_k"] >= 0.95:
                best_candidate = candidate
                break
        else:
            # If none reached 0.95, take highest recall
            best_candidate = max(results_by_ef, key=lambda c: c["recall_at_k"])

        return {
            "ground_truth_count": len(ground_truth_ids),
            "ground_truth_time_ms": round(gt_time_ms, 3),
            "benchmarks": results_by_ef,
            "recommended_ef_search": best_candidate["ef_search"],
            "best_tradeoff": best_candidate,
        }

    @classmethod
    async def tune_hnsw_index(
        cls,
        session: AsyncSession,
        m: int = 16,
        ef_construction: int = 64,
    ) -> dict[str, Any]:
        """
        Recreates or tunes the HNSW vector index with specified build parameters.
        Safe maintenance operation executed within transaction boundary.
        """
        clamped_m = max(4, min(int(m), 128))
        clamped_ef_c = max(16, min(int(ef_construction), 1000))

        t0 = time.perf_counter()
        logger.info(
            "Tuning HNSW index %s with m=%d, ef_construction=%d",
            cls.INDEX_NAME,
            clamped_m,
            clamped_ef_c,
        )

        # Safe drop and recreate
        await session.execute(text(f"DROP INDEX IF EXISTS {cls.INDEX_NAME};"))
        await session.execute(
            text(
                f"""
                CREATE INDEX {cls.INDEX_NAME}
                ON {cls.TABLE_NAME} USING hnsw ({cls.COLUMN_NAME} {cls.OPCLASS})
                WITH (m = {clamped_m}, ef_construction = {clamped_ef_c});
                """
            )
        )
        build_time_ms = (time.perf_counter() - t0) * 1000.0

        status = await cls.get_hnsw_status(session)
        status["build_time_ms"] = round(build_time_ms, 2)
        return status
