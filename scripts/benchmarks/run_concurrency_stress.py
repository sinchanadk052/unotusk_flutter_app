#!/usr/bin/env python3
"""
Unotusk Loki v0.5.0 Concurrency Stress Suite (Task D-3)
Executes 5, 10, and 20 concurrent user tests against AskTab SSE streaming.
Compares results against the single-user baseline (docs/reports/loki-v0.5.0/raw_results/baseline_single_user.json).
Outputs pass/fail gate verdict and writes consolidated results JSON.
"""

import argparse
import asyncio
import json
import os
import sys
import time
from pathlib import Path
from tabulate import tabulate

PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from scripts.benchmarks.load_test_ask import (
    calculate_percentiles,
    resolve_server_and_headers,
    worker,
    QueryResult,
)


async def run_tier(
    tier_name: str,
    users: int,
    queries: int,
    target_url: str,
    project_id: str,
    thinking_tier: str,
    stream: bool,
    corpus: list[dict],
    auth_token: str | None,
    secret: str | None,
) -> dict:
    resolved_proj, headers = resolve_server_and_headers(target_url, project_id, auth_token, secret)
    queue = asyncio.Queue()
    for i in range(queries):
        queue.put_nowait(corpus[i % len(corpus)])

    results: list[QueryResult] = []
    print(f"\n>>> Running {tier_name}: {users} concurrent users ({queries} total queries)...")
    start_time = time.perf_counter()

    tasks = [
        asyncio.create_task(
            worker(
                worker_id=u + 1,
                queue=queue,
                results=results,
                target_url=target_url,
                project_id=resolved_proj,
                headers=headers,
                thinking_tier=thinking_tier,
                stream=stream,
            )
        )
        for u in range(users)
    ]
    await asyncio.gather(*tasks)
    duration_sec = round(time.perf_counter() - start_time, 2)

    successful = [r for r in results if r.success]
    failed = [r for r in results if not r.success]
    error_rate = round((len(failed) / len(results) * 100), 2) if results else 0.0
    ttft_stats = calculate_percentiles([r.ttft_ms for r in successful if r.ttft_ms > 0])
    latency_stats = calculate_percentiles([r.total_ms for r in successful])
    qps = round(len(results) / duration_sec, 2) if duration_sec > 0 else 0.0

    return {
        "tier_name": tier_name,
        "concurrent_users": users,
        "total_queries": queries,
        "successful_queries": len(successful),
        "failed_queries": len(failed),
        "error_rate_pct": error_rate,
        "duration_sec": duration_sec,
        "throughput_qps": qps,
        "ttft_ms": ttft_stats,
        "latency_ms": latency_stats,
    }


def main():
    parser = argparse.ArgumentParser(description="Unotusk Loki v0.5.0 Concurrency Stress Runner (Task D-3)")
    parser.add_argument("--target-url", default=os.getenv("TARGET_URL", "http://localhost:28110"), help="Target API URL")
    parser.add_argument("--project-id", default=os.getenv("PROJECT_ID", "benchmarks"), help="Project ID or slug")
    parser.add_argument("--baseline", default="docs/reports/loki-v0.5.0/raw_results/baseline_single_user.json", help="Path to baseline single-user JSON")
    parser.add_argument("--questions-file", default="scripts/benchmarks/benchmark_questions_corpus.json", help="Questions JSON")
    parser.add_argument("--thinking-tier", default="warm", choices=["hot", "warm", "cold"], help="Thinking tier")
    parser.add_argument("--stream", action="store_true", default=True, help="Use SSE streaming")
    parser.add_argument("--auth-token", default=None, help="Authorization token")
    parser.add_argument("--secret", default=None, help="Cluster federation secret")
    parser.add_argument("--output", default="docs/reports/loki-v0.5.0/raw_results/concurrency_results.json", help="Output JSON path")
    args = parser.parse_args()

    # Load baseline metrics
    baseline_path = Path(args.baseline)
    if not baseline_path.is_absolute():
        baseline_path = PROJECT_ROOT / baseline_path

    baseline_p95 = 18648.49  # fallback default
    if baseline_path.exists():
        with open(baseline_path, "r", encoding="utf-8") as f:
            bdata = json.load(f)
            baseline_p95 = bdata.get("latency_metrics_ms", {}).get("p95", 18648.49)
            print(f"[Concurrency Suite] Loaded Baseline P95: {baseline_p95}ms from {baseline_path.name}")
    else:
        print(f"[Concurrency Suite] Warning: Baseline file not found, using default reference baseline P95: {baseline_p95}ms")

    # Load corpus
    q_path = Path(args.questions_file)
    if not q_path.is_absolute():
        q_path = PROJECT_ROOT / q_path
    if q_path.exists():
        with open(q_path, "r", encoding="utf-8") as f:
            corpus = json.load(f)
    else:
        corpus = [{"id": f"SYN-{i}", "query": f"Explain structure {i}"} for i in range(1, 51)]

    print("\n" + "=" * 75)
    print(" UNOTUSK LOKI v0.5.0 CONCURRENCY STRESS SUITE (Task D-3)")
    print(f" Target: {args.target_url} | Project: {args.project_id}")
    print(f" Baseline Single-User P95 Latency: {baseline_p95:.1f}ms")
    print("=" * 75)

    # Execute the three tiers
    tier_5 = asyncio.run(
        run_tier(
            tier_name="Tier 1 (5 Users)",
            users=5,
            queries=20,
            target_url=args.target_url,
            project_id=args.project_id,
            thinking_tier=args.thinking_tier,
            stream=args.stream,
            corpus=corpus,
            auth_token=args.auth_token,
            secret=args.secret,
        )
    )

    tier_10 = asyncio.run(
        run_tier(
            tier_name="Tier 2 (10 Users)",
            users=10,
            queries=30,
            target_url=args.target_url,
            project_id=args.project_id,
            thinking_tier=args.thinking_tier,
            stream=args.stream,
            corpus=corpus,
            auth_token=args.auth_token,
            secret=args.secret,
        )
    )

    tier_20 = asyncio.run(
        run_tier(
            tier_name="Tier 3 (20 Users)",
            users=20,
            queries=40,
            target_url=args.target_url,
            project_id=args.project_id,
            thinking_tier=args.thinking_tier,
            stream=args.stream,
            corpus=corpus,
            auth_token=args.auth_token,
            secret=args.secret,
        )
    )

    # Verification Gates
    # Gate 1: 5 Users (No severe degradation: within 1.5x baseline)
    p95_5 = tier_5["latency_ms"]["p95"]
    gate_5_pass = p95_5 <= (baseline_p95 * 1.5) and tier_5["error_rate_pct"] == 0.0

    # Gate 2: 10 Users (P95 <= 2.0x baseline)
    p95_10 = tier_10["latency_ms"]["p95"]
    gate_10_pass = p95_10 <= (baseline_p95 * 2.0) and tier_10["error_rate_pct"] == 0.0

    # Gate 3: 20 Users (Controlled queuing, error rate <= 2.0%)
    gate_20_pass = tier_20["error_rate_pct"] <= 2.0

    all_passed = gate_5_pass and gate_10_pass and gate_20_pass

    # Summary Table
    table = [
        [
            "Baseline (1 User)",
            "1",
            f"{baseline_p95:.1f}ms",
            "N/A",
            "0.0%",
            "REFERENCE",
        ],
        [
            "Tier 1 (5 Users)",
            "5",
            f"{p95_5:.1f}ms",
            f"{p95_5 / baseline_p95:.2f}x",
            f"{tier_5['error_rate_pct']}%",
            "PASS" if gate_5_pass else "FAIL",
        ],
        [
            "Tier 2 (10 Users)",
            "10",
            f"{p95_10:.1f}ms",
            f"{p95_10 / baseline_p95:.2f}x",
            f"{tier_10['error_rate_pct']}%",
            "PASS" if gate_10_pass else "FAIL",
        ],
        [
            "Tier 3 (20 Users)",
            "20",
            f"{tier_20['latency_ms']['p95']:.1f}ms",
            f"{tier_20['latency_ms']['p95'] / baseline_p95:.2f}x",
            f"{tier_20['error_rate_pct']}%",
            "PASS" if gate_20_pass else "FAIL",
        ],
    ]

    print("\n" + "=" * 75)
    print(" CONCURRENCY STRESS VERIFICATION SCORECARD (§9)")
    print("=" * 75)
    print(
        tabulate(
            table,
            headers=["Tier", "Users", "P95 Latency", "vs Baseline", "Errors", "Gate Verdict"],
            tablefmt="github",
        )
    )
    print("=" * 75)

    verdict_str = "PASS — All Concurrency Gates Satisfied (§9)" if all_passed else "FAIL — Concurrency Gates Not Met"
    print(f"\nFinal Verdict: {verdict_str}\n")

    # Save output JSON
    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = PROJECT_ROOT / out_path
    out_path.parent.mkdir(parents=True, exist_ok=True)

    summary_payload = {
        "metadata": {
            "timestamp": time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime()),
            "target_url": args.target_url,
            "project_id": args.project_id,
            "baseline_p95_ms": baseline_p95,
            "all_gates_passed": all_passed,
            "verdict": verdict_str,
        },
        "gates": {
            "tier_5_users": {
                "passing_criteria": "P95 <= 1.5x baseline and Error Rate == 0%",
                "p95_ms": p95_5,
                "passed": gate_5_pass,
            },
            "tier_10_users": {
                "passing_criteria": "P95 <= 2.0x baseline and Error Rate == 0%",
                "p95_ms": p95_10,
                "passed": gate_10_pass,
            },
            "tier_20_users": {
                "passing_criteria": "Controlled queuing, Error Rate <= 2.0%",
                "p95_ms": tier_20["latency_ms"]["p95"],
                "passed": gate_20_pass,
            },
        },
        "tiers": {
            "tier_5": tier_5,
            "tier_10": tier_10,
            "tier_20": tier_20,
        },
    }

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(summary_payload, f, indent=2)

    print(f"Results archived to:\n  file:///{out_path.as_posix()}\n")


if __name__ == "__main__":
    main()
