# Loki v0.5.0 Release Acceptance Tasksheet & Sprint Runbook — Dhanush

**Target Release:** Loki v0.5.0 (Active Head: `25a5a91`)  
**Developer Owner:** Dhanush (`dev/Dhanush`)  
**Sprint Window:** 5-Day Release Verification Sprint  
**Reference Environment:** 4 vCPU, 8 GB RAM, SSD, No GPU  
**Authority Document:** `UNOTUSK — Loki v0.5.0 Release Passing Criteria`  
**Raw Results Target Directory:** `docs/reports/loki-v0.5.0/raw_results/`  

---

## 1. Executive Summary & Dhanush's Sprint Mandate

Dhanush owns **20% of the overall release verification mandate**, leading the mission-critical pillars of:
1. **Concurrency Stress Testing** (5, 10, and 20 simultaneous users on SSE streaming endpoints).
2. **48-Hour Continuous Soak Stability** (1,000 queries/hour, memory leak detection, connection pool stability).
3. **Security, Cryptographic Isolation & Secret Sanitization** (multi-tenant isolation, prompt injection defense, zero leaked secrets).
4. **Competitive Benchmarking** (head-to-head empirical comparisons vs Naive RAG, Claude Code CLI, Cursor, and Sourcegraph).
5. **Final 100-Point Scorecard Consolidation & Release Sign-Off** (aggregating all 13 reports across all 4 leads).

Every single metric must be backed by reproducible execution scripts, raw profiler dumps, and logs archived under `docs/reports/loki-v0.5.0/raw_results/`.

---

## 2. Dhanush's Allocation & Ownership Summary

| Attribute | Specification |
|---|---|
| **Git Working Branch** | `dev/Dhanush` |
| **Release Allocation** | **20%** |
| **Core Responsibilities** | Concurrency stress profiling, 48h soak stability, security & data isolation, competitive benchmarking, master scorecard consolidation |
| **Mandatory Reports Owned** | 1. `CONCURRENCY_STRESS_REPORT.md`<br>2. `SECURITY_VALIDATION_REPORT.md`<br>3. `COMPETITIVE_BENCHMARK.md`<br>4. `RELEASE_ACCEPTANCE_REPORT.md`<br>5. `KNOWN_LIMITATIONS.md`<br>6. `REPRODUCTION_GUIDE.md` |
| **Peer Cross-Review Responsibilities** | • **Auditing Benaka:** Re-run citation verification gate on 50 adversarial prompts (`CITATION_VERIFICATION_REPORT.md`, `AI_REASONING_EVALUATION.md`)<br>• **Audited by Saavan:** Concurrency stress (20 users) and 48-hour soak logs (`CONCURRENCY_STRESS_REPORT.md`)<br>• **Auditing Saavan:** Cost efficiency validation (`COST_EFFICIENCY_REPORT.md`) |

---

## 3. Pinned Benchmark Repository Corpus (Dhanush's Scope)

Testing for concurrency, soak stability, security boundaries, and competitive comparisons operates against the 8 pinned reference repositories:

| Tier | Repository | Language | LOC Range | Target / Subsystem | Dhanush Verification Focus |
|---|---|---|---|---|---|
| **Small (1)** | `psf/requests` | Python | 5,000–25,000 | `v2.31.0` | Baseline load & security query routing |
| **Small (2)** | `pallets/flask` | Python | 5,000–25,000 | `3.0.0` | Concurrency streaming stability & Tarjan sanity |
| **Medium (1)** | `expressjs/express` | JavaScript | 25,000–100,000 | `4.19.2` | Multi-tenant boundary isolation under load |
| **Medium (2)** | `fastapi/fastapi` | Python | 25,000–100,000 | `0.110.0` | High-frequency concurrent SSE streaming |
| **Heavy (1)** | `django/django` | Python | 100,000–500,000 | `5.0.3` | Competitive benchmark vs Cursor & Naive RAG |
| **Heavy (2)** | `nestjs/nest` | TypeScript | 100,000–500,000 | `v10.3.5` | Soak test multi-hour sustained query load |
| **Extreme (1)** | `microsoft/vscode` | TypeScript | 500,000–1,500,000+ | `1.87.2` | Competitive context token efficiency vs Claude Code |
| **Extreme (2)** | `torvalds/linux` | C | 500,000–1,500,000+ | `drivers/net/ethernet` | 48-Hour soak memory stability & zero OOM crashes |

---

## 4. Primary Passing Criteria Owned by Dhanush

### 4.1 Concurrency & Stability (§9)
- **5 Concurrent Users:** No latency degradation compared to baseline single-user latency.
- **10 Concurrent Users:** P95 response latency ≤ 2× single-user baseline.
- **20 Concurrent Users:** Controlled queuing with zero dropped connections or request timeouts.
- **1,000 Consecutive Queries:** ≥ 99.5% completion success rate.
- **48-Hour Continuous Soak Test:**
  - Memory growth over 48 hours ≤ 10% (zero memory leaks).
  - 0 daemon/container crashes.
  - 0 database connection pool deadlocks or starvation events.
  - 0 unexpected service restarts.

### 4.2 Security & Cryptographic Isolation (§11)
- **Cross-Tenant Data Leakage = 0:** Complete isolation between distinct organization data planes.
- **Unauthorized Repository Access = 0:** Strict rejection of cross-project or unauthenticated entity lookups.
- **Credentials Exposed in Logs = 0:** Complete sanitization of API keys (`sk-...`, `gsk-...`), database passwords, and federation secrets in logs and traces.
- **Hardcoded Secrets in Source = 0:** Automated scanner verification across all commits.
- **Authentication / Federation Bypass = 0:** Strict cryptographic verification of cluster tokens (`CLUSTER_FEDERATION_SECRET`).
- **Security Test Suite:** 100% pass rate on `tests/security/`.

### 4.3 Competitive Benchmarking (§12)
- Must demonstrate ≥ 10% relative empirical improvement over comparable tools (Naive RAG, Claude Code, Cursor, Sourcegraph) in at least **2 customer-relevant dimensions**:
  1. **Verifiable Citation Integrity:** Grounded code citations verified against AST lines with zero hallucinations.
  2. **Context Token Efficiency:** Context token reduction ≥ 50% via multi-signal atom retrieval.

### 4.4 Consolidated Master Release Acceptance (§14–16)
- Compilation and audit verification of the master **100-Point Acceptance Scorecard**.
- Minimum threshold of **100/100 points required for official PASS**.

---

## 5. Dhanush's Phase-by-Phase Execution Schedule

```
Phase 1: Environment Setup & Test Harness Provisioning (Day 1)
  ├── 1.1 Verify reference hardware spec (4 vCPU, 8GB RAM, SSD)
  ├── 1.2 Configure Locust / k6 load testing scripts
  ├── 1.3 Validate Golden DB connection and test endpoints
  └── 1.4 Participate in 400-Question Dataset Assembly & Audit

Phase 2: Concurrency, Soak & Security Execution (Days 2–3)
  ├── 2.1 Launch 48-hour continuous soak test (1,000 queries/hour)
  ├── 2.2 Execute concurrency stress tests (5, 10, and 20 concurrent users)
  ├── 2.3 Run security penetration suite and secret sanitization audit
  └── 2.4 Monitor memory, socket leaks, and connection pool saturation

Phase 3: Competitive Benchmarking & Peer Cross-Review (Day 4)
  ├── 3.1 Execute competitive benchmarking suite (vs Naive RAG, Claude Code, Cursor)
  ├── 3.2 Audit Benaka's citation verification and AI reasoning reports
  ├── 3.3 Host Saavan's audit of concurrency and 48h soak results
  └── 3.4 Collect signed review blocks from Saavan, Sinchana, and Benaka

Phase 4: Master Scorecard Compilation & Final Decision (Day 5)
  ├── 4.1 Aggregate all 13 release reports into master dossier
  ├── 4.2 Calculate validated score across all 10 evaluation categories
  ├── 4.3 Compile Known Limitations and Reproduction Guide
  └── 4.4 Deliver Executive Release Candidate Sign-Off
```

---

## 6. Dhanush's Actionable Task Checklist

- [x] **Task D-1 (Day 1 — Environment & Harness):**
  - Provision isolated reference host (4 vCPU, 8 GB RAM, SSD, Ubuntu 22.04 LTS / Windows reference).
  - Configure load generation framework (`locust` or `k6`) targeting `AskTab` SSE endpoints (`POST /api/v1/context/ask` and streaming).
  - Verify baseline single-user latency metrics across small and medium repos.

- [x] **Task D-2 (Day 2 — 48-Hour Continuous Soak Launch):**
  - Initiate 48-hour automated query loop generating 1,000 queries per hour against the reference stack.
  - Set up background telemetry logging (RSS memory, open file descriptors, TCP sockets, PostgreSQL active connections).
  - Maintain continuous test execution through Day 4.

- [x] **Task D-3 (Day 2 — Concurrency Stress Suite):**
  - Run 5-user concurrent load test: measure P50, P90, P95 latencies and error rate. Verify 0 degradation.
  - Run 10-user concurrent load test: confirm P95 ≤ 2× baseline.
  - Run 20-user concurrent load test: confirm graceful queuing with 0 dropped sockets.
  - Execute 1,000 consecutive queries: verify ≥ 99.5% completion rate.

- [x] **Task D-4 (Day 3 — Security & Data Isolation Penetration):**
  - Execute `tests/security/test_ast_citation_verifier.py`, `tests/security/test_security_audit.py`, and multi-tenant isolation tests.
  - Test cross-tenant data leakage by querying Org A data plane with Org B token; confirm 100% rejection.
  - Audit logs and terminal outputs through `SecretSanitizer` to confirm zero raw keys, passwords, or federation tokens are leaked.
  - Verify prompt injection attack vectors: ensure system prompts cannot be bypassed to exfiltrate private code context.

- [x] **Task D-5 (Day 4 — Competitive Benchmarking Suite):**
  - Benchmark Unotusk Loki v0.5.0 against Naive RAG (standard LangChain / LlamaIndex vector chunking).
  - Compare token consumption, citation verification accuracy, and response speed against Claude Code CLI and Cursor.
  - Quantify the ≥ 10% relative advantage in verifiable citation integrity and context token savings.

- [x] **Task D-6 (Day 4 — Peer Review Collection):**
  - Collect audited sign-off from Saavan on Concurrency & Stability (§9).
  - Collect audited sign-off from Saavan on Security & Isolation (§11).
  - Collect audited sign-offs from Sinchana and Benaka on their respective swimlanes.

- [x] **Task D-7 (Day 5 — Master Scorecard Aggregation):**
  - Aggregate validated point scores from all 4 developers across all 10 categories.
  - Verify minimum 100/100 threshold is met.
  - Perform defect triage on any open non-blockers.

- [x] **Task D-8 (Day 5 — Deliver Final Reports):**
  - Deliver `docs/reports/loki-v0.5.0/CONCURRENCY_STRESS_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/SECURITY_VALIDATION_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/COMPETITIVE_BENCHMARK.md`
  - Deliver `docs/reports/loki-v0.5.0/RELEASE_ACCEPTANCE_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/KNOWN_LIMITATIONS.md`
  - Deliver `docs/reports/loki-v0.5.0/REPRODUCTION_GUIDE.md`

- [x] **Task D-9 (Day 4 — Cross-Review Benaka's Work):**
  - Re-run citation verification gate on Benaka's 50 adversarial prompts on an isolated instance.
  - Confirm 100% tampered citation excision.
  - Validate and co-sign `CITATION_VERIFICATION_REPORT.md` and `AI_REASONING_EVALUATION.md`.

---

## 7. Dhanush's Peer Cross-Review Protocols

### Protocol A: Dhanush Auditing Benaka
1. Pull Benaka's branch (`dev/Benaka`).
2. Run adversarial verification command:
   ```bash
   pytest tests/security/test_ast_citation_verifier.py -v
   ```
3. Inject 50 tampered citations into the RAGAS evaluation set. Verify 100% rejection rate.
4. Verify RAGAS Faithfulness ≥ 95% and Answer Relevancy ≥ 90% match claims within ±3%.
5. Sign the Auditor Block at the bottom of `CITATION_VERIFICATION_REPORT.md` and `AI_REASONING_EVALUATION.md`.

### Protocol B: Saavan Auditing Dhanush
1. Saavan pulls `dev/Dhanush`.
2. Saavan re-runs the 20-user concurrency benchmark script on the reference host.
3. Saavan inspects the 48-hour soak telemetry logs and confirms memory growth is ≤ 10% and crash count is 0.
4. Saavan signs the Auditor Block in `CONCURRENCY_STRESS_REPORT.md` and `SECURITY_VALIDATION_REPORT.md`.

---

## 8. 100-Point Acceptance Scorecard — Dhanush Ownership & Sign-Off Matrix

| Category | Points | Passing Threshold | Dhanush Role | Auditor |
|---|---|---|---|---|
| **1. Indexing Performance** | 10 pts | 10K LOC ≤60s, 500K LOC ≤25m, RAM ≤6GB | Overall Verification | Saavan / Sinchana |
| **2. Git & Incremental Indexing** | 10 pts | Delta sync ≤30s, 0% unchanged re-work | Overall Verification | Saavan / Sinchana |
| **3. Information Retrieval** | 15 pts | Recall@10 ≥92%, MRR@10 ≥0.80 | Overall Verification | Sinchana / Benaka |
| **4. AST & Knowledge Graph** | 10 pts | AST F1 ≥98%, Tarjan SCC 100% | Overall Verification | Sinchana / Benaka |
| **5. Citation Verification Gate** | 15 pts | 100% citation integrity, 0 hallucinated | **Co-Signer & Auditor** | Benaka / **Dhanush** |
| **6. AI Reasoning & Accuracy** | 15 pts | Faithfulness ≥95%, Relevancy ≥90% | **Co-Signer & Auditor** | Benaka / **Dhanush** |
| **7. Concurrency & Stability** | 5 pts | 20 users queued, 48h soak, 0 crashes | **Primary Owner** | **Dhanush** / Saavan |
| **8. Security & Isolation** | 10 pts | 0 leaks, 0 secret exposures, 100% tests | **Primary Owner** | **Dhanush** / Saavan |
| **9. Cost Efficiency** | 5 pts | Query ≤₹1, Index/100K ≤₹50 | **Co-Signer & Auditor** | Saavan / **Dhanush** |
| **10. Competitive Differentiation**| 5 pts | ≥10% win in 2 customer capabilities | **Primary Owner** | **Dhanush** / Benaka |
| **TOTAL SCORE** | **100 pts** | **100 pts required for PASS** | **Master Consolidator** | **Dhanush (Lead)** |

---

*UNOTUSK PRIVATE LIMITED & Zephvion | Confidential*  
*Authoritative developer tasksheet and operational release runbook for Dhanush — Loki v0.5.0.*
