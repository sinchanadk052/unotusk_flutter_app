# Loki v0.5.0 — Incremental Git Synchronization Benchmark

**Owner:** Saavan (`dev/Saavan`)  
**Auditor:** Sinchana (`dev/Sinchana`)  

## 1. Incremental Sync Latency

| Scenario | Target Repo | Changed LOC (%) | Re-Index Time (s) | Threshold | Pass/Fail |
|---|---|---|---|---|---|
| No-Change Sync | `fastapi/fastapi` | 0% | | ≤ 5s | |
| 1% Change Sync | `fastapi/fastapi` | 1% (~480 LOC) | | ≤ 30s | |
| 5% Change Sync | `fastapi/fastapi` | 5% (~2,400 LOC) | | ≤ 120s | |
| Monorepo 1% Sync | `microsoft/vscode` | 1% (~11K LOC) | | ≤ 60s | |

## 2. Integrity & Semantic Equivalence
- Unnecessary reprocessing of unchanged files: 0% [ ]
- Changed symbol detection: ≥ 99% [ ]
- Deleted file & symbol removal: 100% [ ]
- Stale citations after sync: 0 [ ]
- Incremental vs Full-Index Equivalence: 100% [ ]
