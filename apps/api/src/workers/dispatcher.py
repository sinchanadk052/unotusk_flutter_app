import asyncio
import json
import logging
import uuid
from typing import Any

import redis.asyncio as aioredis

from apps.api.src.config.settings import settings

logger = logging.getLogger("unotusk-dispatcher")


class TaskDispatcher:
    _redis: aioredis.Redis | None = None
    _loop: asyncio.AbstractEventLoop | None = None

    @classmethod
    def get_redis(cls) -> aioredis.Redis:
        try:
            current_loop = asyncio.get_running_loop()
        except RuntimeError:
            current_loop = None

        if cls._redis is None or cls._loop != current_loop:
            cls._loop = current_loop
            cls._redis = aioredis.from_url(
                settings.REDIS_URL,
                decode_responses=True,
            )
        return cls._redis

    @classmethod
    async def close(cls) -> None:
        if cls._redis is not None:
            await cls._redis.aclose()
            cls._redis = None
            cls._loop = None

    @classmethod
    async def enqueue(
        cls,
        task_name: str,
        payload: dict[str, Any],
        queue: str = "unotusk_tasks",
    ) -> str:
        r = cls.get_redis()
        task_id = str(uuid.uuid4())
        task_data = {
            "id": task_id,
            "name": task_name,
            "payload": payload,
            "status": "QUEUED",
        }
        # Save initial task status
        await r.set(f"task:{task_id}", json.dumps(task_data), ex=3600)
        # Push to queue
        await r.lpush(queue, json.dumps(task_data))
        return task_id

    @classmethod
    async def get_status(cls, task_id: str) -> dict[str, Any] | None:
        r = cls.get_redis()
        data = await r.get(f"task:{task_id}")
        if data is None:
            return None
        return json.loads(data)

    @classmethod
    async def dispatch_ingestion_task(
        cls,
        project_id: str,
        repository_id: str,
        snapshot_id: str,
        branch: str = "main",
        before_sha: str | None = None,
        after_sha: str | None = None,
        task_type: str = "incremental",
        override_local_dir: str | None = None,
        commits: list[dict[str, Any]] | None = None,
    ) -> str:
        """
        Dispatches repository ingestion task (full or incremental delta re-indexing).
        Supports Redis queuing with fallback to direct local execution when Redis is offline.
        """
        task_name = "ingest_incremental" if task_type == "incremental" else "ingest_repository"
        payload = {
            "project_id": project_id,
            "repository_id": repository_id,
            "snapshot_id": snapshot_id,
            "branch": branch,
            "before_sha": before_sha,
            "after_sha": after_sha,
            "task_type": task_type,
            "override_local_dir": override_local_dir,
            "commits": commits or [],
        }
        try:
            return await cls.enqueue(task_name=task_name, payload=payload)
        except Exception as exc:
            # Fallback when Redis is unavailable (e.g., local dev or test environments)
            logger.warning(
                "Redis dispatcher unavailable (%s). Dispatching local background delta ingestion.",
                exc,
            )
            asyncio.create_task(
                cls._execute_local_ingestion(task_name=task_name, payload=payload)
            )
            return f"local-{uuid.uuid4()}"

    @classmethod
    async def _execute_local_ingestion(cls, task_name: str, payload: dict[str, Any]) -> None:
        try:
            snapshot_id_str = payload.get("snapshot_id")
            if not snapshot_id_str:
                return
            snapshot_id = uuid.UUID(snapshot_id_str)
            override_dir = payload.get("override_local_dir")
            from apps.api.src.services.ingestion_service import IngestionService

            if task_name == "ingest_incremental":
                before_sha = payload.get("before_sha")
                after_sha = payload.get("after_sha") or "HEAD"
                branch = payload.get("branch", "main")
                payload_commits = payload.get("commits", [])
                await IngestionService.run_webhook_delta_ingestion(
                    snapshot_id=snapshot_id,
                    before_sha=before_sha,
                    after_sha=after_sha,
                    branch=branch,
                    payload_commits=payload_commits,
                    override_local_dir=override_dir,
                )
            else:
                await IngestionService.run_ingestion(
                    snapshot_id=snapshot_id,
                    override_local_dir=override_dir,
                )
        except Exception as err:
            logger.error("Local background ingestion failed: %s", err, exc_info=True)
