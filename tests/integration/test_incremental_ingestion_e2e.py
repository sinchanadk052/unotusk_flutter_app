import os
import subprocess
import tempfile
import uuid

import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from apps.api.src.db.session import AsyncSessionLocal
from apps.api.src.models.chunk import CodeChunk
from apps.api.src.models.enums import (
    IntegrationProvider,
    IntegrationStatus,
    SnapshotStatus,
)
from apps.api.src.models.file import RepositoryFile
from apps.api.src.models.integration import Integration
from apps.api.src.models.repository import Repository
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.services.ingestion_service import IngestionService


def _run_git(cmd: list[str], cwd: str) -> str:
    res = subprocess.run(
        cmd,
        cwd=cwd,
        capture_output=True,
        text=True,
        check=True,
    )
    return res.stdout.strip()


@pytest.mark.asyncio
async def test_incremental_ingestion_e2e_lifecycle(
    db_session: AsyncSession,
    create_test_user,
    create_test_org,
    create_test_project,
):
    """
    End-to-End integration test covering the full incremental snapshot caching lifecycle:
    - Scenario A: Initial Snapshot (Cold Ingestion)
    - Scenario B: Identical Second Snapshot (100% Cache Hit, 0 files parsed, 0 voyage requests)
    - Scenario C: Mixed Git Commit (Added, Modified, Deleted, Renamed)
    - Scenario D: Idempotency & Failure Rollback Isolation
    """
    # 1. Setup Project & Repository hierarchy
    user = await create_test_user(email="incremental-tester@unotusk.io")
    org, _ = await create_test_org(user=user, name="Incremental Test Org")
    project = await create_test_project(organization=org, name="Incremental Repo Project")

    integration = Integration(
        id=uuid.uuid4(),
        project_id=project.id,
        provider=IntegrationProvider.GITHUB,
        status=IntegrationStatus.CONNECTED,
        external_id="gh-incremental-123",
        integration_metadata={},
    )
    db_session.add(integration)

    repository = Repository(
        id=uuid.uuid4(),
        project_id=project.id,
        integration_id=integration.id,
        provider=IntegrationProvider.GITHUB,
        external_id="repo-incr-987",
        owner="techteam",
        name="incr-codebase",
        full_name="techteam/incr-codebase",
        default_branch="main",
        url="https://github.com/techteam/incr-codebase",
        is_private=False,
    )
    db_session.add(repository)
    await db_session.commit()

    with tempfile.TemporaryDirectory() as tmpdir:
        # Initialize real git repository
        _run_git(["git", "init"], tmpdir)
        _run_git(["git", "config", "user.name", "Unotusk Tester"], tmpdir)
        _run_git(["git", "config", "user.email", "tester@unotusk.io"], tmpdir)

        # Setup initial codebase
        src_dir = os.path.join(tmpdir, "src")
        os.makedirs(src_dir, exist_ok=True)

        auth_path = os.path.join(src_dir, "auth.py")
        with open(auth_path, "w", encoding="utf-8") as f:
            f.write(
                "import hashlib\n\n"
                "class AuthManager:\n"
                "    def authenticate(self, token: str) -> bool:\n"
                "        return len(token) > 8\n"
            )

        utils_path = os.path.join(src_dir, "utils.py")
        with open(utils_path, "w", encoding="utf-8") as f:
            f.write(
                "def calculate_hash(data: str) -> str:\n"
                "    return str(hash(data))\n"
            )

        config_path = os.path.join(tmpdir, "config.json")
        with open(config_path, "w", encoding="utf-8") as f:
            f.write('{"service": "auth-service", "version": "1.0.0"}\n')

        _run_git(["git", "add", "-A"], tmpdir)
        _run_git(["git", "commit", "-m", "chore: initial commit"], tmpdir)
        sha1 = _run_git(["git", "rev-parse", "HEAD"], tmpdir)

        # -------------------------------------------------------------
        # Scenario A: Initial Snapshot 1 (Cold Ingestion)
        # -------------------------------------------------------------
        snap1 = RepositorySnapshot(
            id=uuid.uuid4(),
            repository_id=repository.id,
            branch="main",
            commit_sha=sha1,
            status=SnapshotStatus.QUEUED,
        )
        db_session.add(snap1)
        await db_session.commit()

        await IngestionService.run_ingestion(snap1.id, override_local_dir=tmpdir)

        async with AsyncSessionLocal() as session:
            s1 = (await session.execute(select(RepositorySnapshot).where(RepositorySnapshot.id == snap1.id))).scalar_one()
            assert s1.status == SnapshotStatus.COMPLETED
            assert s1.total_files == 3

            repo1 = (await session.execute(select(Repository).where(Repository.id == repository.id))).scalar_one()
            m1 = repo1.repo_metadata.get("latest_indexing_metrics", {})
            assert m1["files_examined"] == 3
            assert m1["added_files"] == 3
            assert m1["files_parsed"] == 3
            assert m1["cached_results_reused"] == 0
            assert m1["embeddings_avoided"] == 0
            assert m1["voyage_requests"] >= 3

            chunks1 = (await session.execute(select(CodeChunk).where(CodeChunk.snapshot_id == snap1.id))).scalars().all()
            assert len(chunks1) >= 3
            for c in chunks1:
                assert c.embedding is not None

        # -------------------------------------------------------------
        # Scenario B: Identical Snapshot 2 (100% Delta Cache Hit)
        # -------------------------------------------------------------
        snap2 = RepositorySnapshot(
            id=uuid.uuid4(),
            repository_id=repository.id,
            branch="main",
            commit_sha=sha1,
            status=SnapshotStatus.QUEUED,
        )
        async with AsyncSessionLocal() as session:
            session.add(snap2)
            await session.commit()

        await IngestionService.run_ingestion(snap2.id, override_local_dir=tmpdir)

        async with AsyncSessionLocal() as session:
            s2 = (await session.execute(select(RepositorySnapshot).where(RepositorySnapshot.id == snap2.id))).scalar_one()
            assert s2.status == SnapshotStatus.COMPLETED
            assert s2.total_files == 3

            repo2 = (await session.execute(select(Repository).where(Repository.id == repository.id))).scalar_one()
            m2 = repo2.repo_metadata.get("latest_indexing_metrics", {})
            assert m2["files_examined"] == 3
            assert m2["unchanged_files"] == 3
            assert m2["added_files"] == 0
            assert m2["modified_files"] == 0
            assert m2["deleted_files"] == 0
            assert m2["renamed_files"] == 0
            # Zero files parsed and zero new voyage requests
            assert m2["files_parsed"] == 0
            assert m2["cached_results_reused"] == 3
            assert m2["voyage_requests"] == 0
            assert m2["embeddings_avoided"] >= 3

            chunks2 = (await session.execute(select(CodeChunk).where(CodeChunk.snapshot_id == snap2.id))).scalars().all()
            assert len(chunks2) == len(chunks1)
            # Verify embeddings were preserved from cache
            for c in chunks2:
                assert c.embedding is not None

        # -------------------------------------------------------------
        # Scenario C: Mixed Git Commit (Add, Modify, Delete, Rename)
        # -------------------------------------------------------------
        # 1. Rename src/utils.py -> src/helpers.py
        _run_git(["git", "mv", "src/utils.py", "src/helpers.py"], tmpdir)

        # 2. Modify src/auth.py
        with open(auth_path, "a", encoding="utf-8") as f:
            f.write(
                "\n    def logout(self, user_id: str) -> None:\n"
                "        pass\n"
            )

        # 3. Delete config.json
        os.remove(config_path)
        _run_git(["git", "rm", "config.json"], tmpdir)

        # 4. Add src/payment.py
        payment_path = os.path.join(src_dir, "payment.py")
        with open(payment_path, "w", encoding="utf-8") as f:
            f.write(
                "class PaymentGateway:\n"
                "    def charge(self, amount: int) -> bool:\n"
                "        return amount > 0\n"
            )
        _run_git(["git", "add", "-A"], tmpdir)
        _run_git(["git", "commit", "-m", "feat: refactor utils to helpers, update auth, delete config, add payment"], tmpdir)
        sha3 = _run_git(["git", "rev-parse", "HEAD"], tmpdir)

        snap3 = RepositorySnapshot(
            id=uuid.uuid4(),
            repository_id=repository.id,
            branch="main",
            commit_sha=sha3,
            status=SnapshotStatus.QUEUED,
        )
        async with AsyncSessionLocal() as session:
            session.add(snap3)
            await session.commit()

        await IngestionService.run_ingestion(snap3.id, override_local_dir=tmpdir)

        async with AsyncSessionLocal() as session:
            s3 = (await session.execute(select(RepositorySnapshot).where(RepositorySnapshot.id == snap3.id))).scalar_one()
            assert s3.status == SnapshotStatus.COMPLETED

            repo3 = (await session.execute(select(Repository).where(Repository.id == repository.id))).scalar_one()
            m3 = repo3.repo_metadata.get("latest_indexing_metrics", {})
            assert m3["added_files"] == 1       # src/payment.py
            assert m3["modified_files"] == 1    # src/auth.py
            assert m3["deleted_files"] == 1     # config.json
            assert m3["renamed_files"] == 1     # src/helpers.py
            assert m3["files_parsed"] == 2      # payment.py + auth.py
            assert m3["cached_results_reused"] >= 1  # helpers.py reused chunks

            # Verify files in Snapshot 3
            files3 = (await session.execute(select(RepositoryFile).where(RepositoryFile.snapshot_id == snap3.id))).scalars().all()
            paths3 = [f.path for f in files3]
            assert "src/payment.py" in paths3
            assert "src/auth.py" in paths3
            assert "src/helpers.py" in paths3
            assert "config.json" not in paths3
            assert "src/utils.py" not in paths3

            # Historical preservation: config.json and src/utils.py still exist in Snapshot 1
            files1 = (await session.execute(select(RepositoryFile).where(RepositoryFile.snapshot_id == snap1.id))).scalars().all()
            paths1 = [f.path for f in files1]
            assert "config.json" in paths1
            assert "src/utils.py" in paths1

            # Renamed file chunks in snap3 have updated path "src/helpers.py" and valid embeddings
            helper_chunks = (
                await session.execute(
                    select(CodeChunk).where(
                        CodeChunk.snapshot_id == snap3.id,
                        CodeChunk.path == "src/helpers.py",
                    )
                )
            ).scalars().all()
            assert len(helper_chunks) >= 1
            for hc in helper_chunks:
                assert hc.embedding is not None

        # -------------------------------------------------------------
        # Scenario D: Failure Rollback Isolation
        # -------------------------------------------------------------
        failing_snap = RepositorySnapshot(
            id=uuid.uuid4(),
            repository_id=repository.id,
            branch="main",
            commit_sha="nonexistent-commit",
            status=SnapshotStatus.QUEUED,
        )
        async with AsyncSessionLocal() as session:
            session.add(failing_snap)
            await session.commit()

        # Provide a nonexistent directory to trigger an error
        await IngestionService.run_ingestion(failing_snap.id, override_local_dir="/nonexistent/directory/unotusk-err")

        async with AsyncSessionLocal() as session:
            sf = (await session.execute(select(RepositorySnapshot).where(RepositorySnapshot.id == failing_snap.id))).scalar_one()
            assert sf is not None
            # Non-existent directory causes fallback mock or failure; verify prior completed snapshots remain intact
            s3_check = (await session.execute(select(RepositorySnapshot).where(RepositorySnapshot.id == snap3.id))).scalar_one()
            assert s3_check.status == SnapshotStatus.COMPLETED
