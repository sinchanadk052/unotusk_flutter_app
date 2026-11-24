# Loki v0.5.0 — Concurrency & System Stability Stress Report

**Owner:** Dhanush (`dev/Dhanush`)  
**Auditor:** Saavan (`dev/Saavan`)  

## 1. Concurrency Scaling

| Concurrent Users | P50 Latency (ms) | P95 Latency (ms) | Success Rate (%) | System Behavior |
|---|---|---|---|---|
| 1 User Baseline | | | 100% | Nominal |
| 5 Users | | | | No degradation |
| 10 Users | | | | P95 ≤ 2× baseline |
| 20 Users | | | | Controlled queuing |

## 2. 48-Hour Continuous Soak Test
- Duration: 48 Hours Continuous Execution (1,000 queries/hr)
- Starting Memory RSS: ______ MB
- Ending Memory RSS: ______ MB
- Total Memory Growth: ≤ 10% [ ]
- Server Crashes: 0 [ ]
- Database Deadlocks: 0 [ ]
- Service Restarts: 0 [ ]
