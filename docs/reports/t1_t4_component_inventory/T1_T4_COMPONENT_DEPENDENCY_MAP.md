# T1–T4 Component Dependency Map and Architecture Flows

## Executive Overview

This document maps the real, repository-grounded implementation dependencies and operational workflows across Tracks T1–T4:
- **T1: ATOM** (Atomic Code Fact Extraction & Commit Chunk Mapping)
- **T2: EvoKG / EvoReasoner** (Evolutionary Knowledge Graph & Multi-Route Beam-Search Reasoner)
- **T3: MemoTime** (Operator-Aware Temporal Intent Classification & Experience Memory)
- **T4: STAR-RAG** (Spatio-Temporal Association Rule Mining & Seeded Personalized PageRank)

Each flow is illustrated using Mermaid diagrams reflecting the exact code execution paths in `apps/api/src/`. Furthermore, this document provides an architectural analysis of circular dependencies, duplicated responsibilities, disconnected modules, and code-level boundaries.

---

## 1. End-to-End System Architecture

The following diagram illustrates how the four tracks interact through the core storage layer (PostgreSQL 16 + pgvector) and the unified orchestration pipeline (`ProjectContextEngine`).

```mermaid
flowchart TD
    subgraph Ingestion ["Ingestion & Extraction Lane"]
        GitRepo["Git Repository / Commits"] --> IngestSvc["IngestionService<br/>(ingestion_service.py)"]
        IngestSvc --> TreeSitter["Tree-sitter Parser Engine<br/>(Python, TS, JS, Go)"]
        IngestSvc --> AtomDecomp["CodeAtomDecomposer<br/>(decomposer.py)"]
        AtomDecomp --> FactDecomp["AtomicFactDecomposer<br/>(fact_decomposer.py)"]
        AtomDecomp --> RelExtract["CodeRelationExtractor<br/>(relation_extractor.py)"]
        RelExtract --> RelResolver["CodeRelationResolver<br/>(relation_resolver.py)"]
        AtomDecomp --> ChunkMap["CodeChunkMapper<br/>(chunk_mapper.py)"]
        AtomDecomp --> AtomEmbed["CodeAtomEmbeddingService<br/>(embedding.py)"]
        RelResolver --> EvoPersist["EvoKGPersistenceService<br/>(service.py)"]
        EvoPersist --> EvoContra["EvoKGContradictionEngine<br/>(contradiction.py)"]
    end

    subgraph Storage ["Persistent Storage Layer (PostgreSQL 16 + pgvector)"]
        ChunkMap --> CodeChunksTable[("code_chunks<br/>(ATOM Chunks + Vectors)")]
        AtomEmbed --> CodeChunksTable
        EvoContra --> EvoKGTable[("evokg_triplets<br/>(Temporal Knowledge Graph)")]
        MemoStoreWrite --> MemoExpTable[("memotime_experiences<br/>(Verified Experiences)")]
    end

    subgraph QueryPipeline ["Query & Investigation Lane (ProjectContextEngine)"]
        UserQuery["User Question"] --> QueryAnalyzer["QueryAnalyzer<br/>(query_analyzer.py)"]
        QueryAnalyzer --> IntentClass["classify_temporal_intent<br/>(memotime.py)"]
        
        UserQuery --> ContextEngine["ProjectContextEngine.investigate<br/>(engine.py)"]
        IntentClass --> ContextEngine
        
        ContextEngine --> MultiRetriever["MultiSignalRetriever<br/>(retriever.py)"]
        CodeChunksTable -.-> MultiRetriever
        
        MultiRetriever --> RelExpander["RelationshipExpander<br/>(graph_expander.py)"]
        
        RelExpander --> StarRagSvc{"STAR_RAG_ENABLED?"}
        StarRagSvc -- Yes --> StarRagPipe["StarRagContextService<br/>(star_rag.py)"]
        StarRagSvc -- No --> MemoTimeSvc{"MEMOTIME_ENABLED?"}
        StarRagPipe --> MemoTimeSvc
        
        MemoTimeSvc -- Yes --> MemoPipe["MemoTimeService<br/>(memotime.py)"]
        MemoExpTable -.-> MemoPipe
        MemoTimeSvc -- No --> MultiRanker["MultiSignalRanker<br/>(ranker.py)"]
        MemoPipe --> MultiRanker
        
        MultiRanker --> EvoReasonCheck{"EVOREASONER_ENABLED?"}
        EvoReasonCheck -- Yes --> EvoPlanner["EvoRoutePlanner<br/>(planner.py)"]
        EvoPlanner --> EvoBeam["EvoBeamSearchEngine<br/>(beam_search.py)"]
        EvoKGTable -.-> EvoBeam
        EvoBeam --> EvoAgg["ProofChainAggregator<br/>(aggregator.py)"]
        EvoAgg --> ContextAssembler["ContextAssembler<br/>(assembler.py)"]
        EvoReasonCheck -- No --> ContextAssembler
        
        ContextAssembler --> LLMGen["LLMProvider.generate_grounded_answer<br/>(llm/)"]
        LLMGen --> GroundedAnswer["GroundedAnswerResponse"]
        
        LLMGen -.-> MemoStoreWrite["MemoTimeExperienceStore<br/>(Write-Back)"]
    end
```

---

## 2. Ingestion & Extraction Flow (T1 $\to$ T2 Bridge)

This flow illustrates how Git commits are decomposed by T1 (ATOM) into atomic code facts and relations, and subsequently passed to T2 (EvoKG) for relational persistence.

```mermaid
sequenceDiagram
    autonumber
    participant Worker as Background Worker / CLI
    participant Ingest as IngestionService
    participant Git as GitCommitExtractor
    participant Parser as Tree-sitter Parser
    participant ATOM as CodeAtomDecomposer
    participant Facts as AtomicFactDecomposer
    participant Relations as CodeRelationExtractor
    participant Resolver as CodeRelationResolver
    participant ChunkMapper as CodeChunkMapper
    participant EvoKG as EvoKGPersistenceService
    participant DB as PostgreSQL 16 (code_chunks / evokg_triplets)

    Worker->>Ingest: run_ingestion(snapshot_id)
    Ingest->>Git: extract_incremental_commit_artifacts(repo_path)
    Git-->>Ingest: GitCommitArtifact (diffs, hunks, commit_sha)
    Ingest->>Parser: parse_code(file_contents)
    Parser-->>Ingest: AST Syntax Trees
    Ingest->>ATOM: decompose(commit_artifact, ast_trees)
    
    ATOM->>Facts: decompose_facts(hunks, ast_nodes)
    Facts-->>ATOM: list[AtomicCodeFact]
    
    ATOM->>Relations: extract_relations(hunks, ast_nodes)
    Relations-->>ATOM: list[CodeRelation]
    
    ATOM->>Resolver: resolve_relations(relations, project_symbol_table)
    Resolver-->>ATOM: list[CodeRelation] (scoped & canonicalized)
    
    ATOM-->>Ingest: CodeAtomDecompositionResult
    
    Ingest->>ChunkMapper: resolve_and_map_atomic_changes(decomp_result)
    ChunkMapper-->>Ingest: list[CodeChunk] (with commit_sha, fingerprint, provenance)
    Ingest->>DB: session.add_all(code_chunks)
    
    opt EVOKG_ENABLED is True
        Ingest->>EvoKG: persist_relations(decomp_result.relations, repository_id, branch)
        EvoKG->>DB: INSERT INTO evokg_triplets (with contradiction resolution)
    end
    
    Ingest->>DB: commit transaction
```

---

## 3. Temporal Knowledge Storage Flow (T2 Contradiction & Exclusivity)

This flow details how T2 (EvoKG) ingests candidate relations, performs contradiction checks, supersedes obsolete assertions, and enforces the partial unique index.

```mermaid
flowchart TD
    NewRel["New CodeRelation Candidate<br/>(subject, relation, object, t_start)"] --> CheckTaxonomy["Check CodeRelationTaxonomy<br/>(taxonomy.py)"]
    CheckTaxonomy --> IsExclusive{"Is Relation Exclusive?<br/>(e.g. IMPLEMENTS, RETURNS)"}
    
    IsExclusive -- No --> NonExclusiveInsert["Insert Non-Exclusive Triplet<br/>(is_exclusive = False)"]
    
    IsExclusive -- Yes --> QueryActive["Query Active Triplets with Matching<br/>(repository_id, branch, subject_id, relation, scope_key)<br/>WHERE valid_to IS NULL"]
    
    QueryActive --> ActiveFound{"Active Triplet Found?"}
    
    ActiveFound -- No --> InsertExclusive["Insert Active Exclusive Triplet<br/>(valid_from = t_start, valid_to = NULL)"]
    
    ActiveFound -- Yes --> CheckTarget{"Same Target Object?"}
    
    CheckTarget -- Yes --> Dedup["Duplicate Assertion Ignored<br/>(Fingerprint Deduplication)"]
    
    CheckTarget -- No --> TemporalCompare{"New t_start >= Existing valid_from?"}
    
    TemporalCompare -- Yes --> Supersede["Supersede Existing Triplet:<br/>1. Set existing.valid_to = new.valid_from<br/>2. Set existing.superseded_by_id = new.id<br/>3. Set new.supersedes_id = existing.id<br/>4. Insert new triplet as active"]
    
    TemporalCompare -- No --> ConflictFound["Temporal Anomaly Detected:<br/>1. Mark new triplet has_temporal_conflict = True<br/>2. Set conflict_detail with anomaly description<br/>3. Insert with is_uncertain = True"]

    Supersede --> DBCommit["Commit to PostgreSQL 16<br/>Enforces partial index uq_evokg_active_exclusive"]
    InsertExclusive --> DBCommit
    NonExclusiveInsert --> DBCommit
    ConflictFound --> DBCommit
```

---

## 4. Graph Reasoning Flow (T2 EvoReasoner Multi-Route Beam Search)

This flow illustrates the multi-route reasoning pipeline executed when `EVOREASONER_ENABLED` is active.

```mermaid
flowchart TD
    RankedSeeds["Top Ranked Candidates & Query Symbols"] --> RoutePlanner["EvoRoutePlanner.generate_multi_route_plan<br/>(planner.py)"]
    
    RoutePlanner --> CostEst["RouteCostEstimator.estimate_cost<br/>(cost_estimator.py)"]
    CostEst --> RouteDedup["RouteDeduplicator.deduplicate<br/>(deduplicator.py)"]
    RouteDedup --> SelectedRoutes["Selected Non-Overlapping Routes<br/>(max 3 routes, max 4 hops)"]
    
    SelectedRoutes --> BeamSearch["EvoBeamSearchEngine.search_paths<br/>(beam_search.py)"]
    
    subgraph BeamSearchLoop ["Beam Search Iteration (per hop, beam width = 5)"]
        BeamSearch --> ExpandNeighbors["Query evokg_triplets for outgoing & inverse edges<br/>WHERE repository_id = repo AND branch = branch"]
        ExpandNeighbors --> FilterTemporal["Filter Temporal Validity Interval<br/>valid_from <= t_query <= valid_to"]
        FilterTemporal --> AvoidCycles["Prune Cyclic Visits<br/>(visited_entities check)"]
        AvoidCycles --> ScorePaths["PathScorer.score_path<br/>(path_scorer.py)"]
        ScorePaths --> PruneBeam["Retain Top-5 Candidate Paths per Route"]
    end
    
    PruneBeam --> ChainValidator["ProofChainValidator.validate_chain<br/>(validator.py)"]
    ChainValidator --> ChainAggregator["ProofChainAggregator.aggregate_paths<br/>(aggregator.py)"]
    ChainAggregator --> GroundedChains["GroundedProofChain Collection<br/>(Formatted into Markdown by ContextAssembler)"]
```

---

## 5. Retrieval and Ranking Flow (Shared $\to$ T4 $\to$ T3 $\to$ T2)

This flow illustrates the multi-stage candidate scoring pipeline inside `ProjectContextEngine.investigate`.

```mermaid
flowchart LR
    subgraph S1 ["Stage 1: Multi-Signal Retrieval"]
        Q["User Query"] --> MSR["MultiSignalRetriever<br/>(retriever.py)"]
        MSR --> C1["File Match (1.3)"]
        MSR --> C2["Symbol Match (1.5)"]
        MSR --> C3["Content Match (1.1)"]
        MSR --> C4["Dependency Match (0.9)"]
        MSR --> C5["Vector Cosine (1.4)"]
        MSR --> C6["Semantic Concept (1.2)"]
    end

    subgraph S2 ["Stage 2: Graph Expansion"]
        MSR --> RE["RelationshipExpander<br/>(graph_expander.py)"]
        RE --> E1["2-Hop BFS Dependencies"]
        RE --> E2["Symbol Callers / Definitions"]
        RE --> E3["ATOM Temporal Relations"]
    end

    subgraph S3 ["Stage 3: STAR-RAG (T4)"]
        RE --> SR{"STAR_RAG_ENABLED?"}
        SR -- Yes --> StarRag["StarRagContextService<br/>- Apriori Rule Mining<br/>- MDL Graph Pruning<br/>- Seeded PageRank"]
        StarRag --> SigStar["Inject star_rag_ppr (1.6)"]
        SR -- No --> MT
    end

    subgraph S4 ["Stage 4: MemoTime (T3)"]
        SigStar --> MT{"MEMOTIME_ENABLED?"}
        MT -- Yes --> MemoTime["MemoTimeService<br/>- Tree-of-Time Propagation<br/>- Allen Interval Operators<br/>- Experience Memory Lookup"]
        MemoTime --> SigMemo["Inject memotime_temporal_match (1.5)<br/>Inject memotime_experience (1.5)"]
        MT -- No --> MSRank
    end

    subgraph S5 ["Stage 5: Multi-Signal Ranking"]
        SigMemo --> MSRank["MultiSignalRanker<br/>(ranker.py)"]
        MSRank --> Dedup["Deduplicate Candidates<br/>(Fingerprint / Symbol Key)"]
        Dedup --> Supersede["resolve_temporal_supersession<br/>(demote superseded 0.4x, deleted 0.15x)"]
        Supersede --> NonTest["Non-test Query Demotion (0.7x)"]
        NonTest --> RankedList["Final Ranked Candidates"]
    end
```

---

## 6. Context Assembly and Synthesis Flow

```mermaid
flowchart TD
    RankedCandidates["Ranked Candidates<br/>(MultiSignalRanker)"] --> Assembler["ContextAssembler.assemble_context<br/>(assembler.py)"]
    ProofChains["Grounded Proof Chains<br/>(ProofChainAggregator)"] --> Assembler
    
    subgraph BudgetAllocation ["Budget Partitioning (Total Budget: 3500 Tokens)"]
        Assembler --> ProofBudget["Proof Chains Budget:<br/>min(25% of total budget, 2500 chars)"]
        Assembler --> CandidateBudget["Code Candidates Budget:<br/>Remaining ~75% of budget"]
    end
    
    ProofBudget --> FormatChains["Format [PROOF CHAIN] Markdown Sections:<br/>- Temporal validity interval<br/>- Traversed hops and inverse tags<br/>- Conflict warnings & uncertainty notes"]
    
    CandidateBudget --> FormatCandidates["Format Candidate Chunks:<br/>- Commit SHA, Author, Date, Change Type<br/>- Temporal status: CURRENT / SUPERSEDED / DELETED<br/>- Grounded semantic facts & temporal relations<br/>- Max 1500 chars content truncation"]
    
    FormatChains --> MergeContext["AssembledContext.prompt_context<br/>(Markdown Prompt Buffer)"]
    FormatCandidates --> MergeContext
    
    MergeContext --> LLM["LLMProvider.generate_grounded_answer<br/>(Groq / Claude / Offline Synthesizer)"]
    
    LLM --> Answer["GroundedAnswerResponse<br/>(Answer + Evidence Items + Debug Telemetry)"]
```

---

## 7. Experience Memory Flow (T3 Read, Invalidate, Write-Back)

This flow illustrates the continuous learning loop provided by MemoTime's experience memory store.

```mermaid
sequenceDiagram
    autonumber
    participant Engine as ProjectContextEngine
    participant Query as QueryAnalyzer
    participant Store as MemoTimeExperienceStore
    participant MemoTime as MemoTimeService
    participant Ranker as MultiSignalRanker
    participant LLM as LLMProvider
    participant DB as PostgreSQL 16 (memotime_experiences)

    Engine->>Query: analyze_query_async(question)
    Query-->>Engine: AnalyzedQuery (intent_type, symbol_candidates)
    
    Engine->>Store: retrieve_relevant_experiences_async(repo_id, branch, symbols, intent_type)
    Store->>DB: SELECT FROM memotime_experiences WHERE repo = repo AND branch = branch
    DB-->>Store: list[MemoTimeExperience]
    Store-->>Engine: Reusable Historical Experiences
    
    Engine->>MemoTime: run_memotime_pipeline(candidates, analyzed, experiences)
    MemoTime-->>Engine: MemoTimePipelineResult (applied signals, candidate adjustments)
    
    Engine->>Ranker: rank_candidates(candidates)
    Ranker-->>Engine: ranked_candidates
    
    Engine->>LLM: generate_grounded_answer(context)
    LLM-->>Engine: GroundedAnswer (confidence_score, evidence)
    
    opt Outcome is Verified & Confidence >= 0.85
        Engine->>Store: record_verified_experience_async(repo_id, branch, query, intent_type, outcome)
        Store->>DB: INSERT INTO memotime_experiences (query_text, intent_type, target_entities, verified_outcome)
        DB-->>Store: Stored Experience ID
    end
```

---

## 8. Structural Code Health Analysis

Based on repository inspection and actual implementation verification, this section reports the structural findings across T1–T4 code modules.

### 8.1 Circular Dependency Management
- **Finding**: Zero unmanaged circular import cycles exist in production execution.
- **Implementation Mechanism**: The context engine relies on **lazy local imports** inside method scopes in `apps/api/src/services/context_engine/engine.py` (e.g., `from apps.api.src.services.code_atom.embedding import generate_code_embedding`, `from apps.api.src.services.context_engine.star_rag import StarRagContextService`, `from apps.api.src.services.evoreasoner.planner import EvoRoutePlanner`).
- **Architectural Trade-off**: This prevents circular imports between the context engine and specific track services, though it introduces runtime import overhead on initial function invocation.

### 8.2 Duplicated Responsibilities
1. **Deterministic Text Embedding Fallback**:
   - `generate_text_embedding` is defined in `apps/api/src/services/context_engine/retriever.py` (lines 29–60).
   - An equivalent deterministic 1536-dimensional hash-based fallback `_generate_deterministic_embedding` exists in `apps/api/src/services/code_atom/embedding.py` (lines 28–60).
   - *Impact*: Both produce normalized 1536-dimensional vectors using MD5 token hashing, but maintain separate implementations.
2. **Temporal Intent Classification**:
   - `classify_temporal_intent` is implemented in `apps/api/src/services/context_engine/memotime.py`.
   - Heuristic temporal keyword markers (`TEMPORAL_MARKERS`) are independently defined in `apps/api/src/services/context_engine/query_analyzer.py`.
   - *Impact*: `query_analyzer.py` delegates to `classify_temporal_intent` when present, but maintains a fallback boolean check (`is_temporal`) if classification fails.

### 8.3 Disconnected or Standalone Modules
1. **`apps/api/src/services/code_atom/graph_service.py`**:
   - Contains an in-memory graph construction utility for atomic change relations.
   - *Status*: Unit tests pass, but `IngestionService` writes directly to `EvoKGPersistenceService` rather than passing through `CodeAtomGraphService`.
2. **`apps/api/src/services/context_engine/star_rag.py` (Apriori Mining vs Live Ingestion)**:
   - `EntityRelationMiner` mines association rules over the in-memory retrieved candidate chunks rather than querying a persistent pre-mined offline rule cache.
   - *Status*: Active in-memory, but does not persist mined rules across server restarts.

### 8.4 Dead Code Analysis
- **Result**: No dead or unreferenced top-level files exist under `apps/api/src/services/code_atom/`, `apps/api/src/services/evokg/`, or `apps/api/src/services/evoreasoner/`. All 12 T1 files, 12 T2 files, T3 modules, and T4 modules are actively referenced either by `ingestion_service.py`, `engine.py`, `assembler.py`, or the automated test suite.
