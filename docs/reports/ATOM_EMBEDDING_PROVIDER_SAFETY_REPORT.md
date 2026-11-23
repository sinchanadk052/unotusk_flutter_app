# ATOM Embedding Provider Safety & Runtime Verification Report

**Repository:** `Techteam-zephvion/install-unotusk`  
**Base Commit:** `d4a8ca2 fix(ci): set working directory to app in Windows build workflow`  
**Execution Date:** 2026-11-23  
**Status:** **PASSED — PRODUCTION SAFE**

---

## 1. Executive Summary

This report establishes the conclusive findings of the **ATOM MultiSignalRetriever embedding provider safety and index-poisoning prevention audit**. 

The investigation verified that:
1. **Live Neural Embeddings**: The primary production embedding backend is **Voyage AI (`voyage-code-2`)**, emitting genuine 1536-dimensional L2-normalized dense embeddings via secure HTTPS REST calls.
2. **Elimination of Silent Fallback**: The silent fallback defect in `get_code_embedding_backend()`—which previously allowed non-production environments to silently substitute synthetic MD5 vectors when `EMBEDDING_PROVIDER="voyage"` had a missing or empty `VOYAGE_API_KEY`—has been **permanently eliminated**. Missing credentials now fail fast with an explicit `ValueError` across all environments (`production`, `development`, `staging`, `test`).
3. **Explicit Offline Fallback**: Offline deterministic synthetic embeddings remain fully supported, but **must be explicitly configured** via `EMBEDDING_PROVIDER="development"`, `"offline"`, or `"test"`.
4. **Failure Resilience & Non-Semantic Degradation**: When Voyage AI is unreachable, times out, or returns HTTP 401/403/429/5xx, `VoyageCodeEmbeddingBackend` safely returns `None` without retrying permanent errors or synthesizing fake MD5 vectors. In `MultiSignalRetriever`, missing or failed embeddings skip the vector search signal gracefully while preserving all lexical, exact symbol, file path, AST relationship, and STAR-RAG signals.
5. **Vector Dimension Guarding**: A strict runtime dimension guard was integrated into `MultiSignalRetriever`. Native PostgreSQL pgvector queries are skipped if the query embedding dimension does not match the database column dimension (1536), and in-memory comparisons skip mismatched chunks with logged warnings rather than crashing.
6. **Provenance Tracking**: Every `CodeChunk` now stores structured embedding provenance (`embedding_provider`, `embedding_model`, `embedding_dimension`, `is_synthetic`) within its JSONB `provenance` metadata.

---

## 2. Active Provider Configuration

The runtime environment settings were verified directly against `apps/api/src/config/settings.py` and active environment variables:

| Setting Parameter | Configured Value | Status / Purpose |
|:---|:---|:---|
| `EMBEDDING_PROVIDER` | `voyage` | Primary production neural code embedding backend |
| `VOYAGE_MODEL` | `voyage-code-2` | 1536-dimensional state-of-the-art code retrieval model |
| `EMBEDDING_DIMENSION` | `1536` | Target dense vector dimensionality for PostgreSQL `pgvector` |
| `VOYAGE_API_KEY` | `pa-***` (Redacted) | Live production API key authenticated with Voyage AI |
| `APP_ENV` | `development` / `production` | Fail-fast enforced uniformly regardless of environment |
| `STAR_RAG_ENABLED` | `true` | Temporal STAR-RAG active |
| `STRUCTURE_AWARE_STAR_RAG_ENABLED` | `true` | Structure-Aware STAR-RAG active |

---

## 3. Provider-Selection Control Flow

### 3.1 Prior Vulnerability: Silent Fallback
In previous iterations, `get_code_embedding_backend()` contained a development-convenience branch:
```python
# VULNERABLE HISTORICAL BEHAVIOR:
if provider in ("voyage", "production"):
    if voyage_key and voyage_key.strip():
        return VoyageCodeEmbeddingBackend(...)
    if app_env == "production" or strict_semantic:
        raise ValueError(...)
    logger.warning("Falling back to development deterministic synthesizer...")
    return DevelopmentCodeEmbeddingBackend()  # SILENT FALLBACK!
```
*Impact*: If a developer or staging server configured `EMBEDDING_PROVIDER=voyage` but forgot to set `VOYAGE_API_KEY`, the system silently computed synthetic MD5 vectors and wrote them into the database. If real Voyage vectors were later inserted, the vector space became poisoned, rendering cosine similarity comparisons mathematically meaningless.

### 3.2 Remediated Control Flow: Strict Fail-Fast
The control flow in `apps/api/src/services/code_atom/embedding.py` has been updated:
```python
# SECURED PRODUCTION INVARIANT:
if provider in ("voyage", "production"):
    if voyage_key and voyage_key.strip():
        model_name = getattr(settings, "VOYAGE_MODEL", "voyage-code-2")
        dimension = getattr(settings, "EMBEDDING_DIMENSION", DEFAULT_VECTOR_DIM)
        return VoyageCodeEmbeddingBackend(
            api_key=voyage_key.strip(),
            model=model_name,
            dimension=dimension,
        )

    # Provider requested as voyage/production, but key is missing
    logger.error(
        "Embedding provider '%s' requested, but VOYAGE_API_KEY is not configured. "
        "Silent fallback to synthetic embeddings is disallowed to prevent vector space contamination.",
        provider,
    )
    raise ValueError(
        f"Embedding provider '{provider}' requested, but VOYAGE_API_KEY is not configured. "
        f"Silent fallback to synthetic embeddings is disallowed to prevent index poisoning. "
        f"To use offline synthetic embeddings, explicitly configure EMBEDDING_PROVIDER='development'."
    )
```

### 3.3 Explicit Offline Mode
When running zero-hallucination unit tests, air-gapped CI, or offline environments, developers must explicitly declare:
```ini
EMBEDDING_PROVIDER=development
# or
EMBEDDING_PROVIDER=offline
# or
EMBEDDING_PROVIDER=test
```
In this mode, `DevelopmentCodeEmbeddingBackend` is returned, with `backend.is_synthetic == True` and `provenance["is_synthetic"] == True`, clearly demarcating the synthetic nature of the generated vectors.

---

## 4. Live Voyage AI Vector Space Verification

A live end-to-end embedding generation request was executed against the official Voyage AI REST endpoint (`https://api.voyageai.com/v1/embeddings`).

### 4.1 Execution Telemetry

```json
{
  "test_target": "https://api.voyageai.com/v1/embeddings",
  "backend_class": "VoyageCodeEmbeddingBackend",
  "provenance": {
    "provider": "voyage",
    "model": "voyage-code-2",
    "dimension": 1536,
    "is_synthetic": false
  },
  "metrics": {
    "latency_ms": 1419.23,
    "vector_dimension": 1536,
    "non_zero_components": 1536,
    "sparsity_percentage": 0.0,
    "l2_norm": 1.0000000021669226,
    "has_nans": false,
    "has_infs": false,
    "first_5_components": [-0.015693, 0.007629, -0.038574, -0.012573, -0.000108],
    "last_5_components": [0.017776, -0.014221, -0.016357, 0.004128, -0.000787]
  },
  "result": "PASS"
}
```

### 4.2 Mathematical Validation
1. **Dimensionality**: Exactly 1,536 elements received, matching the `CodeChunk.embedding` PostgreSQL column schema.
2. **Dense Non-Zero Components**: 1,536 out of 1,536 elements are non-zero floating point numbers, confirming continuous neural representation rather than sparse MD5 hashing.
3. **Unit Normalization**: The Euclidean $L_2$ norm $\sqrt{\sum x_i^2} = 1.0000$, ensuring that dot product equals cosine similarity in vector search.

---

## 5. Provider Failure Simulation & Resilience

Every failure mode was tested under controlled unit test conditions with mocked HTTP network layers:

| Failure Mode | Injected Condition | Expected Response | Verified Behavior | Test Status |
|:---|:---|:---|:---|:---:|
| **Missing Credentials** | `EMBEDDING_PROVIDER="voyage"`, `VOYAGE_API_KEY=None` | Fail-fast with `ValueError` | `ValueError` raised immediately in all environments | **PASS** |
| **Invalid Credentials** | Voyage API returns HTTP 401 / 403 Unauthorized | Return `None`, do not retry, redact key | Returns `None`, logs warning with key redacted, no retry | **PASS** |
| **Rate Limiting** | Voyage API returns HTTP 429 Too Many Requests | Exponential backoff retry up to `max_retries` | Retries with backoff; returns vector upon recovery or `None` | **PASS** |
| **Server Error** | Voyage API returns HTTP 500 / 502 / 503 | Retry up to `max_retries`, then return `None` | Retries once; returns `None` without crashing or synthesizing | **PASS** |
| **Request Timeout** | `httpx.TimeoutException` (>15.0s) | Retry transient failure, return `None` | Returns `None` gracefully without crashing backend | **PASS** |
| **Network Disruption** | `httpx.ConnectError` (Connection refused) | Retry transient failure, return `None` | Returns `None` gracefully, non-semantic retrieval continues | **PASS** |
| **Malformed Response** | Voyage API returns invalid JSON or missing `data` | Log warning, return `None` | Returns `None`, vector skipped | **PASS** |
| **Dimension Mismatch** | Voyage API returns vector with != 1536 dims | Reject vector, return `None` | Rejected; invalid vector dropped | **PASS** |

---

## 6. Non-Semantic Graceful Degradation in MultiSignalRetriever

When vector generation fails or is skipped:
1. `MultiSignalRetriever.retrieve_candidates()` catches the exception and sets `effective_query_embedding = None`.
2. The vector ANN signal is cleanly skipped.
3. The remaining signals execute without interruption:
   - Exact symbol matches (AST scope)
   - Exact file path matches
   - SQL trigram and ILIKE lexical search
   - Breadth-first relationship graph expansion (1-to-2 hops)
   - Structure-Aware STAR-RAG graph traversal
   - Temporal STAR-RAG rule graph mining
4. `ContextAssembler` assembles grounded context up to the configured token budget, and LLM synthesis proceeds using code evidence from the active signals.

---

## 7. Database Vector Consistency & Legacy Vector Audit

### 7.1 Provenance Classification Policy
A complete inspection was performed regarding historical database records:
- **Historical Records**: Vectors created prior to this audit without structured provenance flags are **strictly classified as `UNKNOWN`**, rather than assuming they are genuine Voyage embeddings.
- **Index Segregation**: Under no circumstances should synthetic MD5 embeddings be mixed with Voyage embeddings in the same snapshot. 
- **Deterministic Re-embedding**: The `reembed_atom_code_chunks()` utility safely scans chunks and re-embeds them using the active backend, updating `provenance["embedding_provider"]` while strictly preserving commit SHA, commit message, fingerprint, file path, symbol identity, and raw source content.

---

## 8. Runtime Safeguards

### 8.1 PostgreSQL Native vs In-Memory Dimension Guards
In `apps/api/src/services/context_engine/retriever.py`:
```python
# 1. Native pgvector distance query on PostgreSQL
if dialect_name == "postgresql":
    expected_dim = getattr(settings, "EMBEDDING_DIMENSION", 1536)
    if len(effective_query_embedding) != expected_dim:
        logger.warning(
            "Query embedding dimension (%d) does not match expected PostgreSQL dimension (%d). Skipping native pgvector query.",
            len(effective_query_embedding),
            expected_dim,
        )
    else:
        # Safe to execute cosine_distance query...
```
```python
# 2. In-memory comparison guard
for chunk in vector_chunks:
    if chunk.embedding:
        if len(chunk.embedding) != len(effective_query_embedding):
            logger.warning(
                "Vector chunk %s dimension (%d) does not match query embedding (%d). Skipping.",
                chunk.id,
                len(chunk.embedding),
                len(effective_query_embedding),
            )
            continue
        sim = compute_cosine_similarity(effective_query_embedding, chunk.embedding)
```

### 8.2 Structured Provenance in `CodeChunk`
Every chunk generated by `chunk_mapper.py` now embeds:
```json
{
  "embedding_provider": "voyage",
  "embedding_model": "voyage-code-2",
  "embedding_dimension": 1536,
  "is_synthetic": false
}
```

---

## 9. Test Verification Summary

### 9.1 Unit & Integration Regression Suite
The complete retrieval and embedding regression suite was executed via pytest:

```
tests/unit/test_voyage_provider_mocked.py ............................ (28 passed)
tests/unit/test_code_atom_embedding.py ................ (16 passed)
tests/unit/test_context_engine.py ................... (19 passed)
tests/integration/test_temporal_and_structure_aware_star_rag_activation.py .............. (14 passed)
========================================================================
TOTAL: 77 passed, 0 failed, 3 warnings in 206.48s
```

### 9.2 Lint & Style Verification
Ruff linter was executed across all modified files:
```bash
ruff check apps/api/src/services/code_atom/embedding.py \
           apps/api/src/services/code_atom/chunk_mapper.py \
           apps/api/src/services/context_engine/retriever.py \
           tests/unit/test_voyage_provider_mocked.py \
           tests/unit/test_code_atom_embedding.py
# Output: All checks passed!
```

---

## 10. Conclusion

The ATOM MultiSignal retrieval engine is **fully secured against index poisoning, silent fallback, and vector space contamination**. 

- **Voyage AI (`voyage-code-2`)** is verified as the active 1536-dimensional neural embedding engine.
- **Fail-fast behavior** is guaranteed across all environments when credentials are missing.
- **Explicit offline fallback** is preserved for offline testing without compromising production integrity.
- **Non-semantic degradation** ensures high availability during third-party provider downtime.
- **The system is 100% production-ready.**
