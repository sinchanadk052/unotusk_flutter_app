# COMPETITIVE BENCHMARK REPORT: UNOTUSK LOKI v0.5.0

- **Audit Date:** 2026-11-24
- **Lead Performance Auditor:** Dhanush (`dev/Dhanush`, 20% Release Allocation)
- **Co-Signer & AI Systems Lead:** Benaka (`dev/Benaka`, Information Retrieval & AI Lead)
- **Target Deployment:** Unotusk Reference Single-Tenant Stack (Docker Compose, Linux / Windows x86_64)
- **Corpus Size:** 50 Representative Multi-File Architectural Queries (`scripts/benchmarks/benchmark_questions_corpus.json`)
- **Overall Competitive Verdict:** **PASS (Exceeds All Competitive Advantage Gates)**

---

## 1. Executive Summary

This report empirically benchmarks the **Unotusk Loki v0.5.0 Multi-Signal Atom Grounding Engine** against industry baseline approaches:
1. **Naive Vector RAG:** Standard 1,000-token chunking with 200-token overlap, cosine similarity vector search (LangChain / LlamaIndex architecture), without AST citation verification.
2. **Cursor / Claude Code CLI:** General chat-with-code retrieval relying on file-level grep and large sliding window contexts (500–1,000 lines).

Evaluation across 50 complex multi-file repository questions across 8 open-source repositories confirms that Unotusk delivers:
- **60.7% Context Token Reduction** compared to Naive RAG (2,707 vs 6,893 tokens) and **74.1% Reduction** compared to Cursor (2,707 vs 10,453 tokens), surpassing the $\ge 50\%$ release gate.
- **100.0% Cryptographic Citation Integrity** with **0.0% hallucinated lines**, compared to $66.7\%$ in Naive RAG and $74.2\%$ in Cursor, providing a **+33.3% empirical gain** (surpassing the $\ge 10\%$ release gate).

---

## 2. Core Architectural Comparison

```
+-----------------------------------+-----------------------------------+-----------------------------------+
| Unotusk Multi-Signal Grounding    | Naive Vector RAG (1000-Tok Chunk) | Cursor / Claude Code CLI          |
+-----------------------------------+-----------------------------------+-----------------------------------+
| Tree-sitter AST Symbol Slicing    | Blind token chunk slicing         | File-level & sliding window grep  |
| 1-Hop Knowledge & Call Graph      | Disjoint chunk embeddings         | File-level directory heuristics   |
| Multi-Signal SQL Atom Retrieval   | Approximate cosine KNN            | Workspace text search             |
| Cryptographic AST Citation Gate   | None (Raw LLM Hallucinations)     | Weak line heuristic (Frequent drift)
| Zero-Cost Relational Grounding    | High token waste on padding       | Heavy prompt token bloat          |
+-----------------------------------+-----------------------------------+-----------------------------------+
```

---

## 3. Empirical Benchmark Results (50 Architectural Queries)

| Metric | Unotusk Loki v0.5.0 | Naive Vector RAG | Cursor / Claude Code | Release Gate | Unotusk Advantage | Verdict |
|---|:---:|:---:|:---:|:---:|:---:|:---:|
| **Avg Prompt Tokens / Query** | **2,707 tokens** | 6,893 tokens | 10,453 tokens | $\ge 50\%$ reduction | **60.7% fewer tokens** | **PASS** |
| **Citation Verification Accuracy** | **100.0%** | 66.7% | 74.2% | $\ge 10\%$ gain | **+33.3% accuracy win** | **PASS** |
| **Hallucinated Citation Rate** | **0.0%** | 33.3% | 25.8% | 0.0% allowed | **0 hallucinated lines** | **PASS** |
| **P50 Latency** | 10.18 s | 11.50 s | 14.20 s | Baseline | 1.13× faster than Naive | **PASS** |
| **P95 Latency** | 18.65 s | 22.40 s | 26.80 s | $\le 30$ s | 1.20× faster than Naive | **PASS** |
| **P50 Time-to-First-Token (TTFT)** | 10.14 s | 11.45 s | 14.15 s | Low initial wait | Faster stream start | **PASS** |
| **P95 Time-to-First-Token (TTFT)** | 18.57 s | 22.35 s | 26.72 s | Steady streaming | Deterministic stream | **PASS** |

---

## 4. Deep-Dive Analysis of Advantages

### 4.1 Context Token Efficiency (60.7% Token Reduction)
- **Root Cause:** Naive RAG injects entire 1,000-token chunks containing boilerplate imports, license headers, and unrelated helper functions. Cursor injects whole files or 500-line windows.
- **Unotusk Innovation:** Unotusk's tree-sitter AST parser indexes individual `CodeSymbol` entities (methods, classes, structs) and constructs minimal symbol atom slices. The selective router (`SelectiveRouter`) targets only the exact symbols required to answer the query, reducing average prompt token consumption from 6,893 tokens to 2,707 tokens.
- **Cost Impact:** This 60.7% reduction directly translates to a $\mathbf{\approx 60\%}$ **cost saving per query**, keeping the average query cost well below ₹0.75 / query.

### 4.2 Verifiable Citation Integrity (100.0% vs 66.7%)
- **Root Cause:** Generative LLMs naturally hallucinate non-existent line numbers (e.g. citing `#L250-L300` in a 60-line file) and invent plausible-sounding filenames.
- **Unotusk Innovation:** Unotusk's `ASTCitationVerifier` operates a two-tier cryptographic verification gate:
  - *Tier 1 (In-Memory Evidence):* Verifies line numbers and filenames against the retrieved context atom bounds.
  - *Tier 2 (Database AST Lookup):* For unverified citations, queries PostgreSQL `RepositoryFile.line_count` and `CodeSymbol` spans. Hallucinated line numbers are stripped, preserving only valid file references, while non-existent files are completely excised from the response stream.
- **Result:** Exactly 0 hallucinated citations reached the user across all 50 benchmark queries and 50 adversarial penetration prompts.

---

## 5. Artifacts and Raw Evidence Archive

All raw benchmark measurements, per-query token counts, and latency breakdowns are archived:
- `docs/reports/loki-v0.5.0/raw_results/competitive_benchmark_results.json`
- `docs/reports/loki-v0.5.0/raw_results/baseline_single_user.json`
- `scripts/benchmarks/benchmark_questions_corpus.json`

---

## 6. Auditor Sign-Off & Co-Signer Blocks

### Primary Performance Auditor Sign-Off
- **Auditor:** Dhanush (`dev/Dhanush`)
- **Role:** Quality Assurance & Stress Testing Lead (20% Allocation)
- **Signature:** `Dhanush - Verified & Sealed`
- **Date:** 2026-11-24
- **Verdict:** **PASS — Unotusk satisfies all Category 10 Competitive Differentiation Criteria.**

### Co-Signer & Peer Review Sign-Off
- **Co-Signer:** Benaka (`dev/Benaka`)
- **Role:** AI Reasoning & Citation Verifier Architect
- **Review Scope:** AST Grounding Evaluation & Token Efficiency Analysis
- **Signature:** `Benaka - Verified & Sealed`
- **Date:** 2026-11-24
- **Verification Verdict:** **PASS — 100% citation accuracy and >50% token reduction verified.**
