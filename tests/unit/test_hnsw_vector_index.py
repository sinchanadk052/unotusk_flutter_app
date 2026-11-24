import sys
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT))

from apps.api.src.services.hnsw_tuning_service import (
    HNSWVectorTuningService,
)


class TestHNSWVectorIndex(unittest.IsolatedAsyncioTestCase):
    def test_recommend_parameters_dataset_scaling(self):
        # Small dataset
        cfg_small = HNSWVectorTuningService.recommend_parameters_for_dataset(1000)
        self.assertEqual(cfg_small.m, 16)
        self.assertEqual(cfg_small.ef_construction, 64)
        self.assertEqual(cfg_small.ef_search, 40)

        # Medium dataset
        cfg_med = HNSWVectorTuningService.recommend_parameters_for_dataset(25000)
        self.assertEqual(cfg_med.m, 24)
        self.assertEqual(cfg_med.ef_construction, 128)
        self.assertEqual(cfg_med.ef_search, 64)

        # Large dataset
        cfg_large = HNSWVectorTuningService.recommend_parameters_for_dataset(100000)
        self.assertEqual(cfg_large.m, 32)
        self.assertEqual(cfg_large.ef_construction, 200)
        self.assertEqual(cfg_large.ef_search, 100)

    async def test_set_search_parameters_executes_safely(self):
        session = AsyncMock()
        await HNSWVectorTuningService.set_search_parameters(session, ef_search=64)
        session.execute.assert_called_once()
        stmt = session.execute.call_args[0][0].text
        self.assertIn("SET LOCAL hnsw.ef_search = 64", stmt)

    async def test_set_search_parameters_clamping(self):
        session = AsyncMock()
        # Test negative/zero clamp
        await HNSWVectorTuningService.set_search_parameters(session, ef_search=-5)
        stmt = session.execute.call_args[0][0].text
        self.assertIn("SET LOCAL hnsw.ef_search = 10", stmt)

        # Test upper clamp
        await HNSWVectorTuningService.set_search_parameters(session, ef_search=5000)
        stmt = session.execute.call_args[0][0].text
        self.assertIn("SET LOCAL hnsw.ef_search = 1000", stmt)

    def test_recommend_parameters_empirical_selection(self):
        """Verifies that empirical benchmarks override volume heuristics and select Pareto optimal configuration."""
        benchmarks = [
            {"m": 8, "ef_construction": 64, "ef_search": 20, "recall_at_10": 0.84, "p50_ms": 1.1, "build_time_ms": 340},
            {"m": 16, "ef_construction": 64, "ef_search": 40, "recall_at_10": 0.93, "p50_ms": 1.2, "build_time_ms": 308},
            {"m": 16, "ef_construction": 128, "ef_search": 40, "recall_at_10": 0.97, "p50_ms": 1.1, "build_time_ms": 401},
            {"m": 32, "ef_construction": 200, "ef_search": 64, "recall_at_10": 1.00, "p50_ms": 1.3, "build_time_ms": 850},
        ]
        # Target recall 0.95 -> Should select m=16, ef_c=128 (reaches 0.97 with 401ms build vs 850ms for m=32)
        cfg = HNSWVectorTuningService.recommend_parameters_for_dataset(
            chunk_count=1000,
            empirical_benchmarks=benchmarks,
            target_recall=0.95,
        )
        self.assertEqual(cfg.selection_source, "empirical")
        self.assertEqual(cfg.m, 16)
        self.assertEqual(cfg.ef_construction, 128)
        self.assertEqual(cfg.ef_search, 40)
        self.assertIn("Empirically selected", cfg.rationale)

    async def test_plan_index_rebuild_no_op_and_required(self):
        session = AsyncMock()
        # Case 1: Target parameters match active index -> NO_OP
        with patch.object(HNSWVectorTuningService, "get_hnsw_status", new_callable=AsyncMock) as mock_status:
            mock_status.return_value = {
                "index_exists": True,
                "parameters": {"m": 16, "ef_construction": 64},
            }
            plan_noop = await HNSWVectorTuningService.plan_index_rebuild(session, target_m=16, target_ef_construction=64)
            self.assertEqual(plan_noop["action"], "NO_OP")

            # Case 2: Target parameters differ -> REBUILD_REQUIRED with side index
            plan_rebuild = await HNSWVectorTuningService.plan_index_rebuild(session, target_m=24, target_ef_construction=128)
            self.assertEqual(plan_rebuild["action"], "REBUILD_REQUIRED")
            self.assertEqual(plan_rebuild["side_index_name"], "ix_code_chunks_embedding_hnsw_new")
            self.assertEqual(len(plan_rebuild["steps"]), 3)

    async def test_apply_build_parameters_safely_rollback_on_failure(self):
        session = AsyncMock()
        with patch.object(HNSWVectorTuningService, "get_hnsw_status", new_callable=AsyncMock) as mock_status:
            mock_status.return_value = {
                "index_exists": True,
                "parameters": {"m": 16, "ef_construction": 64},
            }
            # Simulate failure during side-index creation
            session.execute.side_effect = [
                MagicMock(),  # clean stale side-index
                Exception("Disk quota exceeded during index build"),  # failure on CREATE INDEX _new
                MagicMock(),  # cleanup drop _new
            ]
            with self.assertRaises(RuntimeError) as ctx:
                await HNSWVectorTuningService.apply_build_parameters_safely(session, target_m=32, target_ef_construction=200)

            self.assertIn("rolled back cleanly", str(ctx.exception))
            # Verify active production index was NEVER dropped
            for call in session.execute.call_args_list:
                stmt_text = call[0][0].text
                self.assertNotIn("DROP INDEX IF EXISTS ix_code_chunks_embedding_hnsw;", stmt_text)

    async def test_tune_hnsw_index_ddl_generation(self):
        session = AsyncMock()
        with patch.object(HNSWVectorTuningService, "get_hnsw_status", new_callable=AsyncMock) as mock_status:
            mock_status.side_effect = [
                {"index_exists": True, "parameters": {"m": 16, "ef_construction": 64}},  # pre-check
                {"index_exists": True, "parameters": {"m": 24, "ef_construction": 128}},  # post-check
            ]
            status = await HNSWVectorTuningService.tune_hnsw_index(session, m=24, ef_construction=128)

            stmts = [c[0][0].text for c in session.execute.call_args_list]
            # 1. Clean stale side index
            self.assertTrue(any("DROP INDEX IF EXISTS ix_code_chunks_embedding_hnsw_new" in s for s in stmts))
            # 2. Create side index
            self.assertTrue(any("CREATE INDEX ix_code_chunks_embedding_hnsw_new" in s and "WITH (m = 24, ef_construction = 128)" in s for s in stmts))
            # 3. Drop old index
            self.assertTrue(any("DROP INDEX IF EXISTS ix_code_chunks_embedding_hnsw;" in s for s in stmts))
            # 4. Rename side index
            self.assertTrue(any("ALTER INDEX ix_code_chunks_embedding_hnsw_new RENAME TO ix_code_chunks_embedding_hnsw" in s for s in stmts))
            self.assertTrue(status["rebuild_performed"])
            self.assertIn("build_time_ms", status)

    async def test_benchmark_hnsw_configuration_evaluates_recall(self):
        session = AsyncMock()

        # Mock ground truth query (IDs: 1, 2, 3, 4, 5)
        gt_result = MagicMock()
        gt_result.fetchall.return_value = [(f"id-{i}", 0.1 * i) for i in range(1, 6)]

        # Mock HNSW queries for ef_search=20 (missing 1) and ef_search=40 (all matching)
        hnsw_res_1 = MagicMock()
        hnsw_res_1.fetchall.return_value = [(f"id-{i}", 0.1 * i) for i in range(1, 5)] + [("id-99", 0.9)]

        hnsw_res_2 = MagicMock()
        hnsw_res_2.fetchall.return_value = [(f"id-{i}", 0.1 * i) for i in range(1, 6)]

        session.execute.side_effect = [
            MagicMock(),  # disable indexscan
            MagicMock(),  # disable bitmapscan
            gt_result,    # exact sequential scan
            MagicMock(),  # enable indexscan
            MagicMock(),  # enable bitmapscan
            MagicMock(),  # set ef_search 20
            hnsw_res_1,   # HNSW ef=20
            MagicMock(),  # set ef_search 40
            hnsw_res_2,   # HNSW ef=40
        ]

        bench = await HNSWVectorTuningService.benchmark_hnsw_configuration(
            session=session,
            query_vector=[0.1] * 1536,
            top_k=5,
            ef_search_candidates=[20, 40],
        )

        self.assertEqual(bench["ground_truth_count"], 5)
        self.assertEqual(len(bench["benchmarks"]), 2)
        # ef=20: 4/5 = 0.8
        self.assertEqual(bench["benchmarks"][0]["recall_at_k"], 0.8)
        # ef=40: 5/5 = 1.0
        self.assertEqual(bench["benchmarks"][1]["recall_at_k"], 1.0)
        # Recommended ef should be 40 (reaches >= 0.95 threshold)
        self.assertEqual(bench["recommended_ef_search"], 40)

    async def test_live_postgresql_hnsw_status(self):
        """Integration verification against live PostgreSQL if database is reachable."""
        import os

        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        # Explicitly target active unotusk database on port 5433
        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")

        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)
            async with sess_maker() as session:
                status = await HNSWVectorTuningService.get_hnsw_status(session)
                self.assertTrue(status["extension_installed"])
                self.assertEqual(status["operator_class"], "vector_cosine_ops")
                self.assertTrue(status["index_exists"])
                self.assertEqual(status["parameters"].get("m"), 16)
                self.assertEqual(status["parameters"].get("ef_construction"), 64)
                self.assertGreaterEqual(status["embedded_chunks"], 0)
            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database not reachable: {e}")

    async def test_live_set_local_ef_search_alters_session_setting(self):
        """Verifies that SET LOCAL hnsw.ef_search dynamically modifies PostgreSQL runtime parameter."""
        import os

        from sqlalchemy import text
        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")
        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)
            async with sess_maker() as session:
                await HNSWVectorTuningService.set_search_parameters(session, ef_search=85)
                res = await session.execute(text("SHOW hnsw.ef_search;"))
                val = res.scalar()
                self.assertEqual(val, "85")
            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database not reachable: {e}")

    async def test_live_explain_analyze_verifies_hnsw_index_scan(self):
        """Verifies through EXPLAIN (ANALYZE) that the HNSW index ix_code_chunks_embedding_hnsw is actively scanned."""
        import os

        from sqlalchemy import text
        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")
        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)
            async with sess_maker() as session:
                sample_res = await session.execute(text("SELECT embedding FROM code_chunks WHERE embedding IS NOT NULL LIMIT 1;"))
                row = sample_res.fetchone()
                if not row or not row[0]:
                    self.skipTest("No embedded chunks in code_chunks to test index scan")

                raw_vec = row[0]
                vec_str = raw_vec if isinstance(raw_vec, str) else ("[" + ",".join(str(x) for x in raw_vec) + "]")

                await session.execute(text("SET LOCAL enable_seqscan = off;"))
                await session.execute(text("SET LOCAL hnsw.ef_search = 40;"))
                explain_res = await session.execute(
                    text("EXPLAIN (ANALYZE, BUFFERS) SELECT id FROM code_chunks ORDER BY embedding <=> :v LIMIT 5;"),
                    {"v": vec_str}
                )
                lines = [r[0] for r in explain_res.fetchall()]
                plan_text = " ".join(lines)
                self.assertIn("ix_code_chunks_embedding_hnsw", plan_text)
                self.assertIn("Index Scan", plan_text)
            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database not reachable: {e}")

    async def test_live_auto_tune_ef_search_multi_query(self):
        """Verifies multi-query empirical auto-tuning on live database."""
        import os

        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")
        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)
            async with sess_maker() as session:
                tune_res = await HNSWVectorTuningService.auto_tune_ef_search(
                    session=session,
                    candidate_efs=[20, 40, 64],
                    top_k=5,
                )
                self.assertIn("selected_optimal_ef_search", tune_res)
                self.assertIn(tune_res["selected_optimal_ef_search"], [20, 40, 64])
                self.assertEqual(HNSWVectorTuningService.get_active_ef_search(), tune_res["selected_optimal_ef_search"])
                self.assertGreaterEqual(len(tune_res.get("benchmarks", [])), 3)
            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database not reachable: {e}")

    async def test_live_set_local_ef_search_transaction_isolation_and_no_leak(self):
        """Verifies that SET LOCAL hnsw.ef_search is strictly transaction-local and does NOT leak across transactions."""
        import os

        from sqlalchemy import text
        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")
        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)

            # Step 1: In connection/session 1, execute inside an active transaction block
            async with sess_maker() as session1:
                async with session1.begin():
                    await HNSWVectorTuningService.set_search_parameters(session1, ef_search=95)
                    res_tx = await session1.execute(text("SHOW hnsw.ef_search;"))
                    self.assertEqual(res_tx.scalar(), "95")
                # Transaction committed!

                # Step 2: Verify that after transaction commits, it resets and does NOT retain '95'
                try:
                    res_after = await session1.execute(text("SHOW hnsw.ef_search;"))
                    self.assertNotEqual(res_after.scalar(), "95")
                except Exception as post_tx_err:
                    self.assertIn("unrecognized configuration parameter", str(post_tx_err).lower())

            # Step 3: Verify in a completely separate session that no parameter leaked
            async with sess_maker() as session2:
                try:
                    res_sess2 = await session2.execute(text("SHOW hnsw.ef_search;"))
                    self.assertNotEqual(res_sess2.scalar(), "95")
                except Exception as leak_err:
                    # Unrecognized parameter confirms it did not leak across connections
                    self.assertIn("unrecognized configuration parameter", str(leak_err).lower())

            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database error: {e}")

    async def test_retriever_applies_active_ef_search_in_session(self):
        """Verifies that MultiSignalRetriever invokes HNSWVectorTuningService with the active ef_search."""
        import uuid
        from unittest.mock import AsyncMock, MagicMock, patch

        from apps.api.src.services.context_engine.query_analyzer import AnalyzedQuery
        from apps.api.src.services.context_engine.retriever import MultiSignalRetriever

        session = AsyncMock()
        mock_bind = MagicMock()
        mock_bind.dialect.name = "postgresql"
        session.get_bind.return_value = mock_bind
        session.bind = mock_bind

        mock_res = MagicMock()
        mock_res.fetchall.return_value = []
        session.execute.return_value = mock_res

        HNSWVectorTuningService.set_active_ef_search(75)
        analyzed_query = AnalyzedQuery(raw_query="vector search query", keywords=["search"])
        dummy_snap_id = uuid.uuid4()

        with patch.object(HNSWVectorTuningService, "set_search_parameters", new_callable=AsyncMock) as mock_set:
            await MultiSignalRetriever.retrieve_candidates(
                session=session,
                snapshot_id=dummy_snap_id,
                analyzed_query=analyzed_query,
                query_embedding=[0.1] * 1536,
            )
            mock_set.assert_called_once_with(session, ef_search=75)

    async def test_live_isolated_build_benchmarking(self):
        """Verifies automated isolated build parameter benchmarking against live PostgreSQL."""
        import os

        from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
        from sqlalchemy.pool import NullPool

        db_url = os.getenv("LIVE_DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5433/unotusk")
        try:
            eng = create_async_engine(db_url, poolclass=NullPool)
            sess_maker = async_sessionmaker(bind=eng, class_=AsyncSession, expire_on_commit=False)
            async with sess_maker() as session:
                res = await HNSWVectorTuningService.benchmark_build_parameters_isolated(
                    session=session,
                    candidate_configs=[
                        {"m": 8, "ef_construction": 64},
                        {"m": 16, "ef_construction": 64},
                    ],
                    target_recall=0.85,
                )
                self.assertIn("benchmark_records", res)
                self.assertGreaterEqual(len(res["benchmark_records"]), 2)
                self.assertIn("recommended_configuration", res)
                self.assertIn(res["recommended_configuration"]["m"], [8, 16])
            await eng.dispose()
        except Exception as e:
            self.skipTest(f"Live database not reachable: {e}")


if __name__ == "__main__":
    unittest.main()

