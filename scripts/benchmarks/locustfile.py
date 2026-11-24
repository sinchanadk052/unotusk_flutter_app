"""
Locust load test script for Unotusk Loki v0.5.0 SSE Chat Streaming (/ask/stream).
Usage:
    locust -f scripts/benchmarks/locustfile.py --headless -u 20 -r 5 -t 5m --host http://localhost:28000
"""

import json
import os
import random
import time
from pathlib import Path
from locust import HttpUser, task, between

# Load benchmark queries
PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent
QUESTIONS_FILE = PROJECT_ROOT / "scripts/benchmarks/benchmark_questions_corpus.json"

if QUESTIONS_FILE.exists():
    with open(QUESTIONS_FILE, "r", encoding="utf-8") as f:
        BENCHMARK_QUERIES = json.load(f)
else:
    BENCHMARK_QUERIES = [
        {"id": f"SYN-{i}", "query": f"Explain architectural dependencies in module {i}"}
        for i in range(1, 21)
    ]


class UnotuskGroundedChatUser(HttpUser):
    wait_time = between(1.0, 3.0)

    def on_start(self):
        self.project_id = os.getenv("PROJECT_ID", "benchmarks")
        cluster_secret = os.getenv("CLUSTER_FEDERATION_SECRET", "8144d2821f3b765e7108de23d43ff049e784c0ca5d9f24798708c279d9e24525")
        try:
            from apps.api.src.core.federation import mint_federation_token, derive_canonical_project_id
            import uuid
            uid = uuid.UUID("00000000-0000-0000-0000-000000000001")
            org_id = uuid.UUID("00000000-0000-0000-0000-000000000002")
            proj_id = derive_canonical_project_id("acme", self.project_id)
            self.fed_token = mint_federation_token(
                user_id=uid,
                email="locust-user@unotusk.io",
                name="Locust Worker",
                org_id=org_id,
                project_id=proj_id,
                project_slug=self.project_id,
                role="OWNER",
                ttl_seconds=3600,
                target_secret=cluster_secret,
            )
            self.headers = {
                "X-Unotusk-Federation-Token": self.fed_token,
                "Authorization": f"Bearer {self.fed_token}",
                "Content-Type": "application/json",
            }
        except Exception:
            self.headers = {"Content-Type": "application/json"}

    @task(3)
    def ask_grounded_stream(self):
        query_item = random.choice(BENCHMARK_QUERIES)
        payload = {
            "question": query_item["query"],
            "thinking_tier": "warm",
            "enable_structure_aware_star_rag": True,
            "enable_star_rag": True,
        }
        url = f"/api/v1/projects/{self.project_id}/ask/stream"

        start_time = time.time()
        with self.client.post(url, json=payload, headers=self.headers, stream=True, catch_response=True) as response:
            if response.status_code == 200:
                ttft_recorded = False
                ttft = 0
                for line in response.iter_lines():
                    if line and not ttft_recorded:
                        ttft = (time.time() - start_time) * 1000
                        ttft_recorded = True
                response.success()
            else:
                response.failure(f"Status code {response.status_code}: {response.text[:100]}")

    @task(1)
    def health_check(self):
        self.client.get("/health")
