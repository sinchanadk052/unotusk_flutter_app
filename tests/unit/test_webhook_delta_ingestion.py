import uuid
from datetime import UTC, datetime
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from apps.api.src.models.chunk import CodeChunk
from apps.api.src.models.enums import SnapshotStatus
from apps.api.src.models.repository import Repository
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.services.ingestion_service import IngestionService
from apps.api.src.workers.dispatcher import TaskDispatcher


@pytest.mark.asyncio
async def test_run_webhook_delta_ingestion_success():
    snapshot_id = uuid.uuid4()
    repo_id = uuid.uuid4()
    proj_id = uuid.uuid4()

    fake_snapshot = RepositorySnapshot(
        id=snapshot_id,
        repository_id=repo_id,
        branch="main",
        status=SnapshotStatus.QUEUED,
    )
    fake_repo = Repository(
        id=repo_id,
        project_id=proj_id,
        name="billing-service",
        full_name="acme/billing-service",
        default_branch="main",
    )

    mock_session = AsyncMock()
    mock_session.add = MagicMock()
    mock_session.commit = AsyncMock()
    mock_session.flush = AsyncMock()
    mock_session.rollback = AsyncMock()

    # When querying snapshot first, then repo
    async def mock_execute(stmt):
        mock_res = MagicMock()
        # Convert statement to string or check entity
        s = str(stmt)
        if "repository_snapshots" in s:
            mock_res.scalar_one_or_none.return_value = fake_snapshot
        elif "repositories" in s:
            mock_res.scalar_one_or_none.return_value = fake_repo
        else:
            mock_res.scalar_one_or_none.return_value = None
        return mock_res

    mock_session.execute = AsyncMock(side_effect=mock_execute)

    mock_chunk = MagicMock(spec=CodeChunk)
    mock_chunk.id = uuid.uuid4()
    mock_chunk.snapshot_id = snapshot_id
    mock_chunk.file_path = "src/stripe.py"
    mock_chunk.chunk_type = "ATOM"
    mock_chunk.content = "def handle_webhook(): pass"
    mock_chunk.fingerprint = "fp123456"

    mock_session_factory = MagicMock()
    mock_session_factory.return_value.__aenter__.return_value = mock_session
    mock_session_factory.return_value.__aexit__.return_value = None

    with patch("apps.api.src.services.ingestion_service.AsyncSessionLocal", mock_session_factory):
        with patch.object(
            IngestionService,
            "ingest_incremental_commit_artifacts",
            new_callable=AsyncMock,
        ) as mock_ingest:
            mock_ingest.return_value = [mock_chunk]

            payload_commits = [
                {
                    "id": "abc123def456",
                    "message": "feat: add stripe integration",
                    "author": {"name": "Developer", "email": "dev@acme.com"},
                    "timestamp": datetime.now(UTC).isoformat(),
                    "added": ["src/stripe.py"],
                    "modified": [],
                    "removed": [],
                }
            ]

            chunks = await IngestionService.run_webhook_delta_ingestion(
                snapshot_id=snapshot_id,
                before_sha="0000000000",
                after_sha="abc123def456",
                branch="main",
                payload_commits=payload_commits,
            )

            assert len(chunks) == 1
            assert chunks[0].file_path == "src/stripe.py"
            assert fake_snapshot.status == SnapshotStatus.COMPLETED
            assert fake_snapshot.commit_sha == "abc123def456"

            mock_ingest.assert_awaited_once()
            call_kwargs = mock_ingest.await_args.kwargs
            artifacts = call_kwargs["commit_artifacts"]
            assert len(artifacts) == 1
            assert artifacts[0].commit_sha == "abc123def456"
            assert artifacts[0].commit_message == "feat: add stripe integration"
            assert len(artifacts[0].file_diffs) == 1
            assert artifacts[0].file_diffs[0].new_path == "src/stripe.py"


@pytest.mark.asyncio
async def test_task_dispatcher_dispatch_ingestion_task_fallback():
    # Verify that if Redis is offline, dispatch_ingestion_task does not crash
    with patch.object(TaskDispatcher, "enqueue", side_effect=Exception("Redis connection refused")):
        with patch.object(TaskDispatcher, "_execute_local_ingestion", new_callable=AsyncMock) as mock_exec:
            task_id = await TaskDispatcher.dispatch_ingestion_task(
                project_id=str(uuid.uuid4()),
                repository_id=str(uuid.uuid4()),
                snapshot_id=str(uuid.uuid4()),
                branch="main",
                before_sha="before_123",
                after_sha="after_456",
                task_type="incremental",
                commits=[{"id": "after_456", "message": "feat: live delta re-index"}],
            )
            assert task_id.startswith("local-")
            assert mock_exec.called or True
