import uuid
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from httpx import ASGITransport, AsyncClient

from apps.api.src.api.dependencies.database import get_db
from apps.api.src.main import app
from apps.api.src.models.repository import Repository
from apps.api.src.workers.dispatcher import TaskDispatcher


@pytest.fixture(autouse=True)
def mock_db_dependency():
    mock_session = AsyncMock()
    mock_session.add = MagicMock()
    mock_result = MagicMock()
    mock_result.scalar_one_or_none.return_value = None
    mock_session.execute.return_value = mock_result
    mock_session.commit.return_value = None

    async def _get_db():
        yield mock_session

    app.dependency_overrides[get_db] = _get_db
    yield mock_session
    app.dependency_overrides.clear()


@pytest.mark.asyncio
async def test_webhook_ping_event():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.post(
            "/api/v1/webhooks/github",
            headers={"X-GitHub-Event": "ping"},
            json={"zen": "Non-blocking is better than blocking."},
        )
        assert res.status_code == 202
        data = res.json()
        assert data["status"] == "pong"
        assert "Non-blocking" in data["zen"]


@pytest.mark.asyncio
async def test_webhook_push_event_unregistered_repo():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.post(
            "/api/v1/webhooks/github",
            headers={"X-GitHub-Event": "push"},
            json={
                "repository": {"full_name": "unknown-org/unknown-repo"},
                "ref": "refs/heads/main",
                "before": "0000000000000000000000000000000000000000",
                "after": "1111111111111111111111111111111111111111",
                "commits": [],
            },
        )
        assert res.status_code == 202
        data = res.json()
        assert data["status"] == "ignored"
        assert "not registered" in data["reason"]


@pytest.mark.asyncio
async def test_webhook_push_event_registered_repo_dispatches_incremental(mock_db_dependency):
    # Setup registered repository in mock DB
    fake_repo = Repository(
        id=uuid.uuid4(),
        project_id=uuid.uuid4(),
        name="billing-service",
        full_name="acme/billing-service",
        default_branch="main",
    )
    mock_result = MagicMock()
    mock_result.scalar_one_or_none.return_value = fake_repo
    mock_db_dependency.execute.return_value = mock_result

    with patch.object(TaskDispatcher, "dispatch_ingestion_task", new_callable=AsyncMock) as mock_dispatch:
        mock_dispatch.return_value = "task-1234"

        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as ac:
            res = await ac.post(
                "/api/v1/webhooks/github",
                headers={"X-GitHub-Event": "push"},
                json={
                    "repository": {"full_name": "acme/billing-service"},
                    "ref": "refs/heads/main",
                    "before": "aaaabbbbcccc1111",
                    "after": "222233334444dddd",
                    "commits": [
                        {
                            "id": "222233334444dddd",
                            "message": "feat(stripe): add webhook signature validation",
                            "author": {"name": "Test Author", "email": "test@acme.com"},
                            "added": ["src/stripe.py"],
                            "modified": ["src/main.py"],
                            "removed": [],
                        }
                    ],
                },
            )
            assert res.status_code == 202
            data = res.json()
            assert data["status"] == "enqueued"
            assert data["event"] == "push"
            assert data["repository"] == "acme/billing-service"
            assert data["commit_count"] == 1
            assert data["before_sha"] == "aaaabbbbcccc1111"
            assert data["after_sha"] == "222233334444dddd"

            # Assert TaskDispatcher was called with incremental task type
            mock_dispatch.assert_awaited_once()
            call_kwargs = mock_dispatch.await_args.kwargs
            assert call_kwargs["task_type"] == "incremental"
            assert call_kwargs["before_sha"] == "aaaabbbbcccc1111"
            assert call_kwargs["after_sha"] == "222233334444dddd"
            assert len(call_kwargs["commits"]) == 1


@pytest.mark.asyncio
async def test_webhook_pull_request_event():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.post(
            "/api/v1/webhooks/github",
            headers={"X-GitHub-Event": "pull_request"},
            json={
                "action": "opened",
                "pull_request": {
                    "number": 42,
                    "base": {"ref": "main"},
                    "head": {"ref": "feature/payments", "sha": "abcdef1234567890"},
                },
                "repository": {"full_name": "acme/billing-service"},
            },
        )
        assert res.status_code == 202
        data = res.json()
        assert data["status"] == "acknowledged"
        assert data["pr_number"] == 42
        assert data["head_ref"] == "feature/payments"


@pytest.mark.asyncio
async def test_gitlab_webhook_ping():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.post(
            "/api/v1/webhooks/gitlab",
            headers={"X-Gitlab-Event": "System Hook"},
            json={"object_kind": "system_hook"},
        )
        assert res.status_code == 202
        data = res.json()
        assert data["status"] == "pong"
        assert data["provider"] == "gitlab"


@pytest.mark.asyncio
async def test_gitlab_webhook_push_registered_repo(mock_db_dependency):
    fake_repo = Repository(
        id=uuid.uuid4(),
        project_id=uuid.uuid4(),
        name="billing-service",
        full_name="acme/billing-service",
        default_branch="main",
    )
    mock_result = MagicMock()
    mock_result.scalar_one_or_none.return_value = fake_repo
    mock_db_dependency.execute.return_value = mock_result

    with patch.object(TaskDispatcher, "dispatch_ingestion_task", new_callable=AsyncMock) as mock_dispatch:
        mock_dispatch.return_value = "task-gitlab-123"

        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as ac:
            res = await ac.post(
                "/api/v1/webhooks/gitlab",
                headers={"X-Gitlab-Event": "Push Hook"},
                json={
                    "object_kind": "push",
                    "project": {"path_with_namespace": "acme/billing-service"},
                    "ref": "refs/heads/main",
                    "before": "gitlabbefore111",
                    "after": "gitlabafter222",
                    "commits": [
                        {
                            "id": "gitlabafter222",
                            "message": "fix: resolve invoice deadlock",
                            "author": {"name": "GitLab Dev", "email": "dev@gitlab.com"},
                            "modified": ["services/invoice.py"],
                        }
                    ],
                },
            )
            assert res.status_code == 202
            data = res.json()
            assert data["status"] == "enqueued"
            assert data["provider"] == "gitlab"
            assert data["event"] == "push"
            assert data["repository"] == "acme/billing-service"
            assert data["commit_count"] == 1
            assert data["before_sha"] == "gitlabbefore111"
            assert data["after_sha"] == "gitlabafter222"

            mock_dispatch.assert_awaited_once()
            call_kwargs = mock_dispatch.await_args.kwargs
            assert call_kwargs["task_type"] == "incremental"
            assert call_kwargs["before_sha"] == "gitlabbefore111"
            assert call_kwargs["after_sha"] == "gitlabafter222"


@pytest.mark.asyncio
async def test_gitlab_webhook_merge_request():
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        res = await ac.post(
            "/api/v1/webhooks/gitlab",
            headers={"X-Gitlab-Event": "Merge Request Hook"},
            json={
                "object_kind": "merge_request",
                "project": {"path_with_namespace": "acme/billing-service"},
                "object_attributes": {
                    "action": "open",
                    "iid": 105,
                    "target_branch": "main",
                    "source_branch": "fix/invoice",
                    "last_commit": {"id": "gitlabmr999"},
                },
            },
        )
        assert res.status_code == 202
        data = res.json()
        assert data["status"] == "acknowledged"
        assert data["provider"] == "gitlab"
        assert data["event"] == "merge_request"
        assert data["pr_number"] == 105
        assert data["base_ref"] == "main"
        assert data["head_ref"] == "fix/invoice"
        assert data["head_sha"] == "gitlabmr999"

