# ATOM + Structure-Aware STAR-RAG Pipeline Architecture
## Technical Execution & Visual Flowchart Documentation

**Repository:** `Techteam-zephvion/install-unotusk`  
**Target Branch:** `main`  
**System Scope:** ATOM Code Lane + Structure-Aware STAR-RAG Graph Retrieval Engine  
**Document Target:** Comprehensive Architectural Pipeline & Execution Specification  

---

## 1. Executive Summary & Architectural Scope

Unotusk implements a dual-lane code intelligence architecture designed for evidence-grounded reasoning over evolving software repositories:

1. **ATOM Code Lane (Authoritative Baseline):**  
   A multi-signal retrieval, structural expansion, and deterministic ranking pipeline that parses raw source repositories into AST symbols (`CodeSymbol`), dependencies (`CodeDependency`), and atomic code-change chunks (`CodeChunk`). ATOM indexes textual definitions, exact symbol tokens, and 1536-dimensional dense embeddings (`pgvector`) to satisfy lexical, syntactic, and semantic queries with zero hallucination.

2. **Structure-Aware STAR-RAG Engine:**  
   A structural knowledge-graph retrieval engine based on MDPI *Electronics* 2026, 15(22), 5289 (*"STAR-RAG: Structure-Aware Graph Retrieval for Retrieval-Augmented Generation on Knowledge Graphs"*). It constructs fine-grained function-to-function and class-to-class call graphs (`FunctionGraph`), suppresses irrelevant edge traversals using question-conditioned Semantic Noise Routing (**SNR**), propagates structural context via Decoupled Topological Propagation (**DTP**) with logarithmic in-degree **Hub Attenuation** ($\kappa=0.75$), and dynamically balances semantic vs. topological signals via Semantic-Structural Adaptive Fusion (**SSAF**).

3. **Selective Intent Routing & Fallback Safety:**  
   A runtime intent router (`StarRagSelectiveRouter`) intercepts incoming developer queries. By default, `STRUCTURE_AWARE_STAR_RAG_ENABLED=False` ensures strict ATOM baseline execution. When enabled globally or via per-request payload overrides (`enable_structure_aware_star_rag`), targeted symbol/file lookups are routed to ATOM without graph overhead, while complex architectural, execution-flow, and cross-subsystem call-chain queries invoke the Structure-Aware STAR-RAG pipeline. If graph data is missing or topological reasoning encounters an exception, the system falls back gracefully to ATOM baseline ranking.

> [!IMPORTANT]
> **Architectural Distinction:** Unotusk contains two separate STAR-RAG modules that must not be conflated:
> - **Temporal STAR-RAG** (`apps/api/src/services/context_engine/star_rag.py`): Based on Zhu et al. (arXiv:2510.16715), mines temporal event patterns $(s, r, o, t)$ via Apriori, compresses rule-graphs with Minimum Description Length (MDL), and runs Seeded Personalized PageRank (PPR) for historical commit evolution. Governed by `STAR_RAG_ENABLED`.
> - **Structure-Aware STAR-RAG** (`apps/api/src/services/context_engine/star_rag_structure/`): Based on Zhong et al. (MDPI *Electronics* 2026, 15(22), 5289), operates on AST call graphs with SNR, DTP, Hub Attenuation, and SSAF. Governed by `STRUCTURE_AWARE_STAR_RAG_ENABLED`.

---

## 2. Flowchart 1: Complete Repository Ingestion Pipeline

The ingestion pipeline (`IngestionService.run_ingestion`) runs asynchronously inside the background worker or control plane. It processes a repository snapshot through cloning, file discovery, multi-language Tree-sitter AST parsing, atomic chunking, embedding generation, database persistence, and STAR-RAG graph cache precomputation.

```mermaid
flowchart TD
    subgraph S1["1. INGESTION INITIALIZATION & CLONING"]
        A1["API / Background Worker Trigger"] --> A2["IngestionService.run_ingestion(snapshot_id)"]
        A2 --> A3["Query RepositorySnapshot & Repository"]
        A3 --> A4{"override_local_dir provided?"}
        A4 -- "Yes (Local)" --> A5["source_dir = override_local_dir<br/>commit_sha = 'local-dev-commit'"]
        A4 -- "No (Git)" --> A6["GitHubClient.clone_repository()<br/>Decrypt Token via SecurityVault"]
        A6 --> A7["Clone to tempdir<br/>Extract commit_sha"]
        A5 --> A8["Snapshot Status = CLONING -> SCANNING"]
        A7 --> A8
    end

    subgraph S2["2. FILE DISCOVERY & FILTERING"]
        A8 --> B1["os.walk(source_dir)"]
        B1 --> B2["is_path_excluded() check<br/>(Prunes .git, node_modules, dist, venv)"]
        B2 --> B3["Per-File Heuristics: detect_language(),<br/>is_file_binary(), is_file_generated(), is_file_test()"]
        B3 --> B4["Compute Content SHA-256 & line_count<br/>(Max text size: 5MB)"]
        B4 --> B5["Snapshot.total_files = count<br/>Snapshot Status = PARSING"]
        B5 --> B6["Bulk Insert RepositoryFile Records<br/>(Pass 1: created_files_map)"]
    end

    subgraph S3["3. AST PARSING & ATOM CODE CHUNKING"]
        B6 --> C1["Iterate discovered_files (Pass 2)"]
        C1 --> C2{"f_info['parser_supported']?<br/>(Python, TS, JS, Go)"}
        C2 -- "Yes" --> C3["parse_code(content, language)<br/>via Tree-sitter Parser"]
        C3 --> C4["extract_symbols_from_tree()<br/>Class, Method, Function Nodes"]
        C4 --> C5["Bulk Insert CodeSymbol Records<br/>(Store start_line, end_line, metadata)"]
        C5 --> C6["Create CodeChunk for Top-Level Symbols<br/>& Child Methods"]
        C3 --> C7["extract_dependencies_from_tree()<br/>Imports, Requires, Package refs"]
        C7 --> C8["Buffer raw_deps_to_create"]
        C2 -- "No (Config/Markdown)" --> C9["Create File Header CodeChunk<br/>(chunk_type: CONFIG or MODULE)"]
        C6 --> C10["ATOM Git Commit Decomposition:<br/>extract_git_commit_artifact()"]
        C9 --> C10
        C10 --> C11["CodeAtomDecomposer.decompose()<br/>Resolve Atomic Diffs against Symbol Catalog"]
        C11 --> C12["resolve_and_map_atomic_changes()<br/>Generate CodeChunk per atomic diff"]
    end

    subgraph S4["4. DENSE EMBEDDING GENERATION & PERSISTENCE"]
        C6 --> D1["format_atom_code_embedding_input()<br/>commit_msg + file_path + symbol + code"]
        C12 --> D1
        C9 --> D1
        D1 --> D2["generate_atom_code_embedding()<br/>(1536 Dimensions)"]
        D2 --> D3{"Settings.EMBEDDING_PROVIDER"}
        D3 -- "'voyage' (Production)" --> D4["VoyageCodeEmbeddingBackend<br/>(POST https://api.voyageai.com/v1/embeddings)"]
        D3 -- "'development' / Offline" --> D5["DevelopmentCodeEmbeddingBackend<br/>(Deterministic MD5-based Synthesizer)"]
        D4 --> D6["Assign 1536-dim vector to CodeChunk.embedding"]
        D5 --> D6
        D6 --> D7["Persist CodeChunk to PostgreSQL (pgvector)<br/>Index: cosine distance hnsw/ivfflat"]
    end

    subgraph S5["5. DEPENDENCY LINKING & SNAPSHOT FINALIZATION"]
        C8 --> E1["Snapshot Status = INDEXING"]
        E1 --> E2["Resolve relative & external package paths<br/>Link source_file_id -> target_file_id"]
        E2 --> E3["Bulk Insert CodeDependency Records"]
        E3 --> E4["Snapshot Status = COMPLETED<br/>Project Status = READY<br/>session.commit()"]
    end

    subgraph S6["6. STAR-RAG GRAPH PRECOMPUTATION & CACHING"]
        E4 --> F1["CodeGraphCache.precompute_for_snapshot()<br/>(Ingestion-time Hook, non-fatal try/except)"]
        F1 --> F2["CodeGraphExtractor.build_graph_for_snapshot()<br/>Query RepositoryFile + CodeSymbol + CodeDependency"]
        F2 --> F3["Construct FunctionGraph:<br/>Nodes: FILE, CLASS, FUNCTION, METHOD, MODULE<br/>Edges: CALLS, DEFINES, IMPORTS, INHERITS"]
        F3 --> F4["CodeGraphCache.set_graph()<br/>Key: starrag:graph:{snapshot_id}:{commit_sha}"]
        F4 --> F5["Tier 1: Bounded Memory Cache (_MEMORY_GRAPH_CACHE)"]
        F4 --> F6["Tier 2: Redis JSON Serialization (TTL = 7 Days)"]
        F5 --> F7["Repository Fully Ready for ATOM & STAR-RAG Queries"]
        F6 --> F7
    end

    classDef error fill:#ffebee,stroke:#c62828,stroke-width:1px,color:#b71c1c;
    classDef pass fill:#e8f5e9,stroke:#2e7d32,stroke-width:1px,color:#1b5e20;
    classDef highlight fill:#e1f5fe,stroke:#0277bd,stroke-width:1px,color:#01579b;
    class A2,B6,C5,C12,D7,E4,F7 pass;
    class D4,D5,F5,F6 highlight;
```

### Ingestion Execution Details
1. **Pass 1 (File Hierarchy Registration):** `IngestionService` traverses `source_dir`, prunes blacklisted subtrees via `is_path_excluded()`, hashes non-binary source files, and writes initial `RepositoryFile` rows to PostgreSQL.
2. **Pass 2 (AST & Dependency Parsing):** Tree-sitter parsers parse supported source files (Python, TypeScript, JavaScript, Go). `extract_symbols_from_tree()` generates hierarchical `CodeSymbol` rows. Top-level and method definitions produce primary `CodeChunk` records. `extract_dependencies_from_tree()` populates internal and external `CodeDependency` edges.
3. **ATOM Git Decomposition:** `extract_git_commit_artifact()` extracts the latest commit metadata and unified diffs. `CodeAtomDecomposer` matches diff blocks against the AST symbol catalog, producing fine-grained atomic code-change chunks with deterministic fingerprints.
4. **Vector Generation:** `format_atom_code_embedding_input()` compiles commit context, path, symbol, and code snippet into a standardized payload. The configured backend (`VoyageCodeEmbeddingBackend` or `DevelopmentCodeEmbeddingBackend`) generates a 1536-dimensional vector stored in `CodeChunk.embedding` (`pgvector`).
5. **STAR-RAG Graph Precomputation:** After snapshot completion, `CodeGraphCache.precompute_for_snapshot()` compiles database files, symbols, and dependencies into an in-memory `FunctionGraph` and caches it in Redis (`starrag:graph:{snapshot_id}:{commit_sha}`) with a 7-day TTL.

---

## 3. Flowchart 2: Complete ATOM Retrieval Pipeline

The ATOM retrieval pipeline processes developer queries through query analysis, multi-signal candidate retrieval across PostgreSQL tables, graph expansion, multi-signal ranking, and context assembly.

```mermaid
flowchart TD
    subgraph Q1["1. QUERY ANALYSIS & EMBEDDING"]
        G1["Developer Query Text: 'How does UserService authenticate passwords?'"] --> G2["analyze_query_async(question)"]
        G2 --> G3["Tokenize, Strip Stop Words & Conjunctions"]
        G3 --> G4["Extract AnalyzedQuery:<br/>- keywords: ['userservice', 'authenticate', 'passwords']<br/>- symbol_candidates: ['UserService', 'authenticate']<br/>- path_candidates: ['userservice']<br/>- concept_keywords: ['auth', 'login', 'password']<br/>- is_temporal: False"]
        G4 --> G5["Generate Query Embedding Vector (1536 dim)<br/>generate_code_embedding(query, input_type='query')<br/>Fallback: generate_text_embedding()"]
    end

    subgraph Q2["2. MULTI-SIGNAL RETRIEVAL (MultiSignalRetriever)"]
        G5 --> H0["MultiSignalRetriever.retrieve_candidates()<br/>Target: RepositorySnapshot.id (Limit: 15 per signal)"]
        
        H0 --> H1["Signal 1: FILE SEARCH<br/>RepositoryFile.path ILIKE path_candidates<br/>RepositoryFile.filename ILIKE keywords"]
        H1 --> H1_S["Score: Exact=1.5, Prefix=1.2, Substring=0.8<br/>candidates['file:{id}']"]

        H0 --> H2["Signal 2: SYMBOL SEARCH<br/>CodeSymbol.name ILIKE symbol_candidates<br/>CodeSymbol.qualified_name ILIKE keywords"]
        H2 --> H2_S["Score: Exact=1.6, Prefix=1.2, Substring=0.8<br/>candidates['sym:{id}']"]

        H0 --> H3["Signal 3: CONTENT / CHUNK SEARCH<br/>CodeChunk.name, path, content, commit_message<br/>_check_definition_match() regex evaluation"]
        H3 --> H3_S["Score: Exact Name=1.4, Def Line=1.2,<br/>Path=1.0, Commit=0.95, Content=0.6<br/>candidates['chunk:{id}']"]

        H0 --> H4["Signal 4: DEPENDENCY SEARCH<br/>CodeDependency.external_package ILIKE keywords"]
        H4 --> H4_S["Score: dependency_match = 0.75<br/>candidates['dep:{id}']"]

        H0 --> H5["Signal 5: VECTOR SEARCH (pgvector)<br/>CodeChunk.embedding.cosine_distance(query_embedding)<br/>WHERE snapshot_id = ? AND embedding IS NOT NULL"]
        H5 --> H5_Q{"PostgreSQL dialect available?"}
        H5_Q -- "Yes (pgvector)" --> H5_N["SQL ORDER BY cosine_distance ASC LIMIT 15<br/>Similarity = 1.0 - distance (Threshold > 0.20)"]
        H5_Q -- "No / Exception" --> H5_M["In-Memory compute_cosine_similarity() Fallback"]
        H5_N --> H5_S["Score: vector_similarity = sim<br/>semantic_match = sim"]
        H5_M --> H5_S

        H0 --> H6["Signal 6: CONCEPT SYNONYM SEARCH<br/>Match CONCEPT_SYNONYMS across chunks & symbols"]
        H6 --> H6_S["Score: semantic_match = 0.85"]

        H1_S & H2_S & H3_S & H4_S & H5_S & H6_S --> H7["Merge & Deduplicate by Candidate ID<br/>Compute Initial Weighted Score:<br/>1.5*sym + 1.4*vec + 1.3*file + 1.2*sem + 1.1*cont + 0.9*dep"]
        H7 --> H8["raw_candidates: list[RetrievedCandidate]"]
    end

    subgraph Q3["3. STRUCTURAL RELATIONSHIP EXPANSION (RelationshipExpander)"]
        H8 --> I1["RelationshipExpander.expand_candidates()<br/>seed_candidates = raw_candidates, max_depth = 2"]
        I1 --> I2["Identify seed_file_ids from candidates"]
        I2 --> I3["BFS Frontier Traversal (Depth 1 to 2):<br/>Decay Multiplier: 0.75^(depth - 1)"]
        I3 --> I4["1. Discovered Defined Symbols: CodeSymbol in frontier files<br/>rel_path: '{src} -> defines -> {sym}' (signal: graph_expansion)"]
        I3 --> I5["2. Outbound Dependencies: CodeDependency where source in frontier<br/>rel_path: '{src} -> imports -> {target}' (signal: CALLEE)"]
        I3 --> I6["3. Inbound Callers: CodeDependency where target in frontier<br/>rel_path: '{src} -> caller of -> {target}' (signal: CALLER)"]
        I3 --> I7["4. Code Chunks defined in connected files"]
        I4 & I5 & I6 & I7 --> I8["_record_relationship_provenance():<br/>Store shortest hop, relationship_path, alternative_paths"]
        I8 --> I9["expanded_candidates: list[RetrievedCandidate]"]
    end

    subgraph Q4["4. MULTI-SIGNAL RANKING (MultiSignalRanker)"]
        I9 --> J1["MultiSignalRanker.rank_candidates()<br/>noise_threshold = 0.20"]
        J1 --> J2["_deduplicate_candidates():<br/>Merge overlapping fingerprints, files, and chunks"]
        J2 --> J3["resolve_temporal_supersession():<br/>Mark is_superseded, is_current, is_deleted"]
        J3 --> J4["Calculate Multi-Signal Raw Score:<br/>+ Base Signals (sym*1.5, file*1.3, cont*1.1, vec*1.4, sem*1.2, dep*0.9, graph*0.7)<br/>+ Exact Name & Path Match Boosts (+1.5, +0.8)<br/>+ Keyword Density Boosts (+0.8 name, +0.5 commit, +0.3 content)<br/>- Test / Mock Demotion (*0.7 unless query asks for tests)<br/>- Temporal Superseded / Deleted Demotion (*0.4, *0.15)"]
        J4 --> J5["Score Normalization: min(1.0, round(score / 3.0, 2))"]
        J5 --> J6["Filter noise: score >= noise_threshold (Floor guarantee: >= 3 candidates)"]
        J6 --> J7["ranked: list[RankedCandidate] (Sorted descending)"]
    end

    subgraph Q5["5. CONTEXT ASSEMBLY (ContextAssembler)"]
        J7 --> K1["ContextAssembler.assemble_context(ranked, max_tokens=6000)"]
        K1 --> K2["Enforce Character Budget: max_tokens * 4 = 24,000 chars"]
        K2 --> K3["Format Candidate Code Chunks (max 2500 chars/candidate)<br/>Include provenance, commit SHA, lines, and relationship headers"]
        K3 --> K4["AssembledContext:<br/>- prompt_context (Markdown)<br/>- evidence_items (Structured JSON)<br/>- related_entities (Entity names)"]
    end

    classDef pass fill:#e8f5e9,stroke:#2e7d32,stroke-width:1px,color:#1b5e20;
    classDef highlight fill:#e1f5fe,stroke:#0277bd,stroke-width:1px,color:#01579b;
    class G4,H8,I9,J7,K4 pass;
    class H5_N,H5_M,J4 highlight;
```

---

## 4. Flowchart 3: Complete STAR-RAG & Hybrid Routing Pipeline

This diagram shows how incoming queries are routed, how Structure-Aware STAR-RAG retrieves the graph, how SNR, DTP (with Hub Attenuation), SSAF, and Evidence Path Builder process candidates, and how the system preserves ranking and handles fallback.

```mermaid
flowchart TD
    subgraph R1["1. SELECTIVE ROUTING DECISION (StarRagSelectiveRouter)"]
        L1["Incoming Query + AnalyzedQuery + expanded_candidates"] --> L2["StarRagSelectiveRouter.should_route_to_star_rag()"]
        L2 --> L3{"Flag Enabled?<br/>STRUCTURE_AWARE_STAR_RAG_ENABLED<br/>or payload.enable_structure_aware_star_rag"}
        
        L3 -- "False (and not forced)" --> L4["Decision: False<br/>Reason: 'feature_flag_disabled'<br/>ROUTE TO ATOM BASELINE"]
        L3 -- "True (or force_star_rag=True)" --> L5{"Candidates available?"}
        
        L5 -- "No" --> L6["Decision: False<br/>Reason: 'no_candidates_available'<br/>ROUTE TO ATOM BASELINE"]
        L5 -- "Yes" --> L7{"Direct Symbol / File Lookup?<br/>(word_count <= 8 and exact symbol/path<br/>and NO structural keywords)"}
        
        L7 -- "Yes" --> L8["Decision: False<br/>Reason: 'direct_symbol_lookup_atom' or 'direct_path_lookup_atom'<br/>ROUTE TO ATOM BASELINE"]
        L7 -- "No" --> L9{"Structural Tracing Intent?<br/>(Query tokens in STRUCTURAL_KEYWORDS:<br/>trace, flow, call, dependency, hierarchy, lifecycle,<br/>pipeline, execution, architecture, subsystem, graph)"}
        
        L9 -- "Yes" --> L10["Decision: True<br/>Reason: 'structural_tracing_intent'<br/>ROUTE TO STRUCTURE-AWARE STAR-RAG"]
        L9 -- "No" --> L11{"Multi-Entity Relational Inquiries?<br/>len(analyzed_query.symbol_candidates) >= 2"}
        
        L11 -- "Yes" --> L12["Decision: True<br/>Reason: 'multi_entity_relational_intent'<br/>ROUTE TO STRUCTURE-AWARE STAR-RAG"]
        L11 -- "No" --> L13{"Architectural Subsystem Query?<br/>concept_keywords & candidate hop > 0"}
        
        L13 -- "Yes" --> L14["Decision: True<br/>Reason: 'architectural_subsystem_intent'<br/>ROUTE TO STRUCTURE-AWARE STAR-RAG"]
        L13 -- "No" --> L15["Decision: False<br/>Reason: 'standard_retrieval_atom'<br/>ROUTE TO ATOM BASELINE"]
    end

    subgraph R2["2. GRAPH RETRIEVAL & CACHE RESOLUTION"]
        L10 & L12 & L14 --> M1["StructureAwareStarRagService.run_pipeline_async()"]
        M1 --> M2{"STRUCTURE_AWARE_GRAPH_CACHE_ENABLED?"}
        M2 -- "True" --> M3["CodeGraphCache.get_graph(snapshot_id, commit_sha)"]
        M3 --> M4{"Tier 1 Memory HIT?"}
        M4 -- "Yes" --> M7["graph = cached_graph (cache_hit = True)"]
        M4 -- "No" --> M5{"Tier 2 Redis HIT?"}
        M5 -- "Yes" --> M7
        M5 -- "No" --> M6["Tier 3 DB Fallback:<br/>CodeGraphExtractor.build_graph_for_snapshot(session, file_ids)"]
        M6 --> M7
        M2 -- "False" --> M6
        M7 --> M8["Ensure all candidates exist as graph nodes<br/>Identify top 5 candidates as seed_node_ids"]
    end

    subgraph R3["3. SEMANTIC NOISE ROUTING (SNR)"]
        M8 --> N1["SemanticNoiseRouter.route_and_filter_edges()<br/>noise_threshold = 0.30, semantic_weight = 0.70"]
        N1 --> N2["Unconditionally accept seed-to-seed core edges"]
        N1 --> N3["For each directed edge e_ij (source -> target):<br/>1. target_sem_sim: Cosine sim or lexical overlap vs query<br/>2. rel_prior: CALLS=0.85, DEFINES=0.80, INHERITS=0.75, REFERENCES=0.65, IMPORTS=0.60<br/>3. logit = (target_sem_sim * 2.5) + (rel_prior * 0.8) - 1.5 + symbol_match_boost<br/>4. gate_alpha = sigmoid(logit / temperature)"]
        N3 --> N4["relevance = (0.70 * gate_alpha) + (0.30 * target_sem_sim)"]
        N4 --> N5{"relevance >= 0.30?"}
        N5 -- "Yes" --> N6["Accept Edge (active_edges.append)"]
        N5 -- "No" --> N7["Suppress Edge (Semantic Noise Rejection)"]
        N6 --> N8["Update FunctionGraph with active_edges"]
    end

    subgraph R4["4. DECOUPLED TOPOLOGICAL PROPAGATION & HUB ATTENUATION (DTP)"]
        N8 --> P1["DecoupledTopologicalPropagator.extract_directed_features()<br/>Compute in_degree, out_degree, directed_ratio, log-density"]
        P1 --> P2["compute_multi_order_connectivity(max_hops=3, decay=0.75):<br/>Transition matrix propagation: p_next = p_curr / out_degree"]
        P2 --> P3["Calculate Multi-Hop Score: hop_sum = sum(p_k * (0.75^(k-1)))"]
        P3 --> P4{"Is node a query seed?"}
        P4 -- "Yes" --> P5["raw_struct = max(0.50, hop_sum)<br/>(Seed nodes never penalized)"]
        P4 -- "No" --> P6{"Hub Attenuation enabled & in_degree > 0?"}
        P6 -- "Yes" --> P7["attenuation = 1.0 / (1.0 + 0.75 * log1p(in_degree))<br/>raw_struct = hop_sum * attenuation<br/>(Suppresses generic utility sinks)"]
        P6 -- "No" --> P8["raw_struct = hop_sum"]
        P5 & P7 & P8 --> P9["candidate.signals['dtp_structural'] = min(1.0, round(raw_struct, 4))"]
    end

    subgraph R5["5. GRANULAR EVIDENCE PATH CONSTRUCTION"]
    P9 --> Q_EP1["GranularEvidencePathBuilder.build_evidence_paths_for_candidates()"]
    Q_EP1 --> Q_EP2["find_paths_between(graph, seed_id, target_id, max_depth=4)"]
    Q_EP2 --> Q_EP3["Assemble GranularEvidenceHop sequence with line numbers & files"]
    Q_EP3 --> Q_EP4["Create GranularEvidencePath:<br/>- full_path_str: 'FileA:FuncA -> [CALLS] -> FileB:FuncB'<br/>- confidence: 1.0 - 0.15 * (hops - 1)"]
    Q_EP4 --> Q_EP5["Attach primary path to candidate.metadata['relationship_path']<br/>and alternative_paths"]
end

    subgraph R6["6. SEMANTIC-STRUCTURAL ADAPTIVE FUSION (SSAF)"]
        Q_EP5 --> S1["SemanticStructuralAdaptiveFusion.fuse_and_rank_candidates()<br/>conflict_threshold = 0.40, max_structural_weight = 0.15"]
        S1 --> S2["Compute Baseline ATOM Scores via MultiSignalRanker<br/>atom_map[candidate_id] = score_atom"]
        S2 --> S3["Extract Normalized Streams:<br/>sem_s = candidate semantic signals normalized [0, 1]<br/>struct_s = candidate DTP structural score [0, 1]"]
        S3 --> S4["Determine query structural bias: [-1.0 (semantic) to +1.0 (structural)]"]
        S4 --> S5["Compute adaptive beta in [0.15, 0.85] (weight on semantic stream)"]
        S5 --> S6{"Conflict Detected?<br/>abs(sem_s - struct_s) >= 0.40"}
        S6 -- "Conflict & struct > sem & sem < 0.35" --> S7["struct_boost = 0.0 (Prevent hub leapfrogging)"]
        S6 -- "atom_score < 0.25" --> S7
        S6 -- "Normal / Valid Structural" --> S8["effective_weight = min(0.15, (1.0 - beta) * 0.30)<br/>struct_boost = struct_s * effective_weight"]
        S7 & S8 --> S9["fused_score = min(1.0, round(score_atom + struct_boost, 4))"]
        S9 --> S10["Sort candidates descending by fused_score<br/>(Use ATOM score as tie-breaker)"]
    end

    subgraph R7["7. FALLBACK BRANCH & OUTPUT"]
        M1 -. "Exception in Pipeline" .-> T1["Catch Exception & Log Error"]
        T1 --> T2["MultiSignalRanker.rank_candidates(candidates)<br/>is_fallback = True, fallback_reason = error_str"]
        T2 --> T3["Return Fallback Ranked Candidates to ContextEngine"]
        S10 --> T4["Return SSAF Ranked Candidates + GranularEvidencePaths<br/>to ContextAssembler"]
    end

    classDef pass fill:#e8f5e9,stroke:#2e7d32,stroke-width:1px,color:#1b5e20;
    classDef warn fill:#fff3e0,stroke:#e65100,stroke-width:1px,color:#bf360c;
    classDef error fill:#ffebee,stroke:#c62828,stroke-width:1px,color:#b71c1c;
    class L4,L8,L15,T4 pass;
    class L10,L12,L14,S7 warn;
    class T1,T2,T3 error;
```

---

## 5. Flowchart 4: Complete API-to-LLM Request-Response Pipeline

This diagram traces the full lifecycle of an HTTP request submitted to the `/api/v1/projects/{project_id}/ask` endpoint, showing routing, retrieval, assembly, budget enforcement, evidence verification, and grounded response synthesis.

```mermaid
flowchart TD
    subgraph P1["1. API LAYER & AUTHENTICATION"]
        U1["Developer Client (HTTP POST)"] --> U2["Endpoint: /api/v1/projects/{project_id}/ask<br/>Payload: GroundedAskRequest(question, thinking_tier, enable_structure_aware_star_rag)"]
        U2 --> U3["Auth Dependency: get_current_user()<br/>Verify Bearer JWT Token -> User"]
        U3 --> U4["DB Dependency: get_db() -> AsyncSession"]
        U4 --> U5["ProjectService.resolve_project_id(db, project_id)"]
        U5 --> U6["IntelligenceService.ask_question()"]
        U6 --> U7["Verify Organization Membership & Project Access"]
        U7 --> U8["Fetch Active Snapshot (SnapshotStatus.COMPLETED)"]
        U8 --> U9["Resolve / Create Conversation & Store User Message"]
        U9 --> U10["Retrieve prior 6 messages for conversation history"]
    end

    subgraph P2["2. PROJECT CONTEXT ENGINE ORCHESTRATION"]
        U10 --> V1["ProjectContextEngine.investigate()<br/>Pass session, snapshot_id, question, conversation_history"]
        V1 --> V2["Step 1: analyze_query_async(question) -> AnalyzedQuery"]
        V2 --> V3["Step 1c: generate_code_embedding() -> 1536-dim vector"]
        V3 --> V4["Step 2: MultiSignalRetriever.retrieve_candidates()<br/>Lexical + Trigram + Vector (pgvector)"]
        V4 --> V5["Step 3: RelationshipExpander.expand_candidates()<br/>BFS graph traversal (depth 1 to 2)"]
    end

    subgraph P3["3. SELECTIVE ROUTING & EXECUTION BRANCH"]
        V5 --> W1{"StarRagSelectiveRouter.should_route_to_star_rag()<br/>flag_enabled = STRUCTURE_AWARE_STAR_RAG_ENABLED"}
        
        W1 -- "Route to STAR-RAG (True)" --> W2["StructureAwareStarRagService.run_pipeline_async()<br/>Graph Retrieval -> SNR -> DTP -> SSAF -> EvidencePaths"]
        W2 --> W3{"STAR-RAG Pipeline Succeeded?"}
        W3 -- "Yes" --> W4["ranked = SSAF Ranked Candidates<br/>struct_evidence_paths = star_struct_res.evidence_paths"]
        W3 -- "No (Exception)" --> W5["Fallback to MultiSignalRanker.rank_candidates()<br/>struct_evidence_paths = []"]
        
        W1 -- "Route to ATOM (False)" --> W6["MultiSignalRanker.rank_candidates(expanded_candidates)<br/>ranked = ATOM Ranked Candidates<br/>struct_evidence_paths = []"]
    end

    subgraph P4["4. CONTEXT ASSEMBLY & BUDGETING"]
        W4 & W5 & W6 --> X1["ContextAssembler.assemble_context(<br/>ranked_candidates = ranked,<br/>evidence_paths = struct_evidence_paths,<br/>max_tokens = 6000)"]
        
        X1 --> X2["1. Format STAR-RAG Evidence Paths (<= 25% budget / 2500 chars)<br/>Section: '## STRUCTURE-AWARE STAR-RAG EVIDENCE PATHS'"]
        X1 --> X3["2. Format Top Code Chunks (Budget remainder, min 3 candidates)<br/>Section: '## REPOSITORY CODE EVIDENCE'"]
        X1 --> X4["3. Build Structured evidence_items (type: file, symbol, chunk, evidence_path)"]
        
        X2 & X3 & X4 --> X5["Step 5b: KnowledgeRetriever.retrieve_project_knowledge()<br/>Retrieve ADRs, customer constraints, synced GitHub issues"]
        X5 --> X6["Step 5c: RepositorySkeletonBuilder.build_skeleton()<br/>(Injected for architectural queries or < 5 candidates)"]
        X6 --> X7["Merge prompt_context & evidence_items"]
    end

    subgraph P5["5. EVIDENCE GATE & ABSTENTION CHECK"]
        X7 --> Y1["Check Explicit Unmatched Issue/PR References (#123)"]
        Y1 --> Y2{"Missing explicit reference and no code grounding?"}
        Y2 -- "Yes" --> Y3["Early Abstention:<br/>Return GroundedAnswer('### Insufficient Evidence...')<br/>confidence='LOW', synthesis_gated=True"]
        
        Y2 -- "No" --> Y4["should_abstain_due_to_insufficient_evidence()<br/>Check max relevance >= 0.20"]
        Y4 --> Y5{"max_relevance < 0.20 & no customer/integration knowledge?"}
        Y5 -- "Yes" --> Y6["Low-Confidence Abstention:<br/>Return format_insufficient_evidence_response()"]
        Y5 -- "No" --> Y7["Pass to LLM Provider for Synthesis"]
    end

    subgraph P6["6. LLM SYNTHESIS & RESPONSE GENERATION"]
        Y7 --> Z1["LLMProvider.generate_grounded_answer()<br/>Factory: Settings.LLM_PROVIDER ('groq', 'claude', 'offline')"]
        Z1 --> Z2{"Provider Selection"}
        Z2 -- "'groq' (Default)" --> Z3["GroqLLMProvider (llama-3.1-8b-instant)<br/>System Prompt: Strict Evidence Grounding"]
        Z2 -- "'claude'" --> Z4["ClaudeLLMProvider (claude-3-5-sonnet-20241022)"]
        Z2 -- "'offline'" --> Z5["Deterministic Grounded Synthesizer"]
        
        Z3 & Z4 & Z5 --> Z6["GroundedAnswer(content, evidence, related_entities, confidence)"]
        Z6 --> Z7["Attach debug_signals (routing decision, retrieval scores, diagnostics)"]
        Z7 --> Z8["Persist Assistant Message in PostgreSQL"]
        Z8 --> Z9["Return GroundedAnswerResponse to Client"]
    end

    classDef pass fill:#e8f5e9,stroke:#2e7d32,stroke-width:1px,color:#1b5e20;
    classDef warn fill:#fff3e0,stroke:#e65100,stroke-width:1px,color:#bf360c;
    classDef error fill:#ffebee,stroke:#c62828,stroke-width:1px,color:#b71c1c;
    class U2,U6,V1,W4,W6,X7,Z6,Z9 pass;
    class W2,Y7 warn;
    class Y3,Y6,W5 error;
```

---

## 6. Component Integration Matrix

| Component | Responsibility | Actual Runtime Integration | Output Consumed By | Status |
|---|---|---|---|---|
| **MultiSignalRetriever** | Queries PostgreSQL for lexical, prefix, definition regex, and `pgvector` dense cosine matches across files, symbols, chunks, and dependencies. | Invoked unconditionally in `ProjectContextEngine.investigate` (lines 66–72). | `RelationshipExpander` as `raw_candidates`. | **PASS** |
| **RelationshipExpander** | Executes 2-hop BFS graph expansion across `CodeSymbol` definitions, outbound imports (`CALLEE`), inbound callers (`CALLER`), and chunks. | Invoked unconditionally in `ProjectContextEngine.investigate` (lines 75–80). | `StarRagSelectiveRouter` & ranking engine as `expanded_candidates`. | **PASS** |
| **MultiSignalRanker** | Deduplicates overlapping candidates, resolves temporal supersession, scores candidates across weighted signals, demotes test files, and normalizes scores. | Invoked unconditionally when STAR-RAG is bypassed, and as the baseline ranking stream inside SSAF. | `ContextAssembler` as `ranked`. | **PASS** |
| **ContextAssembler** | Formats code snippets, enforces the 6000-token budget, budgets and injects STAR-RAG evidence paths (<=25%), and structures `evidence_items`. | Invoked unconditionally in `ProjectContextEngine.investigate` (lines 347–351). | `LLMProvider` as `prompt_context` and `all_evidence_items`. | **PASS** |
| **CodeGraphExtractor** | Parses AST call graphs and queries PostgreSQL (`RepositoryFile`, `CodeSymbol`, `CodeDependency`) to build in-memory `FunctionGraph`. | Precomputes graph during ingestion (`IngestionService`, line 517); query-time fallback on cache miss. | `CodeGraphCache` & `StructureAwareStarRagService`. | **PASS** |
| **CodeGraphCache** | Provides two-tier (In-Memory + Redis) caching of `FunctionGraph` with 7-day TTL and circuit breaker. | Precomputed at ingestion; checked query-time in `StructureAwareStarRagService.run_pipeline_async` (line 86). | `StructureAwareStarRagService`. | **PASS** |
| **SemanticNoiseRouter (SNR)** | Evaluates question-conditioned edge gate $\alpha_{ij} = \sigma(\text{logit}/\tau)$ and suppresses edges with relevance $< 0.30$. | Invoked in `StructureAwareStarRagService` (lines 140–147) when `STRUCTURE_AWARE_SNR_ENABLED=True`. | `FunctionGraph.edges` & `DecoupledTopologicalPropagator`. | **PASS** |
| **DecoupledTopologicalPropagator (DTP)** | Computes in/out-degree features, multi-order transition reachability ($k \le 3$), and in-degree Hub Attenuation ($\kappa=0.75$). | Invoked in `StructureAwareStarRagService` (lines 163–177) when `STRUCTURE_AWARE_DTP_ENABLED=True`. | `candidate.signals['dtp_structural']` and SSAF. | **PASS** |
| **GranularEvidencePathBuilder** | Discovers cycle-safe directed paths from seeds to candidates; builds validated provenance chains with file and line references. | Invoked in `StructureAwareStarRagService` (lines 180–185). | `star_struct_res.evidence_paths` -> `ContextAssembler`. | **PASS** |
| **SemanticStructuralAdaptiveFusion (SSAF)** | Adaptively fuses ATOM baseline scores and DTP structural scores via dynamic parameter $\beta_c \in [0.15, 0.85]$ with conflict dampening. | Invoked in `StructureAwareStarRagService` (lines 193–201) when `STRUCTURE_AWARE_SSAF_ENABLED=True`. | `StructureAwareStarRagService` return tuple as `ranked_candidates`. | **PASS** |
| **StarRagSelectiveRouter** | Classifies query intent against `STRUCTURAL_KEYWORDS`, exact symbols/paths, and entity counts to route between ATOM and STAR-RAG. | Evaluated unconditionally in `ProjectContextEngine.investigate` (lines 210–216). | `ProjectContextEngine` conditional execution branch. | **PASS** |
| **ProjectContextEngine** | Master context orchestration engine executing retrieval, routing, ranking, knowledge injection, abstention checks, and LLM call. | Instantiated and called by `IntelligenceService.ask_question` (line 216). | `IntelligenceService` as `GroundedAnswer`. | **PASS** |

---

## 7. Technical References & Configuration Parameters

### 7.1 Component Source Mapping

| Component Class | Source File | Line Range | Primary Input | Primary Output | Call Type |
|---|---|---|---|---|---|
| `MultiSignalRetriever` | `apps/api/src/services/context_engine/retriever.py` | 147–606 | `session`, `snapshot_id`, `analyzed_query`, `query_embedding` | `list[RetrievedCandidate]` | Unconditional |
| `RelationshipExpander` | `apps/api/src/services/context_engine/graph_expander.py` | 17–477 | `session`, `snapshot_id`, `seed_candidates`, `max_depth=2` | `list[RetrievedCandidate]` | Unconditional |
| `MultiSignalRanker` | `apps/api/src/services/context_engine/ranker.py` | 15–343 | `candidates`, `analyzed_query`, `noise_threshold=0.20` | `list[RankedCandidate]` | Conditional / Baseline |
| `StarRagSelectiveRouter` | `apps/api/src/services/context_engine/star_rag_structure/selective_router.py` | 76–174 | `query_text`, `analyzed_query`, `candidates`, `flag_enabled` | `tuple[bool, str]` | Unconditional |
| `StructureAwareStarRagService` | `apps/api/src/services/context_engine/star_rag_structure/service.py` | 47–247 | `candidates`, `query_text`, `analyzed_query`, `session`, `snapshot_id` | `tuple[list[RankedCandidate], StructureAwareStarRagResult]` | Conditional |
| `CodeGraphExtractor` | `apps/api/src/services/context_engine/star_rag_structure/graph_extractor.py` | 246–386 | `session`, `snapshot_id`, `file_ids`, `max_files=50` | `FunctionGraph` | Conditional / Ingestion |
| `CodeGraphCache` | `apps/api/src/services/context_engine/star_rag_structure/cache.py` | 36–235 | `snapshot_id`, `commit_sha`, `session` | `FunctionGraph \| None` | Conditional |
| `SemanticNoiseRouter` | `apps/api/src/services/context_engine/star_rag_structure/snr_router.py` | 27–212 | `edges`, `nodes`, `query_text`, `query_embedding`, `seed_node_ids` | `tuple[list[FunctionGraphEdge], list[SNREdgeDecision]]` | Conditional in STAR-RAG |
| `DecoupledTopologicalPropagator` | `apps/api/src/services/context_engine/star_rag_structure/dtp_propagator.py` | 22–192 | `candidates`, `graph`, `seed_node_ids` | `list[RetrievedCandidate]` | Conditional in STAR-RAG |
| `GranularEvidencePathBuilder` | `apps/api/src/services/context_engine/star_rag_structure/evidence_paths.py` | 22–186 | `candidates`, `graph`, `seed_node_ids` | `list[GranularEvidencePath]` | Conditional in STAR-RAG |
| `SemanticStructuralAdaptiveFusion` | `apps/api/src/services/context_engine/star_rag_structure/ssaf_fusion.py` | 19–257 | `candidates`, `query_text`, `analyzed_query` | `tuple[list[RankedCandidate], list[SSAFFusionResult]]` | Conditional in STAR-RAG |
| `ContextAssembler` | `apps/api/src/services/context_engine/assembler.py` | 32–535 | `ranked_candidates`, `max_tokens=6000`, `evidence_paths` | `AssembledContext` | Unconditional |
| `ProjectContextEngine` | `apps/api/src/services/context_engine/engine.py` | 21–552 | `session`, `snapshot_id`, `question`, `conversation_history` | `GroundedAnswer` | Unconditional |
| `IntelligenceService` | `apps/api/src/services/intelligence_service.py` | 141–260 | `session`, `user_id`, `project_id`, `question`, `payload` | `GroundedAnswerResponse` | Unconditional |

### 7.2 Configuration Settings & Default Parameters

From `apps/api/src/config/settings.py` and `star_rag_structure/config.py`:

```python
# Master Safety Flags
STRUCTURE_AWARE_STAR_RAG_ENABLED: bool = False  # Default commits strictly use ATOM
STRUCTURE_AWARE_SNR_ENABLED: bool = True        # Semantic Noise Routing
STRUCTURE_AWARE_DTP_ENABLED: bool = True        # Decoupled Topological Propagation
STRUCTURE_AWARE_SSAF_ENABLED: bool = True       # Semantic-Structural Adaptive Fusion
STRUCTURE_AWARE_GRAPH_CACHE_ENABLED: bool = True # Two-tier Memory + Redis cache

# SNR Edge Gating Parameters
STRUCTURE_AWARE_SNR_THRESHOLD: float = 0.30     # Relevance threshold to retain edge
SNR_SEMANTIC_WEIGHT: float = 0.70               # Weight on gate alpha vs. direct similarity
SNR_TEMPERATURE: float = 1.0                    # Sigmoid temperature parameter

# DTP Topological Parameters
STRUCTURE_AWARE_DTP_MAX_DEPTH: int = 3          # Maximum propagation hops (k <= 3)
STRUCTURE_AWARE_DTP_DECAY: float = 0.75         # Hop decay factor: 0.75^(k-1)
STRUCTURE_AWARE_DTP_HUB_ATTENUATION: bool = True# Attenuate high in-degree sinks
STRUCTURE_AWARE_DTP_KAPPA: float = 0.75         # Logarithmic attenuation factor kappa

# SSAF Adaptive Fusion Parameters
STRUCTURE_AWARE_SSAF_CONFLICT_THRESHOLD: float = 0.40 # Trigger conflict dampening
STRUCTURE_AWARE_SSAF_STRUCTURAL_WEIGHT: float = 0.15  # Max structural score boost
SSAF_DEFAULT_BETA: float = 0.55                 # Prior weighting on semantic stream
SSAF_BETA_BOUNDS: tuple[float, float] = (0.15, 0.85)  # Enforce non-zero dual-stream

# Context & Retrieval Budget
CONTEXT_BUDGET_TOKENS: int = 6000               # Total token budget (~24,000 chars)
MAX_PATH_DEPTH: int = 4                         # Maximum depth for evidence paths
MAX_PATHS_PER_CANDIDATE: int = 3                # Max alternative paths per candidate
MIN_GROUNDED_SYNTHESIS_THRESHOLD: float = 0.20  # Minimum relevance score to prevent abstention
```

---

## 8. Final Integration Assessment

### 1. Is ATOM fully integrated?
**YES (PASS).**  
ATOM is the authoritative, production-active foundation of Unotusk. Repository files, symbols, chunks, and dependencies are parsed by Tree-sitter and persisted in PostgreSQL. Ingestion extracts atomic git changes via `CodeAtomDecomposer` and generates 1536-dimensional embeddings. The query runtime executes `MultiSignalRetriever`, expands candidates via 2-hop BFS with `RelationshipExpander`, ranks them using `MultiSignalRanker`, and budgets context in `ContextAssembler`.

### 2. Is STAR-RAG fully integrated?
**YES (PASS).**  
Structure-Aware STAR-RAG is fully integrated into the codebase under `apps/api/src/services/context_engine/star_rag_structure/`. It integrates AST call-graph extraction, multi-tier Redis/Memory caching, SNR edge filtering, DTP multi-order propagation with Hub Attenuation ($\kappa=0.75$), SSAF adaptive fusion, and granular evidence path generation. Ingestion proactively calls `CodeGraphCache.precompute_for_snapshot()`. Query-time execution is fully wired into `ProjectContextEngine.investigate()`.

### 3. Does selective routing work?
**YES (PASS).**  
`StarRagSelectiveRouter` enforces a two-tier evaluation policy:
1. **Safety Gating:** If `STRUCTURE_AWARE_STAR_RAG_ENABLED=False` and no per-request override is provided, STAR-RAG execution is completely bypassed (`reason: 'feature_flag_disabled'`).
2. **Intent Classification:** When enabled, queries <= 8 words targeting exact symbols or paths are served directly by ATOM (`direct_symbol_lookup_atom` / `direct_path_lookup_atom`). Inquiries with structural keywords (`trace`, `flow`, `calls`, `dependencies`, `pipeline`, etc.), >=2 symbol entities, or architectural concept candidates invoke STAR-RAG.

### 4. Do STAR-RAG results reach ContextAssembler?
**YES (PASS).**  
When STAR-RAG executes, `ProjectContextEngine.investigate()` captures the return tuple `ranked, star_struct_res = await StructureAwareStarRagService.run_pipeline_async(...)`. The fused candidate ordering replaces the baseline `ranked` list, and `star_struct_res.evidence_paths` is assigned to `struct_evidence_paths`. This list is passed directly to `ContextAssembler.assemble_context(ranked_candidates=ranked, evidence_paths=struct_evidence_paths)`. The assembler formats these paths into markdown under `## STRUCTURE-AWARE STAR-RAG EVIDENCE PATHS` and includes them as `type: "evidence_path"` in `evidence_items`.

### 5. Does the final LLM receive the correct evidence?
**YES (PASS).**  
`ContextAssembler.assemble_context()` packages code snippets, provenance headers, and STAR-RAG evidence paths into `AssembledContext.prompt_context` and `AssembledContext.evidence_items`. In `ProjectContextEngine.investigate()`, this context is combined with customer knowledge and injected repository skeletons, checked against the low-confidence synthesis gate (max relevance $\ge 0.20$), and delivered directly to `llm_provider.generate_grounded_answer(question, project_context, evidence_items, ...)`. Citations and line numbers are attached to the API response.

### 6. What components are disconnected or partially integrated?
- **Separate Temporal STAR-RAG:** The separate module in `apps/api/src/services/context_engine/star_rag.py` (arXiv:2510.16715, Apriori rule-mining and MDL compression) is gated by `STAR_RAG_ENABLED=False` and operates on temporal commit events. It is deliberately distinct from Structure-Aware STAR-RAG and does not interact with it.
- **Dynamic File Windowing:** Query-time dynamic graph extraction (`CodeGraphExtractor.build_graph_for_snapshot`) limits on-demand database extraction to 50 files if a cache miss occurs, whereas ingestion precomputes up to 500 files into Redis.

### 7. What remains unverified?
- **Live Production Voyage API:** Live network roundtrips to Voyage AI (`VOYAGE_API_KEY`) depend on external cloud credentials; offline and test environments utilize `DevelopmentCodeEmbeddingBackend` (deterministic synthesizer, 1536 dim), which is verified by the unit test suite.
- **Live Remote Git Cloning:** Cloning private enterprise repositories relies on a valid GitHub token decrypted via `SecurityVault`; local directory ingestion (`override_local_dir`) is verified in integration tests.
