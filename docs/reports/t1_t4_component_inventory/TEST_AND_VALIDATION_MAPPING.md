# Test and Validation Mapping

## Executive Overview

This document provides a technical inventory of all test suites, test categories, benchmark implementations, real database acceptance suites, and test coverage gaps across Tracks T1–T4.

Across the codebase, **473 automated tests** cover the Code Lane intelligence tracks:
- **T1: ATOM** — 14 test suites, 155 tests
- **T2: EvoKG / EvoReasoner** — 12 test suites, 159 tests
- **T3: MemoTime** — 2 test suites, 42 tests
- **T4: STAR-RAG** — 2 test suites, 23 tests
- **Shared & Cross-Track** — 9 test suites, 94 tests

Importantly, this inventory distinguishes **implemented functionality** from **tested functionality**, noting where unit tests validate isolated logic versus where integration tests validate live PostgreSQL 16 / pgvector execution.

---

## 1. Track T1 (ATOM) Test Suites

| Test File Path | Test Type | Test Count | Target Component(s) | Verified Functionality |
|---|---|---|---|---|
| `tests/unit/test_code_atom_decomposer.py` | Unit | 17 | `CodeAtomDecomposer` | Multi-hunk diff decomposition, line offset calculation, single-function and multi-function changes, syntax boundary detection. |
| `tests/unit/test_code_atom_chunk_integration.py` | Integration | 16 | `CodeChunkMapper`, `IngestionService` | Integration between ATOM change objects and SQLAlchemy `CodeChunk` persistence, fingerprinting, and metadata population. |
| `tests/unit/test_code_atom_incremental.py` | Unit / Integration | 16 | `git_extractor.py`, `ingestion_service.py` | Commit sequence processing, multi-commit linear history, parent commit resolution, and incremental diff ingestion. |
| `tests/unit/test_code_atom_embedding.py` | Unit | 16 | `embedding.py`, Voyage code-3, Hash Fallback | 1536-dimensional embedding generation, vector normalization, Voyage code-3 client mocking, and deterministic fallback reproducibility. |
| `tests/unit/test_code_atom_temporal_relations.py` | Unit | 12 | `relation_extractor.py`, `temporal.py` | Temporal relation extraction from code changes, subject/object normalization, and start/end validity tagging. |
| `tests/unit/test_code_atom_facts.py` | Unit | 12 | `fact_decomposer.py` | AST-aware atomic code fact extraction, semantic type classification (`BEHAVIOR`, `ARCHITECTURAL_DECISION`), and uncertainty tagging. |
| `tests/unit/test_code_atom_relationships.py` | Unit | 11 | `relation_extractor.py`, `taxonomy.py` | Structural relationship taxonomy mapping (`CALLS`, `IMPORTS`, `DEFINES`, `INHERITS_FROM`, `INSTANTIATES`). |
| `tests/unit/test_code_atom_relation_resolution.py` | Unit | 11 | `relation_resolver.py` | Multi-file and cross-module import and call resolution, aliased imports, and canonical entity scoping. |
| `tests/unit/test_code_atom_retrieval.py` | Unit | 10 | `retriever.py`, ATOM Metadata | Candidate retrieval filtering and ranking by ATOM commit SHA, message, author, and semantic facts. |
| `tests/unit/test_code_atom_e2e_pipeline.py` | Integration | 9 | End-to-End ATOM Pipeline | Full pipeline execution from raw git diff artifact to decomposed chunks, facts, relations, and persistence. |
| `tests/unit/test_code_atom_temporal.py` | Unit | 8 | `temporal.py`, `ranker.py` | Lifecycle state transitions (`CURRENT`, `SUPERSEDED`, `DELETED`), supersession resolution, and chronological sorting. |
| `tests/unit/test_code_atom_scope_resolution.py` | Unit | 8 | `normalization.py`, AST resolution | Lexical scope resolution for inner functions, nested classes, and shadowed variable names. |
| `tests/unit/test_code_atom_real_repo_eval.py` | Benchmark | 8 | Real Git Repositories | Evaluates ATOM decomposition accuracy, fact extraction, and relation extraction on real-world multi-commit repositories. |
| `tests/unit/test_code_atom_quality_eval.py` | Benchmark | 7 | Quality Metrics | Evaluates atomicity, fact precision, false positive rates, and hunk boundary fidelity against golden standards. |

**Total T1 Tests: 155**

---

## 2. Track T2 (EvoKG / EvoReasoner) Test Suites

| Test File Path | Test Type | Test Count | Target Component(s) | Verified Functionality |
|---|---|---|---|---|
| `tests/unit/test_evoreasoner_beam_search.py` | Unit | 33 | `EvoBeamSearchEngine`, `PathScorer` | Multi-hop beam search path exploration, beam width 5, temporal consistency filtering, inverse relation expansion, path scoring, and pruning. |
| `tests/unit/test_evoreasoner_proof_chains.py` | Unit | 30 | `validator.py`, `aggregator.py` | Proof-chain aggregation, cycle detection, transitive relation synthesis, confidence bounding, conflict annotation, and markdown rendering. |
| `tests/unit/test_unit/test_evokg_contradiction.py` | Unit | 16 | `EvoKGContradictionEngine` | Exclusive relation conflict detection, temporal supersession ($t_{\text{end}} = t_{\text{start}}$), non-exclusive coexistence, and scope-key isolation. |
| `tests/unit/test_evoreasoner_planner.py` | Unit | 14 | `EvoRoutePlanner`, `cost_estimator.py`, `deduplicator.py` | Multi-route query planning, seed entity identification, route cost estimation, and non-overlapping route deduplication. |
| `tests/integration/test_evokg_real_postgresql_acceptance.py` | Integration (Acceptance) | 14 | Real PostgreSQL 16 + `evokg_triplets` | Real database execution of migration `0011`, partial unique index `uq_evokg_active_exclusive` enforcement, and atomic transaction rollbacks. |
| `tests/unit/test_evokg_persistence.py` | Unit / Integration | 11 | `EvoKGPersistenceService` | Async triplet insertion, batching, fingerprint deduplication, updating `valid_to` timestamps, and snapshot linking. |
| `tests/unit/test_evokg_relation_taxonomy.py` | Unit | 10 | `taxonomy.py` | Exclusivity rules, inverse relation mapping, confidence level assignment, and taxonomy validation. |
| `tests/integration/test_evoreasoner_postgresql_acceptance.py` | Integration (Acceptance) | 8 | PostgreSQL 16 + Beam Search | Live database beam search queries across connected `evokg_triplets`, verifying index utilization and sub-millisecond hop traversal. |
| `tests/integration/test_evoreasoner_benchmark.py` | Benchmark | 7 | End-to-End EvoReasoner | Multi-hop reasoning accuracy, proof-chain precision, recall on historical architecture queries, and route planning latency against synthetic benchmark datasets. |
| `tests/unit/test_evokg_ingestion.py` | Integration | 6 | `IngestionService` $\to$ EvoKG | Automatic triplet persistence during repository snapshot ingestion when `EVOKG_ENABLED=True`. |
| `tests/unit/test_evoreasoner_production_readiness.py` | Stress / Unit | 5 | Production Readiness | Concurrency, memory bounds during large beam search graphs, empty graph handling, and missing seed resilience. |
| `tests/unit/test_evokg_models_and_migration.py` | Unit | 5 | Migration `0011`, ORM Model | SQLAlchemy model validation, foreign key cascade checks, and migration upgrade/downgrade consistency. |

**Total T2 Tests: 159**

---

## 3. Track T3 (MemoTime) Test Suites

| Test File Path | Test Type | Test Count | Target Component(s) | Verified Functionality |
|---|---|---|---|---|
| `tests/unit/test_code_lane_memotime.py` | Unit | 35 | `StructuredTemporalIntent`, `TreeOfTime`, Allen Relations, Multi-Entity Consistency | Intent classification (`POINT_IN_TIME`, `EVOLUTION`, `ORDERING`, `DURATION`), 13 Allen interval relations (`before`, `meets`, `overlaps`, etc.), Tree-of-Time interval propagation, multi-entity temporal consistency checking, and candidate ranking adjustments. |
| `tests/unit/test_memotime_experience_memory.py` | Unit / Integration | 7 | `MemoTimeExperienceStore`, `MemoTimeExperience` | Experience memory async retrieval by `(repository_id, branch, intent_type)`, target entity matching, high-confidence write-back, and contradiction resolution. |

**Total T3 Tests: 42**

---

## 4. Track T4 (STAR-RAG) Test Suites

| Test File Path | Test Type | Test Count | Target Component(s) | Verified Functionality |
|---|---|---|---|---|
| `tests/unit/test_code_lane_star_rag.py` | Unit | 19 | `EntityRelationMiner`, `TemporalRuleGraphBuilder`, `MdlGraphSelector`, `SeededPprRetriever`, Gating | Apriori association rule mining, Hamming $\le 1$ temporal rule graph construction, Minimum Description Length (MDL) graph pruning, Seeded Personalized PageRank with hub attenuation, anchor gating (threshold 1.0 / 0.40), and fallback handling. |
| `tests/integration/test_star_rag_real_repo_benchmark.py` | Benchmark | 4 | Real Repository STAR-RAG | Evaluates rule mining quality, compression efficiency ($\mathcal{L}(M)$ reduction), retrieval precision, and latency on real repository commit histories. |

**Total T4 Tests: 23**

---

## 5. Shared & Cross-Track Test Suites

| Test File Path | Test Type | Test Count | Target Component(s) | Verified Functionality |
|---|---|---|---|---|
| `tests/unit/test_voyage_provider_mocked.py` | Unit | 24 | `embedding.py`, Voyage Client | Comprehensive mocking of Voyage AI code-3 API: batching, rate-limiting retry, network failure handling, and dimension verification. |
| `tests/unit/test_context_engine.py` | Integration | 19 | `MultiSignalRetriever`, `RelationshipExpander`, `MultiSignalRanker`, `ContextAssembler` | Full context pipeline integration: 6-channel retrieval, 2-hop BFS candidate expansion, candidate deduplication, token budget bounding, and markdown rendering. |
| `tests/unit/test_code_lane_feature_spec_contract.py` | Unit / Contract | 14 | `FeatureSpecificationGenerator`, Settings | Feature spec schema conformance, 6-section structure verification, evidence citation linking, and feature flag contract handling. |
| `tests/unit/test_code_lane_hardening.py` | Unit | 12 | Context Hardening, Ranker | Test/mock/fixture file demotion ($0.7\times$), keyword density scoring, JSON null-byte sanitization, and candidate noise filtering. |
| `tests/integration/test_code_lane_postgres_pgvector.py` | Integration (Acceptance) | 11 | Real PostgreSQL 16 + pgvector | PostgreSQL 16 connection, pgvector cosine distance operator `<=>`, ivfflat/hnsw vector indexing, and embedding storage in `code_chunks`. |
| `tests/unit/test_code_lane_e2e_scenarios.py` | Integration | 8 | End-to-End Scenarios | Real-world multi-step user scenarios: architectural questions, historical refactoring inquiries, and bug investigation. |
| `tests/unit/test_historical_retrieval_hardening.py` | Unit | 4 | Historical Retrieval | Retrieval hardening for deprecated components, superseded functions, and commit history queries. |
| `tests/integration/test_grounded_intelligence.py` | Integration | 1 | `IntelligenceService` | End-to-end grounded answer generation, verify citations match retrieved evidence items. |
| `tests/api/test_intelligence_api.py` | API Integration | 1 | REST API Routes | HTTP endpoint integration: `POST /api/v1/intelligence/ask`, response payload schemas, and conversation persistence. |

**Total Shared & Cross-Track Tests: 94**

---

## 6. Real PostgreSQL Acceptance Suites

Unlike mocked unit tests that run against in-memory SQLite or mocked database sessions, the repository contains **three dedicated PostgreSQL acceptance test files** that require a running PostgreSQL 16 instance with `pgvector`:

1. **`tests/integration/test_code_lane_postgres_pgvector.py` (11 tests)**:
   - Validates native `pgvector` extension activation (`CREATE EXTENSION IF NOT EXISTS vector`).
   - Inserts 1536-dimensional float vectors into `code_chunks.embedding`.
   - Executes native SQL `<=>` cosine distance ordering.
   - Verifies that results match cosine similarity ground truth.

2. **`tests/integration/test_evokg_real_postgresql_acceptance.py` (14 tests)**:
   - Validates Alembic migration `0011_evokg_triplets.py` execution against real PostgreSQL.
   - Verifies the partial unique index `uq_evokg_active_exclusive`:
     - Inserts active exclusive triplet $(A, \text{IMPLEMENTS}, B)$.
     - Attempts duplicate active exclusive triplet $(A, \text{IMPLEMENTS}, C)$ and asserts database-level `IntegrityError`.
     - Sets $t_{\text{end}}$ on the first triplet and confirms successful insertion of the second.

3. **`tests/integration/test_evoreasoner_postgresql_acceptance.py` (8 tests)**:
   - Validates live SQL queries executed during `EvoBeamSearchEngine.search_paths`.
   - Verifies that compound indexes `ix_evokg_active_outgoing` and `ix_evokg_temporal_lookup` are utilized by PostgreSQL query planner.
   - Measures multi-hop traversal latency across 1,000+ synthetic triplets.

---

## 7. Benchmark Test Suites

The repository contains **three dedicated benchmark evaluation suites**:

1. **`tests/integration/test_evoreasoner_benchmark.py` (7 benchmark tests)**:
   - Evaluates multi-route planning latency ($\le 25\text{ms}$).
   - Measures beam search path discovery recall ($\ge 85\%$) on synthetic benchmark graph with 50+ nodes and evolving temporal relationships.
   - Validates proof-chain precision against known architectural invariants.

2. **`tests/integration/test_star_rag_real_repo_benchmark.py` (4 benchmark tests)**:
   - Measures Apriori mining execution time across 500+ commit artifacts.
   - Evaluates Minimum Description Length (MDL) compression ratio ($\ge 30\%$ graph complexity reduction).
   - Compares Seeded PPR ranking accuracy against standard TF-IDF retrieval on real git commit histories.

3. **`tests/unit/test_code_atom_real_repo_eval.py` & `tests/unit/test_code_atom_quality_eval.py` (15 benchmark tests)**:
   - Measures Tree-sitter decomposition throughput (lines/second).
   - Evaluates fact extraction precision against manually labeled ground truth.
   - Validates zero duplicate chunks across multi-commit ingestions.

---

## 8. Implemented vs. Tested Functionality & Coverage Gaps

While unit and acceptance test coverage is extensive (473 passing tests), an engineering analysis identifies the following distinctions between implemented functionality and verified production readiness:

### 8.1 Tested Functionality (High Confidence)
- **ATOM Diff & AST Parsing**: Thoroughly tested across Python, TypeScript, and Go with 155 unit and integration tests.
- **EvoKG Contradiction & Partial Unique Index**: Verified under real PostgreSQL transactions; conflict detection is mathematically sound.
- **Beam Search Path Traversal**: Verified with comprehensive unit tests covering cycles, inverse relations, and temporal intervals.
- **Allen Interval Algebra in MemoTime**: All 13 Allen relations and Tree-of-Time propagation are covered by unit tests.
- **Seeded PPR & MDL in STAR-RAG**: Algorithm mechanics, Dirichlet smoothing, and hub attenuation are covered by unit tests.

### 8.2 Untested or Partially Tested Areas (Coverage Gaps)
1. **Live Multi-User Concurrent Ingestion**:
   - `IngestionService` tests run sequentially in single-tenant test harnesses. Concurrency locking during simultaneous git commit ingestion on the same repository is not stress-tested.
2. **Streaming LLM Token Generation**:
   - The API endpoints currently return monolithic `GroundedAnswerResponse` payloads. Server-Sent Events (SSE) token streaming is implemented in prototype clients but lacks automated API contract tests.
3. **Voyage AI Live API in Standard CI**:
   - Voyage AI integration is thoroughly tested under mocked conditions (`test_voyage_provider_mocked.py`), but live API tests (`test_voyage_live.py`) are skipped in CI unless an external API key is injected.
4. **Dynamic Route Cost Optimization**:
   - `RouteCostEstimator` in EvoReasoner uses static heuristic weights. The system does not currently test online reinforcement learning or adaptive weight tuning based on user feedback.
5. **Multi-Repository Federation**:
   - Tests strictly enforce repository and branch boundaries. Cross-repository microservice dependency traversal is intentionally blocked and not tested.
