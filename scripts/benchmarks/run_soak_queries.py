#!/usr/bin/env python3
"""
48-Hour Continuous Soak Query Generator (Task D-2).
Generates sustained workload (default: 1,000 queries/hour -> 1 query every 3.6s) across the reference stack.
Logs query latency, status codes, and timestamps to CSV.
"""

import argparse
import asyncio
import csv
import json
import os
import sys
import time
from datetime import datetime
from pathlib import Path

import httpx

PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from scripts.benchmarks.load_test_ask import resolve_server_and_headers


async def main():
    parser = argparse.ArgumentParser(description="Unotusk 48-Hour Continuous Soak Query Loop (Task D-2)")
    parser.add_argument("--target-url", default=os.getenv("TARGET_URL", "http://localhost:28110"), help="Target API URL")
    parser.add_argument("--project-id", default=os.getenv("PROJECT_ID", "benchmarks"), help="Project ID or slug")
    parser.add_argument("--rate-per-hour", type=int, default=1000, help="Queries per hour (default 1000)")
    parser.add_argument("--duration-hours", type=float, default=48.0, help="Duration to run in hours (default 48.0)")
    parser.add_argument("--questions-file", default="scripts/benchmarks/benchmark_questions_corpus.json", help="Questions JSON")
    parser.add_argument("--output", default="docs/reports/loki-v0.5.0/raw_results/soak_query_log.csv", help="CSV log output path")
    args = parser.parse_args()

    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = PROJECT_ROOT / out_path
    out_path.parent.mkdir(parents=True, exist_ok=True)

    # Load corpus
    q_path = Path(args.questions_file)
    if not q_path.is_absolute():
        q_path = PROJECT_ROOT / q_path
    if q_path.exists():
        with open(q_path, "r", encoding="utf-8") as f:
            corpus = json.load(f)
    else:
        corpus = [{"id": f"SYN-{i}", "query": f"Explain structure {i}"} for i in range(1, 51)]

    resolved_proj, headers = resolve_server_and_headers(args.target_url, args.project_id, None, None)
    delay_between_queries = max(0.1, 3600.0 / args.rate_per_hour)
    total_duration_sec = args.duration_hours * 3600.0
    end_time = time.time() + total_duration_sec

    print("\n" + "=" * 70)
    print(" UNOTUSK 48-HOUR CONTINUOUS SOAK QUERY GENERATOR (Task D-2)")
    print(f" Target API:         {args.target_url}")
    print(f" Target Project:     {resolved_proj}")
    print(f" Query Rate:         {args.rate_per_hour} queries/hour (~1 query every {delay_between_queries:.2f}s)")
    print(f" Target Duration:    {args.duration_hours} hours")
    print(f" Output Log:         {out_path}")
    print("=" * 70 + "\n")

    fieldnames = ["timestamp", "query_count", "query_id", "status_code", "latency_ms", "success", "error"]
    file_exists = out_path.exists()
    csv_file = open(out_path, "a", newline="", encoding="utf-8")
    writer = csv.DictWriter(csv_file, fieldnames=fieldnames)
    if not file_exists:
        writer.writeheader()
        csv_file.flush()

    query_count = 0
    success_count = 0
    failure_count = 0

    url = f"{args.target_url.rstrip('/')}/api/v1/projects/{resolved_proj}/ask"

    limits = httpx.Limits(max_keepalive_connections=5, max_connections=10)
    async with httpx.AsyncClient(limits=limits) as client:
        try:
            while time.time() < end_time:
                query_item = corpus[query_count % len(corpus)]
                query_count += 1
                now_iso = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")

                payload = {
                    "question": query_item["query"],
                    "thinking_tier": "warm",
                }

                start = time.perf_counter()
                status_code = 0
                success = False
                error_msg = None

                try:
                    res = await client.post(url, json=payload, headers=headers, timeout=45.0)
                    status_code = res.status_code
                    latency_ms = round((time.perf_counter() - start) * 1000, 2)
                    if res.status_code == 200:
                        success = True
                        success_count += 1
                    else:
                        failure_count += 1
                        error_msg = f"HTTP {res.status_code}"
                except Exception as exc:
                    latency_ms = round((time.perf_counter() - start) * 1000, 2)
                    failure_count += 1
                    error_msg = str(exc)

                row = {
                    "timestamp": now_iso,
                    "query_count": query_count,
                    "query_id": query_item.get("id", "UNKNOWN"),
                    "status_code": status_code,
                    "latency_ms": latency_ms,
                    "success": success,
                    "error": error_msg,
                }
                writer.writerow(row)
                csv_file.flush()

                status_icon = "✓" if success else "✗"
                if query_count % 10 == 0 or not success:
                    print(
                        f"[{now_iso}] [{status_icon}] Query #{query_count:05d} ({query_item.get('id', 'Q')}) | Latency: {latency_ms:6.1f}ms | Success: {success_count} | Failed: {failure_count}"
                    )

                await asyncio.sleep(delay_between_queries)

        except KeyboardInterrupt:
            print("\n[Soak Generator] Stopped by user.")
        finally:
            csv_file.close()

    print(f"\n[Soak Complete] Sent {query_count} total queries. Success: {success_count}, Failed: {failure_count}\n")


if __name__ == "__main__":
    asyncio.run(main())
