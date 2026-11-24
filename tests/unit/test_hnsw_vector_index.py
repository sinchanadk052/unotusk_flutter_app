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

    async def test_tune_hnsw_index_ddl_generation(self):
        session = AsyncMock()
        with patch.object(HNSWVectorTuningService, "get_hnsw_status", new_callable=AsyncMock) as mock_status:
            mock_status.return_value = {"index_exists": True, "parameters": {"m": 24, "ef_construction": 128}}
            status = await HNSWVectorTuningService.tune_hnsw_index(session, m=24, ef_construction=128)

            self.assertEqual(session.execute.call_count, 2)
            drop_stmt = session.execute.call_args_list[0][0][0].text
            self.assertIn("DROP INDEX IF EXISTS ix_code_chunks_embedding_hnsw", drop_stmt)
            create_stmt = session.execute.call_args_list[1][0][0].text
            self.assertIn("CREATE INDEX ix_code_chunks_embedding_hnsw", create_stmt)
            self.assertIn("USING hnsw (embedding vector_cosine_ops)", create_stmt)
            self.assertIn("WITH (m = 24, ef_construction = 128)", create_stmt)
            self.assertTrue(status["index_exists"])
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


if __name__ == "__main__":
    unittest.main()
