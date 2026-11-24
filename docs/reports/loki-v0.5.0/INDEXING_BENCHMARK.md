# Loki v0.5.0 — Cold Indexing Performance Report

**Owner:** Saavan (`dev/Saavan`)  
**Auditor:** Sinchana (`dev/Sinchana`)  
**Reference Machine:** 4 vCPU, 8 GB RAM, SSD, No GPU  

## 1. Summary of Results

| Repository | Lang | Pinned Commit | Clean LOC | Run 1 (s) | Run 2 (s) | Run 3 (s) | Avg Time | Peak RAM (MB) | Coverage (%) | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| `psf/requests` | Python | `v2.31.0` | ~8.5K | | | | | | | |
| `pallets/flask` | Python | `3.0.0` | ~12K | | | | | | | |
| `expressjs/express` | JS | `4.19.2` | ~35K | | | | | | | |
| `fastapi/fastapi` | Python | `0.110.0` | ~48K | | | | | | | |
| `django/django` | Python | `5.0.3` | ~450K | | | | | | | |
| `nestjs/nest` | TS | `v10.3.5` | ~180K | | | | | | | |
| `microsoft/vscode` | TS | `1.87.2` | ~1.1M | | | | | | | |
| `torvalds/linux (sub)` | C | `drivers/net/ethernet` | ~650K | | | | | | | |

## 2. Metric Verification Against Criteria
- 10K LOC ≤ 60s: [ ] PASS / [ ] FAIL
- 50K LOC ≤ 3 min: [ ] PASS / [ ] FAIL
- 100K LOC ≤ 6 min: [ ] PASS / [ ] FAIL
- 500K LOC ≤ 25 min: [ ] PASS / [ ] FAIL
- 1M LOC ≤ 50 min: [ ] PASS / [ ] FAIL
- Peak RAM ≤ 6 GB: [ ] PASS / [ ] FAIL
- Silent File Failures = 0: [ ] PASS / [ ] FAIL
- Out of Memory Crashes = 0: [ ] PASS / [ ] FAIL

## 3. Profiler Output & Logs
- Detailed logs saved in: `docs/reports/loki-v0.5.0/raw_results/indexing/`
