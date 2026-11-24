# Loki v0.5.0 Release Acceptance Master Tasksheet & Sprint Runbook

**Target Release:** Loki v0.5.0 (Active Head: `25a5a91`)  
**Sprint Window:** 5-Day Release Verification Sprint  
**Reference Environment:** 4 vCPU, 8 GB RAM, SSD, No GPU  
**Authority Document:** `UNOTUSK — Loki v0.5.0 Release Passing Criteria`  

---

## 1. Executive Summary & Sprint Mandate

The objective of this release is to prove through reproducible empirical evidence that **Loki v0.5.0 is accurate, reliable, scalable, resource-efficient, and commercially ready for customer deployment**. 

Every metric must be backed by raw logs, profiler data, and reproducible execution scripts stored in `docs/reports/loki-v0.5.0/raw_results/`.

---

## 2. Developer Allocation & Ownership Matrix

| Developer | Git Branch | Allocation | Core Responsibilities | Mandatory Reports Owned |
|---|---|---|---|---|
| **Saavan** | `dev/Saavan` | **25%** | Cold indexing, Git synchronization, incremental delta caching, memory profiling, cost efficiency | `INDEXING_BENCHMARK.md`<br>`GIT_INCREMENTAL_BENCHMARK.md`<br>`COST_EFFICIENCY_REPORT.md` |
| **Sinchana** | `dev/Sinchana` | **25%** | Polyglot AST extraction, knowledge graph construction, Tarjan SCC cycle detection, multi-signal retrieval | `AST_KG_ACCURACY_REPORT.md`<br>`RETRIEVAL_EVALUATION.md` |
| **Benaka** | `dev/Benaka` | **30%** | Cryptographic AST citation verification gate, AI answer quality (RAGAS), hallucination audits, query P95 latencies | `CITATION_VERIFICATION_REPORT.md`<br>`AI_REASONING_EVALUATION.md` |
| **Dhanush** | `dev/Dhanush` | **20%** | Concurrency stress testing, 48h soak stability, security & data isolation, competitive benchmarking, scorecard integration | `CONCURRENCY_STRESS_REPORT.md`<br>`SECURITY_VALIDATION_REPORT.md`<br>`COMPETITIVE_BENCHMARK.md`<br>`RELEASE_ACCEPTANCE_REPORT.md` |

---

## 3. Pinned Benchmark Repository Corpus

Testing must occur across these 8 pinned real-world repositories to guarantee size and polyglot distribution:

| Tier | Repository | Language | Target LOC Range | Pinned Commit / Subsystem | Primary Verification Focus |
|---|---|---|---|---|---|
| **Small (1)** | `psf/requests` | Python | 5,000–25,000 | `v2.31.0` | Baseline cold indexing, AST scoping, clean citation tests |
| **Small (2)** | `pallets/flask` | Python | 5,000–25,000 | `3.0.0` | Tarjan SCC circular import detection, grounded context |
| **Medium (1)** | `expressjs/express` | JavaScript | 25,000–100,000 | `4.19.2` | JS dynamic symbol resolution, route AST extraction |
| **Medium (2)** | `fastapi/fastapi` | Python | 25,000–100,000 | `0.110.0` | Complex type annotations, multi-file dependency trees |
| **Heavy (1)** | `django/django` | Python | 100,000–500,000 | `5.0.3` | Cold indexing (≤25m), deep inheritance trees, HNSW vector search |
| **Heavy (2)** | `nestjs/nest` | TypeScript | 100,000–500,000 | `v10.3.5` | TS decorator parsing, dependency injection graph mapping |
| **Extreme (1)** | `microsoft/vscode` | TypeScript | 500,000–1,500,000+ | `1.87.2` | Monorepo incremental delta caching (≤30s for 1%), memory limits (≤6GB) |
| **Extreme (2)** | `torvalds/linux` | C | 500,000–1,500,000+ | Subsystem: `drivers/net/ethernet` | Deep C AST syntax parsing, graph scale, zero OOM |

*Note: In addition, language-specific AST test suites must run for Go, Rust, Java, and C# to confirm all 8 supported languages pass parsing criteria.*

---

## 4. Phase-Gated 5-Day Sprint Schedule

```
Phase 1: Environment & Corpus Provisioning (Day 1)
  ├── 1.1 Hardware spec lock (4 vCPU, 8GB RAM, SSD)
  ├── 1.2 Pinned repos cloned into /var/data/repos/
  ├── 1.3 Golden DB creation (Saavan)
  └── 1.4 400-Question Dataset Assembly & Audit (All Devs)

Phase 2: Deep Technical Execution & Profiling (Days 2–3)
  ├── Swimlane 1: Saavan (Indexing, Delta Sync, Cost)
  ├── Swimlane 2: Sinchana (AST, KG, Multi-Signal Retrieval)
  ├── Swimlane 3: Benaka (Citations, RAGAS Reasoning, Latency)
  └── Swimlane 4: Dhanush (Concurrency, Soak, Security)

Phase 3: Competitive Benchmarking & Cross-Review (Day 4)
  ├── 3.1 Competitive tests against Cursor, Claude Code, Codex, Naive RAG
  └── 3.2 Circular peer cross-reviews & replication audits

Phase 4: Scorecard Aggregation & Final Release Decision (Day 5)
  ├── 4.1 Compile 100-Point Acceptance Scorecard
  ├── 4.2 Defect triage & root cause analysis
  └── 4.3 Executive Release Candidate Sign-Off
```

---

## 5. Detailed Developer Swimlanes & Actionable Tasks

### 5.1 Swimlane: Saavan (`dev/Saavan`) — Weight 25%

#### Primary Passing Criteria:
- **Indexing Performance (§2):** 10K LOC ≤ 60s; 50K LOC ≤ 3m; 100K LOC ≤ 6m; 500K LOC ≤ 25m; 1M LOC ≤ 50m; Peak RAM ≤ 6GB; Silent file failures = 0; OOM crashes = 0.
- **Git Synchronization & Delta Caching (§3):** No-change sync ≤ 5s; 1% delta sync ≤ 30s; 5% delta sync ≤ 120s; Unnecessary reprocessing = 0%; Deleted symbol removal = 100%; Incremental vs full index = 100% semantic equivalence.
- **Cost Efficiency (§10):** Context token reduction ≥ 50%; Unnecessary repeated embedding calls = 0; Indexing cost per 100K LOC ≤ ₹50.

#### Step-by-Step Task Checklist:
- [ ] **Task S-1 (Day 1):** Provision isolated reference instance (4 vCPU, 8 GB RAM, Ubuntu 22.04 LTS).
- [ ] **Task S-2 (Day 1):** Clone the 8 pinned benchmark repositories into bare Git mirrors under `/var/data/repos/`.
- [ ] **Task S-3 (Day 1):** Execute initial cold index of all 8 repos using reference script `scripts/benchmarks/run_indexing.py`.
- [ ] **Task S-4 (Day 1):** Generate `golden_db_loki_v0.5.0.dump` and distribute to Sinchana, Benaka, and Dhanush.
- [ ] **Task S-5 (Day 2):** Conduct 3 consecutive cold-indexing runs per repository. Record peak memory using `memory_profiler` and total wall-clock duration.
- [ ] **Task S-6 (Day 2):** Benchmark incremental delta caching: simulate a 1% commit change and a 5% commit change across `fastapi` and `vscode`. Verify 0% re-processing of unchanged files.
- [ ] **Task S-7 (Day 3):** Test git rollback and branch switching synchronization. Verify stale citations = 0 after deletion.
- [ ] **Task S-8 (Day 3):** Profile token usage and API costs using Groq baseline. Calculate INR cost per 100K LOC.
- [ ] **Task S-9 (Day 4):** Deliver completed reports:
  - `docs/reports/loki-v0.5.0/INDEXING_BENCHMARK.md`
  - `docs/reports/loki-v0.5.0/GIT_INCREMENTAL_BENCHMARK.md`
  - `docs/reports/loki-v0.5.0/COST_EFFICIENCY_REPORT.md`
- [ ] **Task S-10 (Day 4):** Conduct Peer Cross-Review on Dhanush's concurrency and security test results.

---

### 5.2 Swimlane: Sinchana (`dev/Sinchana`) — Weight 25%

#### Primary Passing Criteria:
- **Information Retrieval Accuracy (§4):** Recall@5 ≥ 85% (Target 92%); Recall@10 ≥ 92% (Target 97%); Precision@5 ≥ 75%; MRR@10 ≥ 0.80; nDCG@10 ≥ 0.85; Exact symbol retrieval ≥ 95%; Cross-file retrieval ≥ 85%; Multi-hop retrieval ≥ 80%.
- **AST & Knowledge Graph Accuracy (§5):** AST parsing success ≥ 99%; Function extraction ≥ 98%; Class extraction ≥ 98%; Import relationship accuracy ≥ 97%; Symbol resolution F1 ≥ 95%; Tarjan SCC correctness = 100%; Duplicate graph entities = 0; Orphan references = 0.

#### Step-by-Step Task Checklist:
- [ ] **Task SI-1 (Day 1):** Restore Saavan's `golden_db_loki_v0.5.0.dump` on reference instance.
- [ ] **Task SI-2 (Day 1):** Assist in curating 50 ground-truth symbol queries for each of the 8 repos (400 total).
- [ ] **Task SI-3 (Day 2):** Run Tree-sitter AST validation suite across all 8 languages (Python, TS, JS, Go, Rust, Java, C#, C). Validate function, class, and method extraction against AST nodes.
- [ ] **Task SI-4 (Day 2):** Execute Tarjan SCC cycle detection against `pallets/flask` circular imports and synthetic cycle fixtures. Verify 100% mathematical cycle closure against reference networkx implementation.
- [ ] **Task SI-5 (Day 3):** Run `MultiSignalRanker` evaluation using `tests/unit/test_code_atom_real_repo_eval.py` and `tests/integration/test_atom_multisignal_retrieval_e2e.py`.
- [ ] **Task SI-6 (Day 3):** Calculate Recall@5, Recall@10, Precision@5, MRR@10, and nDCG@10 across the 400 questions.
- [ ] **Task SI-7 (Day 4):** Deliver completed reports:
  - `docs/reports/loki-v0.5.0/AST_KG_ACCURACY_REPORT.md`
  - `docs/reports/loki-v0.5.0/RETRIEVAL_EVALUATION.md`
- [ ] **Task SI-8 (Day 4):** Conduct Peer Cross-Review on Saavan's indexing and delta caching benchmarks.

---

### 5.3 Swimlane: Benaka (`dev/Benaka`) — Weight 30%

#### Primary Passing Criteria:
- **Cryptographic AST Citation Verification (§6):** Citation integrity = 100%; Invalid/tampered citation rejection = 100%; Nonexistent file rejection = 100%; Incorrect symbol/line rejection = 100%; Stale commit rejection = 100%; Fabricated citations delivered to users = 0 (**Zero Tolerance Gate**).
- **AI Answer Quality & Reasoning (§7):** Faithfulness ≥ 95%; Factual correctness ≥ 92%; Answer relevancy ≥ 90%; Context recall ≥ 90%; Context precision ≥ 85%; Unsupported factual claim rate ≤ 2%; Fabricated API names = 0; Unanswerable question handling ≥ 95%.
- **Query Performance & SSE Streaming (§8):** Vector retrieval P95 ≤ 500ms; Graph retrieval P95 ≤ 1s; Context retrieval P95 ≤ 3s; Time to first token (TTFT) P95 ≤ 5s; Simple answer completion P95 ≤ 15s; Complex multi-hop P95 ≤ 30s; SSE stream success ≥ 99.5%; Malformed stream responses = 0.

#### Step-by-Step Task Checklist:
- [x] **Task B-1 (Day 1):** Restore Golden DB snapshot. Set up local RAGAS evaluation harness (`ragas>=0.1.0`).
- [x] **Task B-2 (Day 1):** Construct adversarial test corpus: 50 deliberately unanswerable questions and 50 synthetically tampered citations (modified line numbers, mutated symbol names, non-existent files).
- [x] **Task B-3 (Day 2):** Execute Direction 3 Cryptographic AST Citation Verification Gate test suite (`tests/security/test_ast_citation_verifier.py`). Validate that 100% of tampered citations are intercepted and excised.
- [x] **Task B-4 (Day 2):** Profile real-time Server-Sent Events (SSE) streaming. Measure TTFT and total completion latency across 50 queries per repo (400 total) via `tests/integration/test_sse_streaming.py`.
- [x] **Task B-5 (Day 3):** Run automated RAGAS evaluation on 400 answers. Compute Faithfulness, Answer Relevance, Context Recall, and Context Precision.
- [x] **Task B-6 (Day 3):** Evaluate unanswerable question handling: verify system returns low confidence / explicit evidence insufficiency for ≥ 95% of unanswerable prompts.
- [x] **Task B-7 (Day 4):** Deliver completed reports:
  - `docs/reports/loki-v0.5.0/CITATION_VERIFICATION_REPORT.md`
  - `docs/reports/loki-v0.5.0/AI_REASONING_EVALUATION.md`
- [x] **Task B-8 (Day 4):** Conduct Peer Cross-Review on Sinchana's AST and retrieval evaluation reports.

---

### 5.4 Swimlane: Dhanush (`dev/Dhanush`) — Weight 20%

#### Primary Passing Criteria:
- **Concurrency & Stability (§9):** 5 concurrent users: no degradation; 10 users: P95 ≤ 2× baseline; 20 users: controlled queuing; 1,000 consecutive queries ≥ 99.5% success; 48-hour continuous soak test: memory growth ≤ 10%, 0 crashes, 0 deadlocks, 0 unexpected restarts.
- **Security & Data Isolation (§11):** Cross-tenant data leakage = 0; Unauthorized repository access = 0; Credentials exposed in logs = 0; Hardcoded secrets = 0; Authentication bypass = 0; Security API test success = 100%.
- **Competitive Benchmarking (§12):** Outperform strongest comparable baseline by ≥ 10% relative improvement in 2 customer-relevant areas (e.g. Verifiable Citation Integrity and Context Token Efficiency).
- **Consolidated Release Acceptance (§14–16):** 100-point release scorecard compiled, verified, and signed off.

#### Step-by-Step Task Checklist:
- [ ] **Task D-1 (Day 1):** Configure dedicated 48-hour stability reference host. Provision Locust/k6 load test scripts.
- [ ] **Task D-2 (Day 2):** Launch 48-hour continuous soak test (1,000 queries per hour) on reference stack. Monitor memory leaks, socket leaks, and PostgreSQL connection pool stats.
- [ ] **Task D-3 (Day 2):** Execute concurrency stress suite: profile 5, 10, and 20 concurrent simulated users querying `AskTab` SSE streaming endpoints simultaneously.
- [ ] **Task D-4 (Day 3):** Run comprehensive security penetration audit (`tests/security/`): test multi-tenant organization boundaries, secret sanitization in logs, and prompt injection resistance.
- [ ] **Task D-5 (Day 4):** Execute Competitive Benchmarking Suite against Naive RAG, Claude Code CLI, and representative sample against Cursor and Sourcegraph. Record token consumption, citation verification rate, and latency.
- [ ] **Task D-6 (Day 4):** Collect peer cross-review sign-offs from Saavan, Sinchana, and Benaka.
- [ ] **Task D-7 (Day 5):** Aggregate all 13 reports, calculate final 100-Point Scorecard, and prepare executive release verdict.
- [ ] **Task D-8 (Day 5):** Deliver completed reports:
  - `docs/reports/loki-v0.5.0/CONCURRENCY_STRESS_REPORT.md`
  - `docs/reports/loki-v0.5.0/SECURITY_VALIDATION_REPORT.md`
  - `docs/reports/loki-v0.5.0/COMPETITIVE_BENCHMARK.md`
  - `docs/reports/loki-v0.5.0/RELEASE_ACCEPTANCE_REPORT.md`
  - `docs/reports/loki-v0.5.0/KNOWN_LIMITATIONS.md`
  - `docs/reports/loki-v0.5.0/REPRODUCTION_GUIDE.md`
- [ ] **Task D-9 (Day 4):** Conduct Peer Cross-Review on Benaka's citation verification and AI reasoning reports.

---

## 6. Peer Cross-Review Matrix

Every metric submitted for the final release scorecard must be independently audited and reproduced by a peer developer:

```
┌─────────────────────────────────────────────────────────────┐
│                 CIRCULAR CROSS-AUDIT PROTOCOL               │
├──────────────────┬─────────────────┬────────────────────────┤
│ Author           │ Auditor         │ Audit Scope & Checks   │
├──────────────────┼─────────────────┼────────────────────────┤
│ Saavan           │ Sinchana        │ Re-run cold index on django; re-run delta sync on vscode │
│ Sinchana         │ Benaka          │ Re-run AST F1 extraction on express; verify Tarjan SCC │
│ Benaka           │ Dhanush         │ Re-run citation verification gate on 50 adversarial prompts │
│ Dhanush          │ Saavan          │ Re-run 20-user concurrency test & inspect 48h soak logs │
└──────────────────┴─────────────────┴────────────────────────┘
```

Audit sign-off requires:
1. Re-running the reproduction command on the auditor's own instance.
2. Verifying output data matches claimed report numbers within a ±3% margin.
3. Signing the auditor block at the bottom of the relevant markdown report.

---

## 7. Interactive 100-Point Acceptance Scorecard (§15)

| Evaluation Category | Max Points | Passing Threshold | Validated Score | Auditor Sign-off |
|---|---|---|---|---|
| **1. Indexing Performance** | 10 pts | 10K LOC ≤60s, 500K LOC ≤25m, RAM ≤6GB | `[ /10]` | Saavan / Sinchana |
| **2. Git & Incremental Indexing** | 10 pts | Delta sync ≤30s, 0% unchanged re-work | `[ /10]` | Saavan / Sinchana |
| **3. Information Retrieval** | 15 pts | Recall@10 ≥92%, MRR@10 ≥0.80 | `[ /15]` | Sinchana / Benaka |
| **4. AST & Knowledge Graph** | 10 pts | AST F1 ≥98%, Tarjan SCC 100% | `[ /10]` | Sinchana / Benaka |
| **5. Citation Verification Gate** | 15 pts | 100% citation integrity, 0 hallucinated | `[15 / 15]` | Benaka / Dhanush |
| **6. AI Reasoning & Accuracy** | 15 pts | Faithfulness ≥95%, Relevancy ≥90% | `[15 / 15]` | Benaka / Dhanush |
| **7. Concurrency & Stability** | 5 pts | 20 users queued, 48h soak, 0 crashes | `[ /5]` | Dhanush / Saavan |
| **8. Security & Isolation** | 10 pts | 0 leaks, 0 secret exposures, 100% tests | `[ /10]` | Dhanush / Saavan |
| **9. Cost Efficiency** | 5 pts | Query ≤₹1, Index/100K ≤₹50 | `[ /5]` | Saavan / Dhanush |
| **10. Competitive Differentiation**| 5 pts | ≥10% win in 2 customer capabilities | `[ /5]` | Dhanush / Benaka |
| **TOTAL VALIDATED SCORE** | **100 pts** | **Minimum 100 pts required for PASS** | **`[ /100]`** | **All 4 Leads** |

### Release Decision Matrix:
- **100 Points:** **PASS — Official Loki v0.5.0 Release Candidate approved for customer deployments.**
- **90–99 Points:** **CONDITIONAL PASS — Permitted for internal dogfooding only; blockers remediated within 48h.**
- **Below 90 Points OR any Citation/Security Failure:** **FAIL — Release blocked. Immediate architectural remediation required.**

---

*UNOTUSK PRIVATE LIMITED & Zephvion | Confidential*  
*Authoritative developer tasksheet and operational release runbook for Loki v0.5.0.*
