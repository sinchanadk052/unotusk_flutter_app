import subprocess
import tempfile
import uuid
from unittest.mock import AsyncMock, MagicMock

import pytest

from apps.api.src.models.repository import Repository
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.services.context_engine.engine import ProjectContextEngine
from apps.api.src.services.ingestion_service import IngestionService
from apps.api.src.services.llm.groq import GroqProvider


@pytest.mark.asyncio
async def test_seed_mock_codebase_extracts_real_commit_metadata():
    """Verifies that seeded repository Git initialization creates real commits and extracts their actual messages."""
    with tempfile.TemporaryDirectory() as td:
        IngestionService.seed_mock_codebase(td, "swastha-yoga", "org/swastha-yoga")

        # Verify real git commits exist
        sha_res = subprocess.run(["git", "rev-parse", "HEAD"], cwd=td, capture_output=True, text=True)
        assert sha_res.returncode == 0
        real_sha = sha_res.stdout.strip()
        assert len(real_sha) == 40

        msg_res = subprocess.run(["git", "log", "-1", "--format=%s", "HEAD"], cwd=td, capture_output=True, text=True)
        assert msg_res.returncode == 0
        real_msg = msg_res.stdout.strip()
        assert real_msg == "feat: add auth middleware and schedule test suite"


@pytest.mark.asyncio
async def test_project_context_engine_grounds_latest_commit_message():
    """Verifies that asking 'what is the latest commit message' retrieves the exact commit and message."""
    snapshot_id = uuid.uuid4()
    repo_id = uuid.uuid4()

    mock_snapshot = MagicMock(spec=RepositorySnapshot)
    mock_snapshot.id = snapshot_id
    mock_snapshot.repository_id = repo_id
    mock_snapshot.commit_sha = "abcdef1234567890abcdef1234567890abcdef12"
    mock_snapshot.branch = "main"

    mock_repo = MagicMock(spec=Repository)
    mock_repo.id = repo_id
    mock_repo.name = "swastha-yoga"
    mock_repo.full_name = "org/swastha-yoga"
    mock_repo.default_branch = "main"
    mock_repo.repo_metadata = {
        "latest_commit_sha": "abcdef1234567890abcdef1234567890abcdef12",
        "latest_commit_message": "feat(core): implement zero-hallucination grounded context",
        "latest_commit_author": "Core Engineer",
        "latest_committed_at": "2026-11-23T12:00:00Z",
        "recent_commits": [
            {
                "sha": "abcdef1234567890abcdef1234567890abcdef12",
                "message": "feat(core): implement zero-hallucination grounded context",
                "author": "Core Engineer",
                "committed_at": "2026-11-23T12:00:00Z",
            }
        ],
    }

    mock_session = AsyncMock()

    # Session execution mocks
    def execute_side_effect(stmt):
        mock_result = MagicMock()
        stmt_str = str(stmt).lower()
        if "from repository_snapshots" in stmt_str:
            mock_result.scalar_one_or_none.return_value = mock_snapshot
        elif "from repositories" in stmt_str:
            mock_result.scalar_one_or_none.return_value = mock_repo
        elif "from code_chunks" in stmt_str:
            mock_result.first.return_value = ("feat(core): implement zero-hallucination grounded context", "abcdef12")
        else:
            mock_result.scalar_one_or_none.return_value = None
            mock_result.first.return_value = None
            mock_result.scalars.return_value.all.return_value = []
        return mock_result

    mock_session.execute = AsyncMock(side_effect=execute_side_effect)

    engine = ProjectContextEngine()

    answer = await engine.investigate(
        session=mock_session,
        snapshot_id=snapshot_id,
        question="what is the latest commit message",
        repository_id=repo_id,
    )

    # 1. Answer content should directly contain the latest commit message and SHA
    assert "feat(core): implement zero-hallucination grounded context" in answer.content
    assert "abcdef12" in answer.content

    # 2. Evidence should include the authoritative commit evidence item
    commit_ev = next((e for e in answer.evidence if e.get("type") == "commit"), None)
    assert commit_ev is not None
    assert commit_ev["commit_message"] == "feat(core): implement zero-hallucination grounded context"
    assert commit_ev["commit_sha"] == "abcdef1234567890abcdef1234567890abcdef12"
    assert commit_ev["relevance"] == 1.0


@pytest.mark.asyncio
async def test_offline_fallback_synthesizes_commit_message_without_defaulting():
    """Verifies that offline synthesis formats commit intelligence instead of claiming no files were found."""
    provider = GroqProvider()

    evidence = [
        {
            "type": "commit",
            "file": "git://main/commit/a760e46b",
            "symbol": "HEAD",
            "commit_sha": "a760e46bc769d4e4c38d3cc8825ce6c8ba00b96f",
            "commit_message": "feat(git): add commit intelligence retrieval",
            "provenance": {
                "author": "Unotusk Engineer",
                "committed_at": "2026-11-23T14:00:00Z",
            },
        }
    ]

    response = provider._generate_offline_grounded_answer(
        question="What is the latest commit message?",
        evidence_items=evidence,
        related_entities=[],
        project_context="",
        confidence="HIGH",
    )

    assert "Latest Commit Intelligence" in response
    assert "feat(git): add commit intelligence retrieval" in response
    assert "a760e46b" in response
    assert "Unotusk Engineer" in response
    assert "no matching files" not in response
