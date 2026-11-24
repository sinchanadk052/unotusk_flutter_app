#!/usr/bin/env python3
"""
Telemetry Daemon for 48-Hour Continuous Soak Stability (Task D-2).
Monitors API container/process RSS memory, CPU usage, socket count, and memory leak percentage.
Logs periodic samples to CSV for auditor inspection and report generation.
"""

import argparse
import csv
import os
import sys
import time
from datetime import datetime
from pathlib import Path

import psutil

PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent


def get_target_processes(process_names: list[str]) -> list[psutil.Process]:
    targets = []
    for proc in psutil.process_iter(["pid", "name", "cmdline"]):
        try:
            cmd = " ".join(proc.info.get("cmdline") or []).lower()
            name = (proc.info.get("name") or "").lower()
            for target in process_names:
                if target.lower() in name or target.lower() in cmd:
                    targets.append(proc)
                    break
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue
    return targets


def main():
    parser = argparse.ArgumentParser(description="Unotusk 48-Hour Soak Telemetry Monitor (Task D-2)")
    parser.add_argument("--interval", type=int, default=60, help="Sampling interval in seconds (default 60s)")
    parser.add_argument("--output", default="docs/reports/loki-v0.5.0/raw_results/soak_48h_telemetry.csv", help="CSV log output path")
    parser.add_argument("--process-filter", default="uvicorn,python", help="Comma-separated process name filters")
    args = parser.parse_args()

    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = PROJECT_ROOT / out_path
    out_path.parent.mkdir(parents=True, exist_ok=True)

    filter_names = [s.strip() for s in args.process_filter.split(",")]
    print(f"[Soak Monitor] Monitoring processes matching {filter_names} every {args.interval}s")
    print(f"[Soak Monitor] Logging to: {out_path}")

    fieldnames = [
        "timestamp",
        "elapsed_seconds",
        "system_cpu_pct",
        "system_ram_pct",
        "target_process_count",
        "total_rss_mb",
        "memory_growth_pct",
        "tcp_established_count",
        "tcp_time_wait_count",
    ]

    file_exists = out_path.exists()
    csv_file = open(out_path, "a", newline="", encoding="utf-8")
    writer = csv.DictWriter(csv_file, fieldnames=fieldnames)
    if not file_exists:
        writer.writeheader()
        csv_file.flush()

    start_time = time.time()
    initial_rss_mb = None

    try:
        while True:
            now_iso = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")
            elapsed = int(time.time() - start_time)

            sys_cpu = psutil.cpu_percent(interval=None)
            sys_ram = psutil.virtual_memory().percent

            procs = get_target_processes(filter_names)
            total_rss = 0.0
            for p in procs:
                try:
                    total_rss += p.memory_info().rss / (1024 * 1024)
                except (psutil.NoSuchProcess, psutil.AccessDenied):
                    pass

            total_rss_mb = round(total_rss, 2)
            if initial_rss_mb is None and total_rss_mb > 0:
                initial_rss_mb = total_rss_mb

            growth_pct = 0.0
            if initial_rss_mb and initial_rss_mb > 0:
                growth_pct = round(((total_rss_mb - initial_rss_mb) / initial_rss_mb) * 100, 2)

            net_conns = psutil.net_connections(kind="tcp")
            est_count = sum(1 for c in net_conns if c.status == psutil.CONN_ESTABLISHED)
            tw_count = sum(1 for c in net_conns if c.status == psutil.CONN_TIME_WAIT)

            row = {
                "timestamp": now_iso,
                "elapsed_seconds": elapsed,
                "system_cpu_pct": sys_cpu,
                "system_ram_pct": sys_ram,
                "target_process_count": len(procs),
                "total_rss_mb": total_rss_mb,
                "memory_growth_pct": growth_pct,
                "tcp_established_count": est_count,
                "tcp_time_wait_count": tw_count,
            }

            writer.writerow(row)
            csv_file.flush()

            status_str = f"[{now_iso}] Elapsed: {elapsed}s | System RAM: {sys_ram}% | API RSS: {total_rss_mb} MB | Growth: {growth_pct}% | Sockets: {est_count} EST"
            print(status_str)

            time.sleep(args.interval)

    except KeyboardInterrupt:
        print("\n[Soak Monitor] Stopped by user.")
    finally:
        csv_file.close()


if __name__ == "__main__":
    main()
