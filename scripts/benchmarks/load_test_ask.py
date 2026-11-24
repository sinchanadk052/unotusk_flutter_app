#!/usr/bin/env python3
"""
Unotusk Loki v0.5.0 Concurrency & Latency Load Test Harness (Task D-1 / D-3)
Simulates concurrent users querying the Grounded Context Engine (/api/v1/projects/{project_id}/ask/stream).
Measures Time-To-First-Token (TTFT), total completion latency, streaming throughput, and citation integrity.
"""

import argparse
import asyncio
import json
import os
import sys
import time
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any

import httpx

# Ensure project root is in sys.path
PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

try:
    from tabulate import tabulate
    HAS_TABULATE = True
except ImportError:
    HAS_TABULATE = False


@dataclass
class QueryResult:
    worker_id: int
    query_id: str
    question: str
    status_code: int
    success: bool
    error: str | None
    ttft_ms: float
    total_ms: float
    token_count: int
    citation_count: int
    citations: list[dict[str, Any]]
    first_chunk_type: str | None


def calculate_percentiles(values: list[float]) -> dict[str, float]:
    if not values:
        return {"min": 0.0, "mean": 0.0, "p50": 0.0, "p90": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0}
    sorted_v = sorted(values)
    n = len(sorted_v)

    def p(pct: float) -> float:
        idx = int(round((pct / 100.0) * (n - 1)))
        return round(sorted_v[min(max(idx, 0), n - 1)], 2)

    return {
        "min": round(sorted_v[0], 2),
        "mean": round(sum(sorted_v) / n, 2),
        "p50": p(50),
        "p90": p(90),
        "p95": p(95),
        "p99": p(99),
        "max": round(sorted_v[-1], 2),
    }


async def execute_streaming_query(
    client: httpx.AsyncClient,
    target_url: str,
    project_id: str,
    headers: dict[str, str],
    query_item: dict[str, Any],
    thinking_tier: str,
    worker_id: int,
) -> QueryResult:
    url = f"{target_url.rstrip('/')}/api/v1/projects/{project_id}/ask/stream"
    payload = {
        "question": query_item.get("query", "Summarize repository architecture"),
        "thinking_tier": thinking_tier,
        "enable_structure_aware_star_rag": True,
        "enable_star_rag": True,
    }

    start_time = time.perf_counter()
    ttft_ms = 0.0
    first_token_received = False
    tokens_collected = 0
    citations_collected = []
    first_chunk_type = None

    try:
        async with client.stream("POST", url, json=payload, headers=headers, timeout=60.0) as response:
            if response.status_code != 200:
                err_text = await response.aread()
                return QueryResult(
                    worker_id=worker_id,
                    query_id=query_item.get("id", "UNKNOWN"),
                    question=payload["question"],
                    status_code=response.status_code,
                    success=False,
                    error=f"HTTP {response.status_code}: {err_text.decode('utf-8', errors='ignore')[:200]}",
                    ttft_ms=0.0,
                    total_ms=round((time.perf_counter() - start_time) * 1000, 2),
                    token_count=0,
                    citation_count=0,
                    citations=[],
                    first_chunk_type=None,
                )

            async for line in response.aiter_lines():
                if not line:
                    continue
                if line.startswith("data: "):
                    data_str = line[6:].strip()
                    if data_str == "[DONE]":
                        break
                    try:
                        chunk = json.loads(data_str)
                    except json.JSONDecodeError:
                        continue

                    chunk_event = chunk.get("event") or chunk.get("type", "unknown")
                    if not first_token_received and (chunk_event == "token" or "token" in chunk):
                        ttft_ms = round((time.perf_counter() - start_time) * 1000, 2)
                        first_token_received = True
                        first_chunk_type = chunk_event

                    if chunk_event == "token" or "token" in chunk:
                        tokens_collected += 1
                    elif chunk_event in ("citation", "evidence"):
                        citations_collected.append(chunk)
                    elif chunk_event == "complete":
                        resp = chunk.get("response", {})
                        if isinstance(resp, dict):
                            for c in resp.get("citations", []):
                                citations_collected.append(c)

            total_ms = round((time.perf_counter() - start_time) * 1000, 2)
            return QueryResult(
                worker_id=worker_id,
                query_id=query_item.get("id", "UNKNOWN"),
                question=payload["question"],
                status_code=response.status_code,
                success=True,
                error=None,
                ttft_ms=ttft_ms if first_token_received else total_ms,
                total_ms=total_ms,
                token_count=tokens_collected,
                citation_count=len(citations_collected),
                citations=citations_collected,
                first_chunk_type=first_chunk_type,
            )

    except Exception as exc:
        total_ms = round((time.perf_counter() - start_time) * 1000, 2)
        return QueryResult(
            worker_id=worker_id,
            query_id=query_item.get("id", "UNKNOWN"),
            question=payload["question"],
            status_code=0,
            success=False,
            error=str(exc),
            ttft_ms=0.0,
            total_ms=total_ms,
            token_count=0,
            citation_count=0,
            citations=[],
            first_chunk_type=None,
        )


async def execute_sync_query(
    client: httpx.AsyncClient,
    target_url: str,
    project_id: str,
    headers: dict[str, str],
    query_item: dict[str, Any],
    thinking_tier: str,
    worker_id: int,
) -> QueryResult:
    url = f"{target_url.rstrip('/')}/api/v1/projects/{project_id}/ask"
    payload = {
        "question": query_item.get("query", "Summarize repository architecture"),
        "thinking_tier": thinking_tier,
    }

    start_time = time.perf_counter()
    try:
        res = await client.post(url, json=payload, headers=headers, timeout=60.0)
        total_ms = round((time.perf_counter() - start_time) * 1000, 2)
        if res.status_code == 200:
            data = res.json()
            citations = data.get("citations") or data.get("evidence") or []
            return QueryResult(
                worker_id=worker_id,
                query_id=query_item.get("id", "UNKNOWN"),
                question=payload["question"],
                status_code=200,
                success=True,
                error=None,
                ttft_ms=total_ms,
                total_ms=total_ms,
                token_count=len((data.get("answer") or "").split()),
                citation_count=len(citations),
                citations=citations,
                first_chunk_type="sync_json",
            )
        else:
            return QueryResult(
                worker_id=worker_id,
                query_id=query_item.get("id", "UNKNOWN"),
                question=payload["question"],
                status_code=res.status_code,
                success=False,
                error=res.text[:200],
                ttft_ms=0.0,
                total_ms=total_ms,
                token_count=0,
                citation_count=0,
                citations=[],
                first_chunk_type=None,
            )
    except Exception as exc:
        total_ms = round((time.perf_counter() - start_time) * 1000, 2)
        return QueryResult(
            worker_id=worker_id,
            query_id=query_item.get("id", "UNKNOWN"),
            question=payload["question"],
            status_code=0,
            success=False,
            error=str(exc),
            ttft_ms=0.0,
            total_ms=total_ms,
            token_count=0,
            citation_count=0,
            citations=[],
            first_chunk_type=None,
        )


async def worker(
    worker_id: int,
    queue: asyncio.Queue,
    results: list[QueryResult],
    target_url: str,
    project_id: str,
    headers: dict[str, str],
    thinking_tier: str,
    stream: bool,
):
    limits = httpx.Limits(max_keepalive_connections=20, max_connections=50)
    async with httpx.AsyncClient(limits=limits) as client:
        while not queue.empty():
            try:
                query_item = queue.get_nowait()
            except asyncio.QueueEmpty:
                break

            if stream:
                res = await execute_streaming_query(
                    client=client,
                    target_url=target_url,
                    project_id=project_id,
                    headers=headers,
                    query_item=query_item,
                    thinking_tier=thinking_tier,
                    worker_id=worker_id,
                )
            else:
                res = await execute_sync_query(
                    client=client,
                    target_url=target_url,
                    project_id=project_id,
                    headers=headers,
                    query_item=query_item,
                    thinking_tier=thinking_tier,
                    worker_id=worker_id,
                )

            results.append(res)
            status_icon = "✓" if res.success else "✗"
            print(f"[{status_icon}] Worker {worker_id:02d} | {res.query_id:6s} | TTFT: {res.ttft_ms:6.1f}ms | Total: {res.total_ms:6.1f}ms | Citations: {res.citation_count}")
            queue.task_done()


def resolve_server_and_headers(target_url: str, project_slug: str, token_arg: str | None, secret_arg: str | None) -> tuple[str, dict[str, str]]:
    if token_arg:
        auth_val = token_arg if token_arg.startswith("Bearer ") else f"Bearer {token_arg}"
        raw_token = token_arg.replace("Bearer ", "").strip()
        return project_slug, {
            "Authorization": auth_val,
            "X-Unotusk-Federation-Token": raw_token,
            "Content-Type": "application/json",
        }

    import urllib.parse
    import re
    import jwt
    import uuid
    from apps.api.src.core.federation import mint_federation_token, derive_canonical_project_id

    parsed = urllib.parse.urlparse(target_url)
    target_port = parsed.port or (443 if parsed.scheme == "https" else 80)

    matched_secret = secret_arg
    resolved_proj_id = project_slug

    # Scan ~/.unotusk/servers/ for any server matching target port or slug
    servers_dir = Path(os.path.expanduser("~/.unotusk/servers"))
    if servers_dir.exists():
        for server_folder in servers_dir.iterdir():
            env_file = server_folder / ".env"
            if env_file.exists():
                try:
                    content = env_file.read_text(encoding="utf-8")
                    port_match = re.search(r"PORT=(\d+)", content)
                    secret_match = re.search(r"CLUSTER_FEDERATION_SECRET=([a-f0-9]+)", content)
                    app_name_match = re.search(r'APP_NAME="?([^"\n]+)"?', content)
                    if secret_match:
                        srv_port = int(port_match.group(1)) if port_match else None
                        srv_slug = (app_name_match.group(1) if app_name_match else server_folder.name).lower().replace(" ", "-")
                        if srv_port == target_port or srv_slug == project_slug.lower() or server_folder.name.lower() == project_slug.lower():
                            if not matched_secret:
                                matched_secret = secret_match.group(1)
                            resolved_proj_id = srv_slug
                            break
                except Exception:
                    pass

    # If targeting a Data Plane (port != 28000 or matched local server)
    if target_port != 28000 or matched_secret:
        effective_secret = matched_secret or os.getenv("CLUSTER_FEDERATION_SECRET", "1829d9723a7cbdbbcbd2d0a08139e6efd24009d2b26e15fe6239afd7f9cd85fa")
        uid = uuid.UUID("00000000-0000-0000-0000-000000000001")
        org_id = uuid.UUID("19595909-ee12-40fa-8e3f-555c70ffb6b2")
        proj_uuid = derive_canonical_project_id("acme", resolved_proj_id)
        fed_token = mint_federation_token(
            user_id=uid,
            email="benchmark-lead@unotusk.io",
            name="Dhanush Lead",
            org_id=org_id,
            project_id=proj_uuid,
            project_slug=resolved_proj_id,
            role="OWNER",
            ttl_seconds=7200,
            target_secret=effective_secret,
        )
        return resolved_proj_id, {
            "X-Unotusk-Federation-Token": fed_token,
            "Authorization": f"Bearer {fed_token}",
            "Content-Type": "application/json",
        }

    # If targeting the Control Plane (port 28000), mint a valid User JWT signed by AUTH_SECRET
    auth_secret = matched_secret or os.getenv("AUTH_SECRET", "v9KrP2xL7mQ4zN8cT5wY1eR6Q7_unotusk_dev_auth_secret_32c")
    now = int(time.time())
    jwt_payload = {
        "sub": "00000000-0000-0000-0000-000000000001",
        "email": "dhanush@unotusk.io",
        "org_id": "00000000-0000-0000-0000-000000000002",
        "role": "OWNER",
        "exp": now + 7200,
        "iat": now,
    }
    user_jwt = jwt.encode(jwt_payload, auth_secret, algorithm="HS256")
    return resolved_proj_id, {
        "Authorization": f"Bearer {user_jwt}",
        "Content-Type": "application/json",
    }


async def main():
    parser = argparse.ArgumentParser(description="Unotusk Loki v0.5.0 Load Test Harness (Task D-1 / D-3)")
    parser.add_argument("--target-url", default=os.getenv("TARGET_URL", "http://localhost:28110"), help="Base API URL (default: http://localhost:28110)")
    parser.add_argument("--project-id", default=os.getenv("PROJECT_ID", "benchmarks"), help="Project ID or slug (default: benchmarks)")
    parser.add_argument("--users", type=int, default=1, help="Concurrent simulated users (1, 5, 10, 20)")
    parser.add_argument("--queries", type=int, default=10, help="Total queries to execute")
    parser.add_argument("--stream", action="store_true", default=True, help="Use SSE streaming endpoint")
    parser.add_argument("--no-stream", dest="stream", action="store_false", help="Use synchronous endpoint")
    parser.add_argument("--thinking-tier", default="warm", choices=["hot", "warm", "cold"], help="Thinking tier")
    parser.add_argument("--questions-file", default="scripts/benchmarks/benchmark_questions_corpus.json", help="Questions JSON")
    parser.add_argument("--auth-token", default=None, help="Authorization token (Bearer JWT or Federation)")
    parser.add_argument("--secret", default=None, help="Cluster Federation Secret or Auth Secret override")
    parser.add_argument("--output", default="docs/reports/loki-v0.5.0/raw_results/load_test_results.json", help="Results output path")
    args = parser.parse_args()

    # Load questions corpus
    q_path = Path(args.questions_file)
    if not q_path.is_absolute():
        q_path = PROJECT_ROOT / q_path

    if q_path.exists():
        with open(q_path, "r", encoding="utf-8") as f:
            corpus = json.load(f)
    else:
        corpus = [
            {"id": f"SYN-{i:02d}", "query": f"Explain architectural structure and dependencies for module {i}"}
            for i in range(1, args.queries + 1)
        ]

    # Queue queries
    queue = asyncio.Queue()
    for i in range(args.queries):
        item = corpus[i % len(corpus)]
        queue.put_nowait(item)

    resolved_project_id, headers = resolve_server_and_headers(args.target_url, args.project_id, args.auth_token, args.secret)
    results: list[QueryResult] = []

    print("\n" + "=" * 70)
    print(" UNOTUSK LOKI v0.5.0 LOAD TEST HARNESS (Task D-1 / D-3)")
    print("=" * 70)
    print(f" Target API:       {args.target_url}")
    print(f" Target Project:   {args.project_id}")
    print(f" Mode:             {'SSE Streaming (/ask/stream)' if args.stream else 'Synchronous (/ask)'}")
    print(f" Concurrent Users: {args.users}")
    print(f" Total Queries:    {args.queries}")
    print(f" Thinking Tier:    {args.thinking_tier}")
    print("=" * 70 + "\n")

    start_wall = time.perf_counter()
    tasks = [
        asyncio.create_task(
            worker(
                worker_id=u + 1,
                queue=queue,
                results=results,
                target_url=args.target_url,
                project_id=resolved_project_id,
                headers=headers,
                thinking_tier=args.thinking_tier,
                stream=args.stream,
            )
        )
        for u in range(args.users)
    ]

    await asyncio.gather(*tasks)
    total_wall_sec = round(time.perf_counter() - start_wall, 2)

    # Compute Statistics
    successful = [r for r in results if r.success]
    failed = [r for r in results if not r.success]
    error_rate = round((len(failed) / len(results) * 100), 2) if results else 0.0

    ttft_values = [r.ttft_ms for r in successful if r.ttft_ms > 0]
    total_latencies = [r.total_ms for r in successful]
    citations_count = [r.citation_count for r in successful]

    ttft_stats = calculate_percentiles(ttft_values)
    latency_stats = calculate_percentiles(total_latencies)

    qps = round(len(results) / total_wall_sec, 2) if total_wall_sec > 0 else 0.0

    # Summary table
    table_data = [
        ["Total Requests Sent", len(results)],
        ["Successful Requests", len(successful)],
        ["Failed Requests", len(failed)],
        ["Error Rate (%)", f"{error_rate}%"],
        ["Total Duration", f"{total_wall_sec}s"],
        ["Throughput (QPS)", f"{qps} req/s"],
        ["TTFT Min / Mean / Max", f"{ttft_stats['min']}ms / {ttft_stats['mean']}ms / {ttft_stats['max']}ms"],
        ["TTFT P50 (Median)", f"{ttft_stats['p50']}ms"],
        ["TTFT P95", f"{ttft_stats['p95']}ms"],
        ["Full Latency P50", f"{latency_stats['p50']}ms"],
        ["Full Latency P95", f"{latency_stats['p95']}ms"],
        ["Avg Citations per Answer", f"{round(sum(citations_count)/len(citations_count), 1) if citations_count else 0.0}"],
    ]

    print("\n" + "=" * 70)
    print(" LOAD TEST EXECUTION SUMMARY")
    print("=" * 70)
    if HAS_TABULATE:
        print(tabulate(table_data, headers=["Metric", "Value"], tablefmt="github"))
    else:
        for row in table_data:
            print(f"  {row[0]:<28}: {row[1]}")
    print("=" * 70 + "\n")

    # Save structured results
    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = PROJECT_ROOT / out_path
    out_path.parent.mkdir(parents=True, exist_ok=True)

    summary_payload = {
        "metadata": {
            "timestamp": time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime()),
            "target_url": args.target_url,
            "project_id": args.project_id,
            "mode": "streaming" if args.stream else "sync",
            "concurrent_users": args.users,
            "total_queries": args.queries,
            "thinking_tier": args.thinking_tier,
            "total_wall_clock_sec": total_wall_sec,
            "throughput_qps": qps,
            "error_rate_pct": error_rate,
        },
        "ttft_metrics_ms": ttft_stats,
        "latency_metrics_ms": latency_stats,
        "results": [asdict(r) for r in results],
    }

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(summary_payload, f, indent=2)

    print(f"Raw benchmark metrics saved to:\n  file:///{out_path.as_posix()}\n")


if __name__ == "__main__":
    asyncio.run(main())
