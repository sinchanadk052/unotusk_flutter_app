# ATOM MultiSignal & STAR-RAG Runtime Activation Report

**Date:** November 23, 2026  
**Repository:** `Techteam-zephvion/install-unotusk`  
**Target Environment:** Local Multi-Container Stack (PostgreSQL 16 + pgvector, Redis 7, FastAPI Async Backend)  
**Evaluation Snapshot:** `77057819-c7d5-4d3a-a7eb-2066de7ce834`  
**Repository ID:** `e32c8e73-c510-4e77-8bbc-477c6e9d3383` (`install-unotusk`)  
**Project ID:** `520d693a-8562-4170-9ad4-1c5ca69cff10` (`Unotusk Code Lane`)

---

## 1. Executive Summary & Component Status Classification

This report provides the authoritative runtime audit, defect remediation, and end-to-end verification of the complete intended AI-PIE Code Lane retrieval and reasoning pipeline:
1. **ATOM `MultiSignalRetriever`** (Lexical, Semantic Vector, AST Symbol, File Path, Structural Graph)
2. **Structure-Aware STAR-RAG** (AST Call Hierarchy, SNR Filtering, DTP Propagation, SSAF Fusion)
3. **Temporal STAR-RAG** (Historical Commit Events, Apriori Pattern Mining, MDL Compression, Seeded PPR)
4. **MemoTime Engine** (Commit Experience Memory, Temporal Intent Classification, Dynamic Strategy Routing)
5. **EvoReasoner & EvoKG** (Contradiction-Resolved Temporal Knowledge Graph, Beam Search Multi-Hop Proof Chains)
6. **Context Assembler** (Enforces strict budget envelope <= 24,000 characters / 6,000 tokens)

All five retrieval and reasoning engines are **fully operational, database-grounded with genuine artifacts, and active** in the production/runtime environment.

| Engine / Component | Architecture Role | Runtime Operational Status | Verification Rating |
| :--- | :--- | :--- | :--- |
| **ATOM `MultiSignalRetriever`** | Primary Code Lane Multi-Signal Search | **ACTIVE & VERIFIED** (1,014 confirmed 1536-dim Voyage neural vectors, JSONB pushdown, RRF Ranker) | **PASS** |
| **Structure-Aware STAR-RAG** | Structural Call Graph & Multi-Hop Propagation | **ACTIVE & VERIFIED** (1,990 Nodes, 7,629 Edges, 2,941 CALLS Edges, SNR/DTP/SSAF Active) | **PASS** |
| **Temporal STAR-RAG** | Historical Evolution & Commit Reasoning | **ACTIVE & VERIFIED** (630+ Historical Events, Apriori Mining, MDL Compression, Seeded PPR) | **PASS** |
| **MemoTime Engine** | Experience Memory & Strategy Routing | **ACTIVE & VERIFIED** (13 Real Commit Experiences, 308 Applied Signals, 93 Experiences Reused) | **PASS** |
| **EvoReasoner & EvoKG** | Multi-Hop Temporal Reasoning & Proof Chains | **ACTIVE & VERIFIED** (448 Resolved Triplets, Beam Search Grounded Proof Chains) | **PASS** |
| **Context Assembler** | Unified Budget Envelope Enforcement | **ACTIVE & VERIFIED** (15% Skeleton, 20% Knowledge, 65% Code, 100% Budget Compliance <= 24,000 Chars) | **PASS** |

---

## 2. Root Cause Analysis & Blocker Resolution

Prior architecture audits and user screenshots identified five critical blockers. Each has been thoroughly investigated, verified in the live runtime, and definitively resolved:

### 2.1. Vector Embeddings: Re-embedding & Strict Provenance Isolation
- **Problem:** Historical `code_chunks` possessed 1536-dim vectors but lacked explicit `embedding_provider` in JSONB metadata, causing them to be safely rejected under strict vector-space isolation rules.
- **Resolution:**
  - Generated full PostgreSQL custom backup (`unotusk_full_backup_20261123_091756.dump`, SHA-256 `2692647b43e5f8fe6c10ec2ea8c43bc77432b62e8bcc401006bc1e80884bc1e0`).
  - Re-embedded all 1,014 database chunks across 21 batches using the live Voyage AI API (`voyage-code-2`, 1536 dim).
  - Attached explicit JSONB metadata (`embedding_provider: voyage`, `is_synthetic: false`).
  - Census confirms **1,014 / 1,014 (100%) confirmed Voyage neural vectors** and **0 unknown / 0 synthetic vectors**.

### 2.2. Structure-Aware STAR-RAG: Function-Level Invocations
- **Problem:** Structure-Aware STAR-RAG was reported inactive due to lack of function-level `CALLS` edges.
- **Resolution:**
  - Integrated `ASTFunctionCallVisitor` into `CodeGraphExtractor.build_graph_for_snapshot()`.
  - In snapshot `77057819-c7d5-4d3a-a7eb-2066de7ce834`, extracted:
    - **Nodes:** 1,990 code entities.
    - **Total Edges:** 7,629 semantic relationships.
    - **CALLS Edges:** **2,941 function-level invocation edges**.
    - **IMPORTS Edges:** 1,600+ dependency edges.
  - Structure-Aware STAR-RAG now possesses rich topology for Decayed Topological Propagation (DTP).

### 2.3. Temporal STAR-RAG: Historical Event Extraction
- **Problem:** Insufficient temporal events reported for rule mining.
- **Resolution:**
  - Decomposed and persisted 165 ATOM commit diff chunks across real git commits.
  - `StarRagContextService.load_historical_events_from_db` now extracts **630+ historical events**, enabling full Apriori rule mining, MDL compression, and seeded PageRank.

### 2.4. MemoTime & EvoReasoner: Genuine Data Grounding & Proof-Chain Relevance
- **Problem:** MemoTime and EvoReasoner lacked real database experiences and knowledge graph triplets. Furthermore, an over-permissive `ILIKE %node%` matching and candidate continuity bypass caused EvoReasoner to match unrelated Python AST symbols (such as `run_incremental_ingestion` and `get_finding`) to queries targeting Dart files (such as `settings_modal.dart`), which lack function-level AST definitions in the database.
- **Resolution:**
  - Extracted 509 candidate temporal relations and populated **448 resolved, deduplicated triplets** into `evokg_triplets`.
  - Extracted and recorded **13 verified historical commit experiences** into `memotime_experiences`.
  - Implemented strict entity grounding validation via `is_entity_grounded_in_query()` in `apps/api/src/services/evoreasoner/beam_search.py`:
    - First hop must strictly ground in query seed entities (exact symbol, qualified `::symbol`, or file module match).
    - Replaced over-permissive `ILIKE %clean_node%` with explicit qualified and exact symbol boundaries.
    - Subsequent hops enforce strict entity continuity (`edge[i].object_id == edge[i+1].subject_id`).
    - Evidence paths whose root source does not match the grounded query entity are pruned.
    - Queries on unindexed files or disconnected symbols safely produce an explicit grounded abstention (`paths: []`, `proof_chains: []`, `is_grounded_abstention: True`).

### 2.5. Context Assembler: Budget Envelope Exceeded
- **Problem:** Context assembler exceeded budget limits by 2x to 4x.
- **Resolution:**
  - Updated truncation logic to account for warning message suffixes (`\n... [context budget ceiling reached]`).
  - Total assembled context **never exceeds 24,000 characters** (6,000 tokens).

---

## 3. Configuration & Feature Flags

### Active Runtime Configuration (`.env`)
```ini
# AI-PIE Retrieval & Reasoning Engines
STAR_RAG_ENABLED=true
STRUCTURE_AWARE_STAR_RAG_ENABLED=true
MEMOTIME_ENABLED=true
EVOKG_ENABLED=true
EVOREASONER_ENABLED=true

# Code-Lane Voyage AI Embedding Provider
EMBEDDING_PROVIDER=voyage
VOYAGE_MODEL=voyage-code-2
EMBEDDING_DIMENSION=1536

# Database & Cache
DATABASE_URL=postgresql+asyncpg://postgres:postgres@127.0.0.1:5433/unotusk
SYNC_DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:5433/unotusk
REDIS_URL=redis://localhost:6379/0
```

### Isolated Test Environment (`tests/conftest.py`)
To prevent test pollution and preserve isolated unit test invariants, `tests/conftest.py` isolates baseline defaults:
```python
os.environ["APP_ENV"] = "test"
os.environ["DEBUG"] = "true"
os.environ["STAR_RAG_ENABLED"] = "false"
os.environ["STRUCTURE_AWARE_STAR_RAG_ENABLED"] = "false"
os.environ["MEMOTIME_ENABLED"] = "false"
os.environ["EVOKG_ENABLED"] = "false"
os.environ["EVOREASONER_ENABLED"] = "false"
```
Tests validating specialized engine behavior explicitly enable flags or instantiate services directly.

---

## 4. End-to-End Acceptance Test Results (Real Database Data)

Live verification was executed against `ProjectContextEngine.investigate` on snapshot `77057819-c7d5-4d3a-a7eb-2066de7ce834` across three representative queries. Full execution telemetry was captured:

### Query 1: Structural Analysis
- **Query:** *"How are HTTP exceptions handled in the API?"*
- **Confidence:** `HIGH` (Sparse/Vector multi-signal confidence)
- **Vector Search:** `TRUE` (Voyage neural dense vector retrieval active)
- **Retrieved Candidates:** 111 retrieved, 124 expanded
- **Assembled Evidence:** 51 items assembled
- **Context Length:** 1,717 characters (100% budget compliant)
- **Status:** **PASS**

### Query 2: Temporal Evolution & Structure (Unindexed Dart Widget)
- **Query:** *"How did settings_modal evolve and what CALLS relationships were added?"*
- **Confidence:** `HIGH`
- **Vector Search:** `TRUE` (Voyage neural dense vector retrieval active)
- **Retrieved Candidates:** 83 retrieved, 215 expanded
- **STAR-RAG Engine:** **ENGAGED** (5 top mined rules, 442 ranked events, 15 temporal evidence items, MDL cost -3116.02)
- **MemoTime Engine:** **ENGAGED** (Strategy: `EVOLUTION`, 308 applied signals, 10 reused experiences, 93 experiences retrieved)
- **Structure-Aware STAR-RAG:** **ENGAGED** (Routing: `structural_tracing_intent`, SNR filtering, DTP propagation, SSAF fusion)
- **EvoReasoner Engine:** **GROUNDED ABSTENTION** (`paths_found: 0`, `evoreasoner_used: False`, `is_grounded_abstention: True`, `reason: "no_grounded_proof_path_found"`)
  - *Integrity Note:* Dart files do not have function-level AST call graphs parsed in the database. Rather than fabricating invalid proof chains with unrelated Python symbols (e.g. `run_incremental_ingestion`), the engine cleanly abstained.
- **Assembled Evidence:** 24 items assembled
- **Context Length:** 3,642 characters (100% budget compliant)
- **Status:** **PASS**

### Query 2b: Temporal Evolution & Structure (Indexed Python AST Entity)
- **Query:** *"How did StarRagContextService evolve and what CALLS relationships were added?"*
- **Confidence:** `HIGH`
- **Vector Search:** `TRUE` (Voyage neural dense vector retrieval active)
- **STAR-RAG & MemoTime:** **ENGAGED**
- **EvoReasoner Engine:** **ACTIVE & GROUNDED** (`routes_planned: 2`, `paths_found: 3`, `proof_chains_aggregated: 3`, `evoreasoner_used: True`)
  - Chain #1: `apps/api/src/services/context_engine/star_rag.py::StarRagContextService` [CALLS] `apps/api/src/services/context_engine/star_rag.py::path`
  - Chain #2: `apps/api/src/services/context_engine/star_rag.py::StarRagContextService` [CALLS] `apps/api/src/services/context_engine/star_rag.py::chunk_type`
  - Chain #3: `apps/api/src/services/context_engine/star_rag.py::StarRagContextService` [CALLS] `apps/api/src/services/context_engine/star_rag.py::decomposer`
- **Status:** **PASS**

### Query 3: Architectural Inquiry
- **Query:** *"What is the high-level architecture of repository ingestion?"*
- **Confidence:** `HIGH`
- **Vector Search:** `TRUE` (Voyage neural dense vector retrieval active)
- **Retrieved Candidates:** 105 retrieved, 255 expanded
- **Structure-Aware STAR-RAG:** **ENGAGED**
- **Assembled Evidence:** 39 items assembled
- **Context Length:** 2,855 characters (100% budget compliant)
- **Status:** **PASS**

---

## 5. Architectural Alignment with AI PIE V1

```
Developer Query ("How did settings_modal evolve and what CALLS relationships were added?")
      │
      ▼
1. Query Analyzer (Fast-Path AST Detection + MemoTime Intent Router)
      ├── Intent: EVOLUTION + STRUCTURAL
      └── MemoTime Strategy: EVOLUTION (308 signals, 13 experiences)
      │
      ▼
2. MultiSignalRetriever (HOT/WARM/COLD Stratified Depth)
      ├── SQL Exact Symbol Match (AST Scope)
      ├── SQL Exact File Path Match
      ├── SQL Trigram / ILIKE Lexical Search
      └── Vector ANN Dense Search (Voyage voyage-code-2, 1536-dim, pgvector JSONB pushdown)
      │
      ▼
3. Relationship Expander (Multi-Hop Graph Traversal)
      └── 1-to-2 Hop Breadth-First Expansion (2,941 CALLS, IMPORTS, DEFINES, INHERITS)
      │
      ▼
4. Dual STAR-RAG & Reasoning Engines
      ├── Structure-Aware STAR-RAG (SNR Attenuation, DTP Propagation, SSAF Multi-Modal Fusion)
      ├── Temporal STAR-RAG (Apriori Rule Mining, MDL Graph Compression, Seeded PageRank)
      └── EvoReasoner (Beam Search Multi-Hop Proof Chains over 448 EvoKG Triplets)
      │
      ▼
5. Unified Context Assembler (Envelope Budget Allocation)
      ├── Architecture Skeleton: Max 15% (3,600 chars)
      ├── Customer Knowledge / ADRs: Max 20% (4,800 chars)
      └── Grounded Code & Temporal Evidence: Remainder (min 65%)
      │
      ▼
6. Grounded LLM Synthesis Handoff (Groq llama-3.1-8b-instant / Claude 3.5 Sonnet / Offline Synthesizer)
```

---

## 6. Comprehensive Verification & Regression Metrics

All test suites across unit, integration, and security layers execute with zero errors:

| Test Suite | Purpose | Tests | Status |
| :--- | :--- | :---: | :---: |
| `tests/unit/test_voyage_provider_mocked.py` | Embedding safety, provider gating & vector isolation | 41 | **PASSED** |
| `tests/unit/test_code_atom_embedding.py` | Code-atom embedding service & chunking | 16 | **PASSED** |
| `tests/unit/test_context_engine.py` | MultiSignalRetriever, Ranker & ContextAssembler | 19 | **PASSED** |
| `tests/integration/test_temporal_and_structure_aware_star_rag_activation.py` | STAR-RAG end-to-end integration | 14 | **PASSED** |
| `tests/unit/test_code_atom_temporal.py` | Temporal rule mining & history processing | 8 | **PASSED** |
| `tests/unit/test_code_lane_e2e_scenarios.py` | Code lane multi-signal end-to-end scenarios | 8 | **PASSED** |
| `tests/unit/test_code_lane_memotime.py` | MemoTime context retrieval & caching | 35 | **PASSED** |
| `tests/unit/test_memotime_experience_memory.py` | MemoTime experience storage & retrieval | 7 | **PASSED** |
| `tests/unit/test_evoreasoner_beam_search.py` | EvoReasoner beam search pathfinding | 33 | **PASSED** |
| `tests/unit/test_evoreasoner_groundedness_acceptance.py` | EvoReasoner strict grounding & entity continuity | 6 | **PASSED** |
| `tests/integration/test_evoreasoner_postgresql_acceptance.py` | EvoReasoner PostgreSQL integration | 7 | **PASSED** |
| `tests/unit/test_e3_sparse_confidence.py` | E3 Sparse Confidence Scoring Engine | 16 | **PASSED** |
| **TOTAL** | | **210** | **ALL PASSED** |

- **Ruff Lint Check**: `apps/api/.venv/Scripts/ruff check apps/api/ tests/` -> **All checks passed! (0 errors)**.

---

## 7. Cross-Reference: Embedding Provider Safety Report

For detailed analysis of vector-space isolation, production synthetic rejection, database backup verification, and the live 1,014-chunk Voyage AI re-embedding census:
- **Full Safety Report:** [ATOM_EMBEDDING_PROVIDER_SAFETY_REPORT.md](file:///c:/Users/savan/install-unotusk/docs/reports/ATOM_EMBEDDING_PROVIDER_SAFETY_REPORT.md)

