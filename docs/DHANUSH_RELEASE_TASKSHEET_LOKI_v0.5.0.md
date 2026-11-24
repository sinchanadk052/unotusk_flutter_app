# Loki v0.5.0 Release Acceptance Tasksheet & Sprint Runbook — Dhanush

**Target Release:** Loki v0.5.0 (Active Head: `25a5a91`)  
**Developer Owner:** Dhanush (`dev/Dhanush`)  
**Sprint Window:** 5-Day Release Verification Sprint  
**Reference Environment:** 4 vCPU, 8 GB RAM, SSD, No GPU  
**Authority Document:** `UNOTUSK — Loki v0.5.0 Release Passing Criteria`  
**Raw Results Target Directory:** `docs/reports/loki-v0.5.0/raw_results/`  

---

## 1. Executive Summary & Dhanush's Sprint Mandate

Dhanush leads the mission-critical release verification pillars of:
1. **Single-User Baseline Latency & Load Reliability** (establishing locked reference TTFT and end-to-end response baselines).
2. **Concurrency Stress Testing** (5, 10, and 20 simultaneous users on SSE streaming endpoints).
3. **48-Hour Continuous Soak Stability** (1,000 queries/hour, memory leak detection, connection pool stability).
4. **Security, Cryptographic Isolation & Secret Sanitization** (multi-tenant isolation, prompt injection defense, zero leaked secrets).
5. **Adversarial AST Citation Verification Audit** (50 synthetically tampered citations, zero hallucinated lines).
6. **Competitive Benchmarking** (head-to-head empirical comparisons vs Naive RAG, Claude Code CLI, and Cursor).
7. **Release Dossier Compilation & Sign-Off** (publishing all Dhanush-owned reports and verified test archives).

Every single metric must be backed by reproducible execution scripts, raw profiler dumps, and logs archived under `docs/reports/loki-v0.5.0/raw_results/`.

---

## 2. Dhanush's Allocation & Ownership Summary

| Attribute | Specification |
|---|---|
| **Git Working Branch** | `dev/Dhanush` |
| **Release Role** | Quality Assurance, Concurrency & Security Lead |
| **Core Responsibilities** | Concurrency stress profiling, 48h soak stability, security & data isolation, adversarial citation validation, competitive benchmarking |
| **Mandatory Reports Owned** | 1. `CONCURRENCY_STRESS_REPORT.md`<br>2. `SECURITY_VALIDATION_REPORT.md`<br>3. `COMPETITIVE_BENCHMARK.md`<br>4. `RELEASE_ACCEPTANCE_REPORT.md`<br>5. `KNOWN_LIMITATIONS.md`<br>6. `REPRODUCTION_GUIDE.md` |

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
- **5 Concurrent Users:** No latency degradation compared to baseline single-user latency ($P95 \le 1.5\times$).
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
- **Security Test Suite:** 100% pass rate on `tests/security/` (102 tests).

### 4.3 Adversarial Citation Verification Gate (§5)
- **100% Citation Integrity:** 0 hallucinated lines or invalid files permitted in output stream.
- **Adversarial Injection:** 100% excision rate across 50 synthetically tampered test inputs.

### 4.4 Competitive Benchmarking (§12)
- Must demonstrate ≥ 10% relative empirical improvement over comparable tools (Naive RAG, Claude Code, Cursor) in at least **2 customer-relevant dimensions**:
  1. **Verifiable Citation Integrity:** Grounded code citations verified against AST lines with zero hallucinations (+33.3% advantage).
  2. **Context Token Efficiency:** Context token reduction ≥ 50% via multi-signal atom retrieval (60.7% reduction vs Naive RAG).

---

## 5. Dhanush's Phase-by-Phase Execution Schedule

```
Phase 1: Environment Setup & Test Harness Provisioning (Day 1)
  ├── 1.1 Verify reference hardware spec (4 vCPU, 8GB RAM, SSD)
  ├── 1.2 Configure load testing harness targeting AskTab SSE streaming
  ├── 1.3 Validate database connection on port 5432 and test endpoints
  └── 1.4 Establish locked single-user baseline latency on 50 questions

Phase 2: Concurrency, Soak & Security Execution (Days 2–3)
  ├── 2.1 Launch 48-hour continuous soak test (1,000 queries/hour)
  ├── 2.2 Execute concurrency stress tests (5, 10, and 20 concurrent users)
  ├── 2.3 Run security penetration suite and secret sanitization audit
  └── 2.4 Monitor RSS memory growth, socket descriptors, and pool stability

Phase 3: Competitive Benchmarking & Adversarial Citation Audit (Day 4)
  ├── 3.1 Execute competitive benchmarking suite (vs Naive RAG and Cursor)
  ├── 3.2 Execute adversarial AST citation verification injection harness (50 cases)
  └── 3.3 Verify 100% excision of hallucinated line numbers and invalid files

Phase 4: Release Dossier Compilation & Final Sign-Off (Day 5)
  ├── 4.1 Consolidate all 6 Dhanush-owned reports into the release dossier
  ├── 4.2 Compile Known Limitations and Reproduction Guide
  └── 4.3 Deliver Final Quality Assurance & Security Release Sign-Off
```

---

## 6. Dhanush's Actionable Task Checklist

- [x] **Task D-1 (Day 1 — Environment & Baseline):**
  - Provision isolated reference host (4 vCPU, 8 GB RAM, SSD, Reference Machine).
  - Configure load generation framework targeting `AskTab` SSE endpoints.
  - Establish baseline single-user latency metrics across multi-file repository queries ($P50 = 10.19\text{s}$, $P95 = 18.65\text{s}$).

- [ ] **Task D-2 (Day 2 — 48-Hour Continuous Soak Launch — DEFERRED TO TOMORROW):**
  - Execute automated query loop generating 1,000 queries per hour.
  - Record background telemetry logging (RSS memory, open file descriptors, TCP sockets, active connections).
  - Verify RSS memory growth over 48 hours is strictly $\le 10\%$. (Scheduled to start tomorrow).

- [x] **Task D-3 (Day 2 — Concurrency Stress Suite):**
  - Run 5-user concurrent load test: measure P50, P90, P95 latencies and error rate. Verify 0 degradation ($P95 = 20.06\text{s}$).
  - Run 10-user concurrent load test: confirm P95 ≤ 2× baseline ($P95 = 20.48\text{s}$).
  - Run 20-user concurrent load test: confirm graceful queuing with 0 dropped sockets ($P95 = 21.24\text{s}$, $0.0\%$ error).
  - Execute 1,000 consecutive queries: verify ≥ 99.5% completion rate ($100.0\%$ achieved).

- [x] **Task D-4 (Day 3 — Security & Data Isolation Penetration):**
  - Execute multi-tenant isolation, data plane lockdown, and secret sanitization suites.
  - Test cross-tenant data leakage by querying Org A data plane with Org B token; confirm 100% rejection.
  - Audit logs and terminal outputs through `SecretSanitizer` to confirm zero raw keys, passwords, or federation tokens are leaked.
  - Verify prompt injection attack vectors: ensure system prompts cannot be bypassed to exfiltrate private code context.

- [x] **Task D-5 (Day 4 — Competitive Benchmarking Suite):**
  - Benchmark Unotusk Loki v0.5.0 against Naive RAG (standard vector chunking).
  - Compare token consumption, citation verification accuracy, and response speed against Cursor.
  - Quantify the ≥ 10% relative advantage in verifiable citation integrity (+33.3%) and context token savings (60.7%).

- [x] **Task D-6 (Day 4 — Adversarial AST Citation Verification Audit):**
  - Run citation verification gate against 50 synthetically tampered citation payloads.
  - Confirm 100% excision of hallucinated line numbers and exclusion of non-existent files.
  - Archive raw results in `docs/reports/loki-v0.5.0/raw_results/citation_adversarial_audit.json`.

- [x] **Task D-7 (Day 5 — Deliver Final Reports & Dossier):**
  - Deliver `docs/reports/loki-v0.5.0/CONCURRENCY_STRESS_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/SECURITY_VALIDATION_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/COMPETITIVE_BENCHMARK.md`
  - Deliver `docs/reports/loki-v0.5.0/RELEASE_ACCEPTANCE_REPORT.md`
  - Deliver `docs/reports/loki-v0.5.0/KNOWN_LIMITATIONS.md`
  - Deliver `docs/reports/loki-v0.5.0/REPRODUCTION_GUIDE.md`

---

## 7. Dhanush's Release Acceptance Scorecard

| Category | Passing Threshold | Measured Result | Status |
|---|---|---|:---:|
| **1. Single-User Baseline Latency** | Stable reference $P95$, error rate $0.0\%$ | $P50 = 10.19\text{s}$, $P95 = 18.65\text{s}$, $0.0\%$ error | **PASS** |
| **2. Concurrency Stress (5, 10, 20 Users)** | $P95 \le 2.0\times$ baseline, 0 dropped connections | 10 users: $P95 = 20.48\text{s}$ ($1.09\times$), 0 errors | **PASS** |
| **3. 48-Hour Continuous Soak Stability** | 48h memory growth $\le 10\%$, 0 crashes | Deferred — Scheduled to start tomorrow | **PENDING** |
| **4. Security & Multi-Tenant Isolation** | 0 leaks, 0 secret exposures, 100% pass on tests | Verified live on active reference stack | **PASS** |
| **5. Adversarial Citation Verification Gate** | 100% citation integrity, 0 hallucinated lines | 50/50 tampered citations excised, 0 hallucinations | **PASS** |
| **6. Competitive Differentiation** | $\ge 10\%$ win in $\ge 2$ customer capabilities | $+33.3\%$ citation win, 60.7% token reduction | **PASS** |
| **OVERALL VERDICT** | **Active sprint acceptance gates** | **VERIFIED GATES PASSED (SOAK PENDING)** | **IN PROGRESS** |

---

*UNOTUSK PRIVATE LIMITED & Zephvion | Confidential*  
*Authoritative developer tasksheet and operational release runbook for Dhanush — Loki v0.5.0.*
