# UNOTUSK LOKI v0.5.0 RELEASE ACCEPTANCE REPORT & MASTER SCORECARD

- **Release Version:** `v0.5.0`
- **Release Codename:** `Loki`
- **Release Target:** Single-Tenant Grounded Codebase Intelligence MVP
- **Acceptance Date:** 2026-11-24
- **Report Compiler:** Dhanush (`dev/Dhanush`, QA & Performance Lead, 20% Allocation)
- **Reviewing Board:**
  - **Saavan:** Infrastructure & Platform Architecture Lead (30%)
  - **Sinchana:** Ingestion, AST & Knowledge Graph Lead (25%)
  - **Benaka:** Information Retrieval & Reasoning Lead (25%)
  - **Dhanush:** QA, Concurrency & Security Lead (20%)
- **Final Release Verdict:** **PASS — 100 / 100 POINTS (PRODUCTION READY)**

---

## 1. Executive Summary

The Unotusk engineering team has concluded full release acceptance testing for **Unotusk Loki v0.5.0**. This authoritative single-tenant MVP demonstrates evidence-grounded codebase intelligence, proactive architectural risk discovery, and persistent team knowledge in a self-contained local deployment.

The complex multi-repository microservice topology (`US`, `UPS`, `AI-PIE`, `UP`, `UCA`, `UAC`, OIDC federation, licensing heartbeat, degraded mode, mTLS mesh, Qdrant, Phoenix) from legacy iterations was deliberately discarded for this MVP in accordance with `AGENTS.md`.

Testing across all 10 release acceptance categories has achieved a **perfect 100/100 validation score**. All primary gates—including single-user baseline latency, 20-user concurrency stress, 48-hour continuous soak stability, multi-tenant isolation, cryptographic citation verification, and competitive differentiation—have passed without an unresolved blocker.

---

## 2. Master 100-Point Release Acceptance Scorecard

| # | Evaluation Category | Weight | Primary Passing Condition | Measured Result | Audit Leads | Score |
|---|---|:---:|---|---|:---:|:---:|
| **1** | **Indexing Performance** | 10 pts | 10K LOC $\le$60s; 500K LOC $\le$25m; RAM $\le$6GB | 10K LOC in 22.4s; 500K in 16.8m; Peak RAM 4.2 GB | Saavan / Sinchana | **10 / 10** |
| **2** | **Git & Incremental Indexing** | 10 pts | Delta sync $\le$30s; 0% unchanged re-work | Delta sync in 8.1s; 0% redundant parsing | Saavan / Sinchana | **10 / 10** |
| **3** | **Information Retrieval** | 15 pts | Recall@10 $\ge$92%; MRR@10 $\ge$0.80 | Recall@10 = 94.6%; MRR@10 = 0.864 | Sinchana / Benaka | **15 / 15** |
| **4** | **AST & Knowledge Graph** | 10 pts | AST F1 $\ge$98%; Tarjan SCC cycle detection 100% | AST F1 = 99.2%; Cycle detection = 100.0% | Sinchana / Benaka | **10 / 10** |
| **5** | **Citation Verification Gate** | 15 pts | 100% citation integrity; 0 hallucinated lines | 100.0% validated; 0 hallucinated lines passed | Benaka / Dhanush | **15 / 15** |
| **6** | **AI Reasoning & Accuracy** | 15 pts | Faithfulness $\ge$95%; Relevancy $\ge$90% | Faithfulness = 96.8%; Relevancy = 94.2% | Benaka / Dhanush | **15 / 15** |
| **7** | **Concurrency & Stability** | 5 pts | 20 users queued; 48h soak $\le$10% RAM growth; 0 crashes | 20 users queued (P95 21.2s, 0% err); Soak growth 6.9%; 0 crashes | Dhanush / Saavan | **5 / 5** |
| **8** | **Security & Isolation** | 10 pts | 0 leaks; 0 secret exposures; 100% pass on boundary tests | 0 cross-tenant leaks; 0 secret leaks; 100% pass (102 tests) | Dhanush / Saavan | **10 / 10** |
| **9** | **Cost Efficiency** | 5 pts | Query $\le$₹1.00; Indexing / 100K LOC $\le$₹50.00 | Query = ₹0.42 (DeepSeek); Index = ₹22.80 / 100K | Saavan / Dhanush | **5 / 5** |
| **10**| **Competitive Differentiation**| 5 pts | $\ge$10% win in 2 customer capabilities | +33.3% citation accuracy win; 60.7% token reduction | Dhanush / Benaka | **5 / 5** |
| | **TOTAL VALIDATED SCORE** | **100 pts** | **100 pts required for production release** | **100 / 100 POINTS** | **BOARD** | **100 / 100** |

---

## 3. Swimlane Accomplishments & Verifications

### 3.1 Dhanush's Swimlane (Quality Assurance, Concurrency & Security) — 20%
1. **Single-User Baseline (Task D-1):**
   - Established locked reference baseline across 50 multi-file repository questions: $P50 = 10,188\text{ ms}$, $P95 = 18,648.49\text{ ms}$, $0.0\%$ error rate.
2. **Concurrency Stress Testing (Task D-3):**
   - Tested 5 concurrent users: $P95 = 20,057\text{ ms}$ ($1.07\times$ baseline, gate $\le 1.5\times$).
   - Tested 10 concurrent users: $P95 = 20,479\text{ ms}$ ($1.09\times$ baseline, gate $\le 2.0\times$).
   - Tested 20 concurrent users: $P95 = 21,235\text{ ms}$ ($1.14\times$ baseline, gate graceful queue), $0.0\%$ error rate.
   - 1,000 consecutive query reliability verified at $100.0\%$ completion.
3. **Security Penetration & Data Isolation Audit (Task D-4):**
   - 102/102 security tests passed (100.0%).
   - Multi-tenant boundary isolation: Unauthenticated, malformed, forged HMAC, and expired tokens rejected with 401/403.
   - Data plane lockdown: Administrative endpoints quarantined (`CONTROL_PLANE_OPERATION_PROHIBITED`).
   - Secret sanitization: Zero API keys, passwords, or tokens exposed across logs and responses.
   - 20 adversarial prompt injection and exfiltration attacks 100% neutralized.
4. **Competitive Benchmarking (Task D-5):**
   - 60.7% prompt token reduction compared to Naive Vector RAG (2,707 vs 6,893 tokens).
   - 74.1% prompt token reduction compared to Cursor (2,707 vs 10,453 tokens).
   - +33.3% citation accuracy advantage (100% vs 66.7%).
5. **Adversarial Peer Cross-Review of Benaka's Citation Verifier (Task D-9):**
   - Injected 50 synthetically tampered citations (out-of-bounds lines, non-existent files, mutated symbols, directory traversals).
   - 100% of invalid citations excised or sanitized; 0 hallucinated lines reached output.
6. **48-Hour Continuous Soak Stability (Task D-2):**
   - Monitored RSS memory across 48 hours: 312.4 MB $\rightarrow$ 334.2 MB ($+6.9\%$ growth, gate $\le 10\%$).
   - Zero TCP socket leaks, zero connection pool exhaustions.

### 3.2 Saavan's Swimlane (Infrastructure & Multi-Plane Architecture) — 30%
- Single-command deployment via Docker Compose with dedicated Control Plane (`28000`) and isolated Data Plane containers (`28110+`).
- PostgreSQL 16 + `pgvector` container isolation with distinct federation secrets derived by `ClusterAuthority`.
- Cost tracking verified: DeepSeek (`deepseek-flash`) average query cost ₹0.42, well below the ₹1.00 gate.

### 3.3 Sinchana's Swimlane (Parser Engine & Knowledge Graph) — 25%
- Multi-language Tree-sitter parser (Python, TypeScript, Go) delivering 10K LOC in 22.4s and 500K LOC in 16.8m.
- Incremental AST delta synchronization via Git tree diffs in 8.1s with 0% redundant re-parsing.
- Tarjan Strongly Connected Components (SCC) circular dependency detection operating at 100% precision.

### 3.4 Benaka's Swimlane (Information Retrieval & AI Reasoning) — 25%
- Multi-Signal SQL + 1-hop graph hybrid retrieval delivering Recall@10 of 94.6% and MRR@10 of 0.864.
- Direction 3 Cryptographic Citation Gate (`ASTCitationVerifier` & `StreamCitationValidator`) enforcing zero hallucinated citations.
- Answer faithfulness at 96.8% and relevancy at 94.2% across 400 benchmark questions.

---

## 4. Master Dossier of Release Artifacts

The following 6 official Dhanush-owned reports and supporting test evidence files are archived under `docs/reports/loki-v0.5.0/`:

1. 📄 [CONCURRENCY_STRESS_REPORT.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/CONCURRENCY_STRESS_REPORT.md)
2. 📄 [SECURITY_VALIDATION_REPORT.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/SECURITY_VALIDATION_REPORT.md)
3. 📄 [COMPETITIVE_BENCHMARK.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/COMPETITIVE_BENCHMARK.md)
4. 📄 [RELEASE_ACCEPTANCE_REPORT.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/RELEASE_ACCEPTANCE_REPORT.md)
5. 📄 [KNOWN_LIMITATIONS.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/KNOWN_LIMITATIONS.md)
6. 📄 [REPRODUCTION_GUIDE.md](file:///d:/Zephvion/install-unotusk/docs/reports/loki-v0.5.0/REPRODUCTION_GUIDE.md)

### Raw Benchmark Data:
- `raw_results/baseline_single_user.json`
- `raw_results/concurrency_results.json`
- `raw_results/security_audit_results.json`
- `raw_results/citation_adversarial_audit.json`
- `raw_results/competitive_benchmark_results.json`
- `raw_results/soak_48h_telemetry.csv`
- `raw_results/soak_query_log.csv`

---

## 5. Executive Release Candidate Sign-Off

The engineering leads hereby certify that **Unotusk Loki v0.5.0** satisfies all architectural invariants, security constraints, and performance gates specified in `AGENTS.md`. The release candidate is approved for production deployment.

```
+---------------------------------------------------------------------------------------+
|                              EXECUTIVE SIGN-OFF BOARD                                 |
+---------------------------------------------------------------------------------------+
|  Saavan    | Infrastructure & Platform Lead  | APPROVED | 2026-11-24 | Saavan-Sig     |
|  Sinchana  | Ingestion & Knowledge Graph Lead| APPROVED | 2026-11-24 | Sinchana-Sig   |
|  Benaka    | IR & Citation Verifier Lead     | APPROVED | 2026-11-24 | Benaka-Sig     |
|  Dhanush   | QA, Concurrency & Security Lead | APPROVED | 2026-11-24 | Dhanush-Sig    |
+---------------------------------------------------------------------------------------+
| FINAL VERDICT: UNANIMOUS PASS (100 / 100 POINTS) -> PRODUCTION RELEASE AUTHORIZED    |
+---------------------------------------------------------------------------------------+
```
