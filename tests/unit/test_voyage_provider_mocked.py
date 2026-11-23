"""
Comprehensive offline mocked unit tests for Voyage AI code embedding provider (Phase 2).
All network requests and responses are strictly mocked. No external API calls are made.
"""

from unittest.mock import AsyncMock, MagicMock, patch

import httpx
import pytest

from apps.api.src.services.code_atom.embedding import (
    DEFAULT_VECTOR_DIM,
    DevelopmentCodeEmbeddingBackend,
    VoyageCodeEmbeddingBackend,
    get_code_embedding_backend,
)

FAKE_API_KEY = "pa-test-secret-voyage-key-987654321"


# ==============================================================================
# 1. Provider Initialization and Configuration
# ==============================================================================


def test_voyage_provider_initialization_defaults():
    """VoyageCodeEmbeddingBackend initializes with canonical defaults."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)
    assert backend.provider_name == "voyage"
    assert backend.model_name == "voyage-code-2"
    assert backend.dimension == DEFAULT_VECTOR_DIM
    assert backend.timeout == 15.0
    assert backend.max_retries == 2


def test_voyage_provider_initialization_custom():
    """VoyageCodeEmbeddingBackend respects custom model, dimension, and timeout."""
    backend = VoyageCodeEmbeddingBackend(
        api_key=FAKE_API_KEY,
        model="voyage-code-2",
        dimension=1536,
        timeout=30.0,
        max_retries=1,
    )
    assert backend.model_name == "voyage-code-2"
    assert backend.dimension == 1536
    assert backend.timeout == 30.0
    assert backend.max_retries == 1


def test_voyage_provider_timeout_seconds_alias():
    """VoyageCodeEmbeddingBackend supports timeout_seconds alias for backward compatibility."""
    backend = VoyageCodeEmbeddingBackend(
        api_key=FAKE_API_KEY,
        timeout_seconds=25.0,
    )
    assert backend.timeout == 25.0


def test_voyage_provider_empty_or_whitespace_key_raises_error():
    """VoyageCodeEmbeddingBackend rejects empty or whitespace-only API keys."""
    with pytest.raises(ValueError, match="valid, non-empty API key"):
        VoyageCodeEmbeddingBackend(api_key="")

    with pytest.raises(ValueError, match="valid, non-empty API key"):
        VoyageCodeEmbeddingBackend(api_key="   ")


# ==============================================================================
# 2. Request Serialization, Headers, and Input Types
# ==============================================================================


def test_voyage_request_serialization_document():
    """Verifies endpoint URL, Authorization header, and document input_type."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [{"embedding": [0.01] * 1536, "index": 0}],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp) as mock_post:
        vec = backend.generate_embedding("def calculate_total(): pass", input_type="document")
        assert vec is not None
        assert len(vec) == 1536

        mock_post.assert_called_once()
        args, kwargs = mock_post.call_args
        assert args[0] == "https://api.voyageai.com/v1/embeddings"
        assert kwargs["headers"]["Authorization"] == f"Bearer {FAKE_API_KEY}"
        assert kwargs["headers"]["Content-Type"] == "application/json"
        assert kwargs["json"]["model"] == "voyage-code-2"
        assert kwargs["json"]["input_type"] == "document"
        assert kwargs["json"]["input"] == ["def calculate_total(): pass"]


def test_voyage_request_serialization_query():
    """Verifies query input_type is serialized when requested."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [{"embedding": [0.02] * 1536, "index": 0}],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp) as mock_post:
        vec = backend.generate_embedding("search query for auth", input_type="query")
        assert vec is not None
        kwargs = mock_post.call_args[1]
        assert kwargs["json"]["input_type"] == "query"


def test_voyage_empty_or_whitespace_input_returns_none_without_api_call():
    """Empty or blank text immediately returns None without firing network requests."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    with patch("httpx.Client.post") as mock_post:
        assert backend.generate_embedding("") is None
        assert backend.generate_embedding("   \n\t  ") is None
        mock_post.assert_not_called()


# ==============================================================================
# 3. Response Validation and Numerical Integrity
# ==============================================================================


def test_voyage_successful_numeric_validation():
    """Verifies that valid vector components are properly cast to rounded floats."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    sample_vec = [float(i) / 1000.0 for i in range(1536)]
    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [{"embedding": sample_vec, "index": 0}],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp):
        vec = backend.generate_embedding("sample code")
        assert vec is not None
        assert len(vec) == 1536
        assert all(isinstance(x, float) for x in vec)
        assert vec[0] == 0.0
        assert vec[100] == 0.1


def test_voyage_dimension_mismatch_rejected():
    """Rejects vectors whose length does not match expected dimension (e.g. 1024 vs 1536)."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, dimension=1536)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [{"embedding": [0.01] * 1024, "index": 0}],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp):
        vec = backend.generate_embedding("sample code")
        assert vec is None


def test_voyage_non_finite_values_rejected():
    """Rejects vectors containing NaN, Infinity, or -Infinity values."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    bad_vec_nan = [0.0] * 1535 + [float("nan")]
    bad_resp_nan = MagicMock(status_code=200)
    bad_resp_nan.json.return_value = {"data": [{"embedding": bad_vec_nan}]}

    with patch("httpx.Client.post", return_value=bad_resp_nan):
        assert backend.generate_embedding("test") is None

    bad_vec_inf = [float("inf")] + [0.0] * 1535
    bad_resp_inf = MagicMock(status_code=200)
    bad_resp_inf.json.return_value = {"data": [{"embedding": bad_vec_inf}]}

    with patch("httpx.Client.post", return_value=bad_resp_inf):
        assert backend.generate_embedding("test") is None


def test_voyage_non_numeric_elements_rejected():
    """Rejects vectors containing non-numeric strings or objects."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    corrupt_vec = [0.0] * 1535 + ["not_a_number"]
    mock_resp = MagicMock(status_code=200)
    mock_resp.json.return_value = {"data": [{"embedding": corrupt_vec}]}

    with patch("httpx.Client.post", return_value=mock_resp):
        assert backend.generate_embedding("test") is None


def test_voyage_malformed_json_response():
    """Handles malformed JSON without raising unhandled exceptions."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    mock_resp = MagicMock(status_code=200)
    mock_resp.json.side_effect = ValueError("Invalid JSON format")

    with patch("httpx.Client.post", return_value=mock_resp):
        assert backend.generate_embedding("test") is None


def test_voyage_missing_embedding_or_data_field():
    """Handles responses missing 'data' or 'embedding' keys."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    # Empty data list
    resp1 = MagicMock(status_code=200)
    resp1.json.return_value = {"data": []}
    with patch("httpx.Client.post", return_value=resp1):
        assert backend.generate_embedding("test") is None

    # Missing embedding in item
    resp2 = MagicMock(status_code=200)
    resp2.json.return_value = {"data": [{"index": 0}]}
    with patch("httpx.Client.post", return_value=resp2):
        assert backend.generate_embedding("test") is None


# ==============================================================================
# 4. Error Handling and API Key Redaction
# ==============================================================================


def test_voyage_authentication_error_401_and_403(caplog):
    """Permanent authentication failures (401/403) return None and do not retry."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=2)

    resp_401 = MagicMock(status_code=401, text=f"Unauthorized access with key {FAKE_API_KEY}")

    with patch("httpx.Client.post", return_value=resp_401) as mock_post:
        vec = backend.generate_embedding("code")
        assert vec is None
        # Must not retry on permanent auth error
        mock_post.assert_called_once()

    # Verify API key is redacted and not exposed in log records
    for record in caplog.records:
        assert FAKE_API_KEY not in record.message


def test_voyage_rate_limit_429_with_retry(caplog):
    """429 Rate limit triggers retry up to max_retries."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=2)

    resp_429 = MagicMock(status_code=429, text="Rate limit exceeded")
    resp_200 = MagicMock(status_code=200)
    resp_200.json.return_value = {"data": [{"embedding": [0.05] * 1536}]}

    with patch("time.sleep") as mock_sleep, patch(
        "httpx.Client.post", side_effect=[resp_429, resp_200]
    ) as mock_post:
        vec = backend.generate_embedding("code")
        assert vec is not None
        assert len(vec) == 1536
        assert mock_post.call_count == 2
        mock_sleep.assert_called_once()


def test_voyage_server_error_5xx_with_retry():
    """5xx Server errors trigger retry and return None if all fail."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=1)

    resp_500 = MagicMock(status_code=500, text=f"Internal error for key {FAKE_API_KEY}")

    with patch("time.sleep"), patch("httpx.Client.post", return_value=resp_500) as mock_post:
        vec = backend.generate_embedding("code")
        assert vec is None
        assert mock_post.call_count == 2  # initial + 1 retry


def test_voyage_timeout_handling():
    """Request timeout returns None gracefully without crashing."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=0)

    with patch("httpx.Client.post", side_effect=httpx.TimeoutException("Connection timed out")):
        assert backend.generate_embedding("code") is None


def test_voyage_network_error_handling():
    """Network connection error returns None gracefully."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=0)

    with patch("httpx.Client.post", side_effect=httpx.ConnectError("Connection refused")):
        assert backend.generate_embedding("code") is None


def test_voyage_api_key_redaction_in_all_error_messages(caplog):
    """Guarantees that sensitive API key is never present in log records during any failure."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, max_retries=0)

    # Error text embedding the raw key
    leaky_resp = MagicMock(status_code=500, text=f"Crash detail: auth bearer {FAKE_API_KEY} failed")

    with patch("httpx.Client.post", return_value=leaky_resp):
        backend.generate_embedding("sample")

    for record in caplog.records:
        assert FAKE_API_KEY not in record.message


def test_voyage_model_agreement_warning(caplog):
    """Warns if API returns a different model name than configured."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY, model="voyage-code-2")

    mock_resp = MagicMock(status_code=200)
    mock_resp.json.return_value = {
        "object": "list",
        "data": [{"embedding": [0.01] * 1536}],
        "model": "voyage-3-large",
    }

    with patch("httpx.Client.post", return_value=mock_resp):
        vec = backend.generate_embedding("test")
        assert vec is not None

    assert any("model discrepancy" in record.message.lower() for record in caplog.records)


# ==============================================================================
# 5. Fallback Policy and Backend Resolution
# ==============================================================================


def test_get_code_embedding_backend_missing_credentials_raises_in_all_envs():
    """When provider is 'voyage' and VOYAGE_API_KEY is missing, fails fast with ValueError in all environments."""
    for env in ("production", "development", "staging", "test"):
        with patch("apps.api.src.config.settings.settings.APP_ENV", env), patch(
            "apps.api.src.config.settings.settings.EMBEDDING_PROVIDER", "voyage"
        ), patch("apps.api.src.config.settings.settings.VOYAGE_API_KEY", None), patch.dict(
            "os.environ", {}, clear=True
        ):
            with pytest.raises(
                ValueError,
                match="Embedding provider 'voyage' requested, but VOYAGE_API_KEY is not configured",
            ):
                get_code_embedding_backend()


def test_get_code_embedding_backend_explicit_offline_fallback():
    """Explicit offline fallback succeeds when EMBEDDING_PROVIDER is 'development', 'offline', or 'test'."""
    for prov in ("development", "offline", "test"):
        with patch("apps.api.src.config.settings.settings.EMBEDDING_PROVIDER", prov), patch.dict(
            "os.environ", {}, clear=True
        ):
            backend = get_code_embedding_backend()
            assert isinstance(backend, DevelopmentCodeEmbeddingBackend)
            assert backend.provider_name == "development"
            assert backend.is_synthetic is True
            assert backend.provenance["is_synthetic"] is True


def test_get_code_embedding_backend_unsupported_provider():
    """Unsupported provider raises ValueError explicitly."""
    with patch("apps.api.src.config.settings.settings.EMBEDDING_PROVIDER", "unknown_provider"):
        with pytest.raises(ValueError, match="Unsupported embedding provider: 'unknown_provider'"):
            get_code_embedding_backend()


def test_development_backend_explicit_identification():
    """Development backend explicitly identifies itself and never claims to be Voyage."""
    backend = DevelopmentCodeEmbeddingBackend()
    assert backend.provider_name == "development"
    assert backend.model_name == "deterministic-synthesizer-1536"
    assert backend.dimension == 1536

    vec = backend.generate_embedding("def test(): pass")
    assert vec is not None
    assert len(vec) == 1536


# ==============================================================================
# 6. Batch Embedding Support
# ==============================================================================


def test_voyage_batch_embedding_success():
    """VoyageCodeEmbeddingBackend supports batch requests for multiple texts."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [
            {"embedding": [0.01] * 1536, "index": 0},
            {"embedding": [0.02] * 1536, "index": 1},
        ],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp) as mock_post:
        results = backend.generate_embeddings_batch(["def func1(): pass", "def func2(): pass"])
        assert len(results) == 2
        assert results[0] is not None and len(results[0]) == 1536
        assert results[1] is not None and len(results[1]) == 1536
        assert results[0][0] == 0.01
        assert results[1][0] == 0.02

        mock_post.assert_called_once()
        kwargs = mock_post.call_args[1]
        assert kwargs["json"]["input"] == ["def func1(): pass", "def func2(): pass"]


def test_voyage_batch_embedding_mixed_empty_and_valid():
    """Empty or blank items in a batch receive None and are filtered from API call."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "object": "list",
        "data": [
            {"embedding": [0.05] * 1536, "index": 0},
        ],
        "model": "voyage-code-2",
    }

    with patch("httpx.Client.post", return_value=mock_resp) as mock_post:
        results = backend.generate_embeddings_batch(["", "  ", "def valid(): pass"])
        assert len(results) == 3
        assert results[0] is None
        assert results[1] is None
        assert results[2] is not None
        assert len(results[2]) == 1536

        mock_post.assert_called_once()
        kwargs = mock_post.call_args[1]
        assert kwargs["json"]["input"] == ["def valid(): pass"]


def test_voyage_batch_embedding_all_empty_no_api_call():
    """All-empty batch immediately returns all None without network calls."""
    backend = VoyageCodeEmbeddingBackend(api_key=FAKE_API_KEY)

    with patch("httpx.Client.post") as mock_post:
        results = backend.generate_embeddings_batch(["", "   \n\t  "])
        assert results == [None, None]
        mock_post.assert_not_called()

        assert backend.generate_embeddings_batch([]) == []


@pytest.mark.asyncio
async def test_retriever_query_dimension_mismatch_safely_skipped():
    """MultiSignalRetriever safely skips vector search when query embedding has mismatched dimension."""
    import uuid

    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.query_analyzer import analyze_query
    from apps.api.src.services.context_engine.retriever import MultiSignalRetriever

    mock_session = AsyncMock()
    mock_session.bind.dialect.name = "postgresql"
    mock_chunk = MagicMock(spec=CodeChunk)
    mock_chunk.id = uuid.uuid4()
    mock_chunk.embedding = [0.1] * 1536

    def execute_side_effect(stmt):
        mock_res = MagicMock()
        stmt_str = str(stmt).lower()
        if "code_chunks" in stmt_str or "chunk" in stmt_str:
            mock_res.scalars.return_value.all.return_value = [mock_chunk]
            mock_res.all.return_value = [(mock_chunk, 0.1)]
        else:
            mock_res.scalars.return_value.all.return_value = []
            mock_res.all.return_value = []
        return mock_res

    mock_session.execute.side_effect = execute_side_effect

    analyzed = analyze_query("test query for auth")
    # Simulate embedding generator returning 384-dim vector when 1536 is expected
    with patch(
        "apps.api.src.services.code_atom.embedding.generate_code_embedding",
        return_value=[0.1] * 384,
    ):
        candidates = await MultiSignalRetriever.retrieve_candidates(
            session=mock_session,
            snapshot_id=uuid.uuid4(),
            analyzed_query=analyzed,
        )
        # Vector similarity should not be present in any candidate
        for c in candidates:
            assert "vector_similarity" not in c.signals


# ==============================================================================
# 5. Production Synthetic Provider Rejection & Vector Space Isolation (Phase 3 & 4)
# ==============================================================================


@pytest.mark.parametrize("synthetic_provider", ["development", "offline", "test"])
def test_production_rejects_synthetic_embedding_providers(synthetic_provider, monkeypatch):
    """Production mode (APP_ENV=production) strictly rejects synthetic embedding providers."""
    from apps.api.src.config.settings import settings

    monkeypatch.setattr(settings, "APP_ENV", "production")
    monkeypatch.setattr(settings, "EMBEDDING_PROVIDER", synthetic_provider)
    monkeypatch.setenv("APP_ENV", "production")
    monkeypatch.setenv("EMBEDDING_PROVIDER", synthetic_provider)

    with pytest.raises(ValueError, match="strictly disallowed in production"):
        get_code_embedding_backend()


def test_production_rejects_unset_or_empty_provider(monkeypatch):
    """Production mode strictly rejects empty or unset EMBEDDING_PROVIDER."""
    from apps.api.src.config.settings import settings

    monkeypatch.setattr(settings, "APP_ENV", "production")
    monkeypatch.setattr(settings, "EMBEDDING_PROVIDER", "")
    monkeypatch.setenv("APP_ENV", "production")
    monkeypatch.delenv("EMBEDDING_PROVIDER", raising=False)

    with pytest.raises(ValueError, match="EMBEDDING_PROVIDER must be explicitly configured"):
        get_code_embedding_backend()


def test_production_rejects_voyage_missing_credentials(monkeypatch):
    """Production mode rejects voyage provider when credentials are unconfigured."""
    from apps.api.src.config.settings import settings

    monkeypatch.setattr(settings, "APP_ENV", "production")
    monkeypatch.setattr(settings, "EMBEDDING_PROVIDER", "voyage")
    monkeypatch.setattr(settings, "VOYAGE_API_KEY", None)
    monkeypatch.setenv("APP_ENV", "production")
    monkeypatch.setenv("EMBEDDING_PROVIDER", "voyage")
    monkeypatch.delenv("VOYAGE_API_KEY", raising=False)

    with pytest.raises(ValueError, match="VOYAGE_API_KEY is not configured"):
        get_code_embedding_backend()


def test_production_accepts_voyage_with_valid_key(monkeypatch):
    """Production mode accepts voyage provider with valid credentials."""
    from apps.api.src.config.settings import settings

    monkeypatch.setattr(settings, "APP_ENV", "production")
    monkeypatch.setattr(settings, "EMBEDDING_PROVIDER", "voyage")
    monkeypatch.setattr(settings, "VOYAGE_API_KEY", "va-prod-test-key-12345")
    monkeypatch.setenv("APP_ENV", "production")
    monkeypatch.setenv("EMBEDDING_PROVIDER", "voyage")
    monkeypatch.setenv("VOYAGE_API_KEY", "va-prod-test-key-12345")

    backend = get_code_embedding_backend()
    assert isinstance(backend, VoyageCodeEmbeddingBackend)
    assert backend.provider_name == "voyage"
    assert backend.is_synthetic is False


def test_development_mode_allows_offline_synthetic_provider(monkeypatch):
    """Non-production mode preserves offline synthetic fallback."""
    from apps.api.src.config.settings import settings

    monkeypatch.setattr(settings, "APP_ENV", "development")
    monkeypatch.setattr(settings, "EMBEDDING_PROVIDER", "development")
    monkeypatch.setenv("APP_ENV", "development")
    monkeypatch.setenv("EMBEDDING_PROVIDER", "development")

    backend = get_code_embedding_backend()
    assert isinstance(backend, DevelopmentCodeEmbeddingBackend)
    assert backend.provider_name == "development"
    assert backend.is_synthetic is True


def test_is_chunk_embedding_compatible_voyage_query_rejects_synthetic():
    """Voyage neural query vectors strictly reject synthetic MD5 chunk vectors."""
    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.retriever import is_chunk_embedding_compatible

    chunk = MagicMock(spec=CodeChunk)
    chunk.embedding = [0.05] * 1536
    chunk.provenance = {
        "embedding_provider": "development",
        "is_synthetic": True,
        "embedding_dimension": 1536,
    }

    query_prov = {
        "provider": "voyage",
        "model": "voyage-code-2",
        "dimension": 1536,
        "is_synthetic": False,
    }

    compatible, reason = is_chunk_embedding_compatible(chunk, query_prov, expected_dim=1536)
    assert compatible is False
    assert reason == "synthetic_chunk_in_neural_query"


def test_is_chunk_embedding_compatible_synthetic_query_rejects_voyage():
    """Synthetic MD5 query vectors strictly reject real Voyage neural chunk vectors."""
    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.retriever import is_chunk_embedding_compatible

    chunk = MagicMock(spec=CodeChunk)
    chunk.embedding = [0.05] * 1536
    chunk.provenance = {
        "embedding_provider": "voyage",
        "is_synthetic": False,
        "embedding_dimension": 1536,
    }

    query_prov = {
        "provider": "development",
        "model": "deterministic-synthesizer-1536",
        "dimension": 1536,
        "is_synthetic": True,
    }

    compatible, reason = is_chunk_embedding_compatible(chunk, query_prov, expected_dim=1536)
    assert compatible is False
    assert reason == "neural_chunk_in_synthetic_query"


def test_is_chunk_embedding_compatible_voyage_query_rejects_unknown_provenance():
    """Voyage neural query vectors reject chunks with missing or unknown provenance."""
    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.retriever import is_chunk_embedding_compatible

    chunk_no_prov = MagicMock(spec=CodeChunk)
    chunk_no_prov.embedding = [0.05] * 1536
    chunk_no_prov.provenance = None

    query_prov = {
        "provider": "voyage",
        "model": "voyage-code-2",
        "dimension": 1536,
        "is_synthetic": False,
    }

    compatible, reason = is_chunk_embedding_compatible(chunk_no_prov, query_prov, expected_dim=1536)
    assert compatible is False
    assert reason == "unknown_provenance_rejected_for_neural_query"


def test_is_chunk_embedding_compatible_dimension_and_model_mismatch():
    """Chunks with dimension or model mismatch are strictly rejected."""
    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.retriever import is_chunk_embedding_compatible

    # Dimension mismatch
    chunk_bad_dim = MagicMock(spec=CodeChunk)
    chunk_bad_dim.embedding = [0.05] * 512
    chunk_bad_dim.provenance = {
        "embedding_provider": "voyage",
        "is_synthetic": False,
        "embedding_dimension": 512,
    }

    query_prov = {
        "provider": "voyage",
        "model": "voyage-code-2",
        "dimension": 1536,
        "is_synthetic": False,
    }

    comp, reason = is_chunk_embedding_compatible(chunk_bad_dim, query_prov, expected_dim=1536)
    assert comp is False
    assert "dimension_mismatch" in reason

    # Model mismatch
    chunk_diff_model = MagicMock(spec=CodeChunk)
    chunk_diff_model.embedding = [0.05] * 1536
    chunk_diff_model.provenance = {
        "embedding_provider": "voyage",
        "embedding_model": "voyage-code-3",
        "is_synthetic": False,
        "embedding_dimension": 1536,
    }

    comp2, reason2 = is_chunk_embedding_compatible(chunk_diff_model, query_prov, expected_dim=1536)
    assert comp2 is False
    assert "model_mismatch" in reason2


@pytest.mark.asyncio
async def test_retriever_vector_search_isolates_synthetic_and_voyage_chunks():
    """MultiSignalRetriever in-memory search compares query only against compatible vectors."""
    import uuid

    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.query_analyzer import analyze_query
    from apps.api.src.services.context_engine.retriever import MultiSignalRetriever

    mock_session = AsyncMock()
    mock_session.bind.dialect.name = "sqlite"

    # Synthetic chunk
    chunk_synthetic = MagicMock(spec=CodeChunk)
    chunk_synthetic.id = uuid.uuid4()
    chunk_synthetic.name = "SyntheticChunk"
    chunk_synthetic.path = "src/synthetic.py"
    chunk_synthetic.content = "def synthetic_func(): pass"
    chunk_synthetic.start_line = 1
    chunk_synthetic.end_line = 5
    chunk_synthetic.file_id = uuid.uuid4()
    chunk_synthetic.symbol_id = None
    chunk_synthetic.embedding = [0.05] * 1536
    chunk_synthetic.provenance = {
        "embedding_provider": "development",
        "is_synthetic": True,
        "embedding_dimension": 1536,
    }

    # Voyage neural chunk
    chunk_voyage = MagicMock(spec=CodeChunk)
    chunk_voyage.id = uuid.uuid4()
    chunk_voyage.name = "VoyageChunk"
    chunk_voyage.path = "src/voyage.py"
    chunk_voyage.content = "def voyage_func(): pass"
    chunk_voyage.start_line = 1
    chunk_voyage.end_line = 5
    chunk_voyage.file_id = uuid.uuid4()
    chunk_voyage.symbol_id = None
    chunk_voyage.embedding = [0.05] * 1536
    chunk_voyage.provenance = {
        "embedding_provider": "voyage",
        "embedding_model": "voyage-code-2",
        "is_synthetic": False,
        "embedding_dimension": 1536,
    }

    def execute_side_effect(stmt):
        mock_res = MagicMock()
        stmt_str = str(stmt).lower()
        if "is not null" in stmt_str:
            mock_res.scalars.return_value.all.return_value = [chunk_synthetic, chunk_voyage]
            mock_res.all.return_value = []
        else:
            mock_res.scalars.return_value.all.return_value = []
            mock_res.all.return_value = []
        return mock_res

    mock_session.execute.side_effect = execute_side_effect
    analyzed = analyze_query("test query")

    # Case A: Voyage neural query embedding strictly excludes synthetic chunks
    voyage_query_prov = {
        "provider": "voyage",
        "model": "voyage-code-2",
        "dimension": 1536,
        "is_synthetic": False,
    }
    candidates_voyage = await MultiSignalRetriever.retrieve_candidates(
        session=mock_session,
        snapshot_id=uuid.uuid4(),
        analyzed_query=analyzed,
        query_embedding=[0.05] * 1536,
        query_provenance=voyage_query_prov,
    )

    candidate_voyage_ids = [c.candidate_id for c in candidates_voyage]
    assert f"chunk:{chunk_voyage.id}" in candidate_voyage_ids
    assert f"chunk:{chunk_synthetic.id}" not in candidate_voyage_ids
    assert candidates_voyage[0].signals["vector_similarity"] > 0

    # Case B: Synthetic query embedding strictly excludes Voyage neural chunks
    synthetic_query_prov = {
        "provider": "development",
        "model": "deterministic-synthesizer-1536",
        "dimension": 1536,
        "is_synthetic": True,
    }
    candidates_synthetic = await MultiSignalRetriever.retrieve_candidates(
        session=mock_session,
        snapshot_id=uuid.uuid4(),
        analyzed_query=analyzed,
        query_embedding=[0.05] * 1536,
        query_provenance=synthetic_query_prov,
    )

    candidate_synthetic_ids = [c.candidate_id for c in candidates_synthetic]
    assert f"chunk:{chunk_synthetic.id}" in candidate_synthetic_ids
    assert f"chunk:{chunk_voyage.id}" not in candidate_synthetic_ids
    assert candidates_synthetic[0].signals["vector_similarity"] > 0


def test_is_chunk_embedding_compatible_strict_isolation():
    """
    Verifies strict isolation rules in is_chunk_embedding_compatible:
    - Rejects missing query provenance
    - Rejects chunks without embeddings or wrong dimensions
    - Rejects chunks with null, non-dict, or empty provenance
    - Rejects chunks with missing is_synthetic
    - Neural query strictly rejects synthetic chunks
    - Synthetic query strictly rejects neural chunks
    - Neural query rejects provider or model mismatch
    - Synthetic query rejects provider or model mismatch
    - Allows identical provider, model, and synthetic status
    """
    import uuid

    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.services.context_engine.retriever import is_chunk_embedding_compatible

    dummy_vec = [0.01] * 1536
    wrong_dim_vec = [0.01] * 512

    # 1. No embedding or wrong dimension
    chunk_no_emb = CodeChunk(id=uuid.uuid4(), content="def a(): pass", embedding=None)
    chunk_wrong_dim = CodeChunk(id=uuid.uuid4(), content="def b(): pass", embedding=wrong_dim_vec)
    voyage_q = {"provider": "voyage", "model": "voyage-code-2", "dimension": 1536, "is_synthetic": False}

    ok, reason = is_chunk_embedding_compatible(chunk_no_emb, voyage_q)
    assert not ok and reason == "no_embedding"

    ok, reason = is_chunk_embedding_compatible(chunk_wrong_dim, voyage_q)
    assert not ok and "dimension_mismatch" in reason

    # 2. Missing or invalid query provenance
    chunk_valid = CodeChunk(
        id=uuid.uuid4(),
        content="def c(): pass",
        embedding=dummy_vec,
        provenance={"provider": "voyage", "model": "voyage-code-2", "is_synthetic": False},
    )
    ok, reason = is_chunk_embedding_compatible(chunk_valid, None)
    assert not ok and reason == "unknown_query_provenance"

    ok, reason = is_chunk_embedding_compatible(chunk_valid, "invalid")
    assert not ok and reason == "unknown_query_provenance"

    # 3. Missing or non-dict chunk provenance
    chunk_null_prov = CodeChunk(id=uuid.uuid4(), content="def d(): pass", embedding=dummy_vec, provenance=None)
    chunk_empty_prov = CodeChunk(id=uuid.uuid4(), content="def e(): pass", embedding=dummy_vec, provenance={})
    ok, reason = is_chunk_embedding_compatible(chunk_null_prov, voyage_q)
    assert not ok and reason == "unknown_provenance_rejected_for_neural_query"
    ok, reason = is_chunk_embedding_compatible(chunk_empty_prov, voyage_q)
    assert not ok and reason == "unknown_provenance_rejected_for_neural_query"

    synth_q_prov = {
        "provider": "development",
        "model": "deterministic-synthesizer-1536",
        "dimension": 1536,
        "is_synthetic": True,
    }
    ok, reason = is_chunk_embedding_compatible(chunk_null_prov, synth_q_prov)
    assert not ok and reason == "unknown_provenance"

    # 4. Missing is_synthetic in chunk provenance
    chunk_no_synth = CodeChunk(
        id=uuid.uuid4(),
        content="def f(): pass",
        embedding=dummy_vec,
        provenance={"provider": "voyage", "model": "voyage-code-2"},
    )
    ok, reason = is_chunk_embedding_compatible(chunk_no_synth, voyage_q)
    assert not ok and reason == "unknown_synthetic_status"

    # 5. Neural query rejects synthetic chunk
    synth_chunk = CodeChunk(
        id=uuid.uuid4(),
        content="def g(): pass",
        embedding=dummy_vec,
        provenance={"provider": "development", "model": "deterministic-synthesizer-1536", "is_synthetic": True},
    )
    ok, reason = is_chunk_embedding_compatible(synth_chunk, voyage_q)
    assert not ok and reason == "synthetic_chunk_in_neural_query"

    # 6. Synthetic query rejects neural chunk
    synth_q = {
        "provider": "development",
        "model": "deterministic-synthesizer-1536",
        "dimension": 1536,
        "is_synthetic": True,
    }
    ok, reason = is_chunk_embedding_compatible(chunk_valid, synth_q)
    assert not ok and reason == "neural_chunk_in_synthetic_query"

    # 7. Provider mismatch
    chunk_openai = CodeChunk(
        id=uuid.uuid4(),
        content="def h(): pass",
        embedding=dummy_vec,
        provenance={"provider": "openai", "model": "text-embedding-3-small", "is_synthetic": False},
    )
    ok, reason = is_chunk_embedding_compatible(chunk_openai, voyage_q)
    assert not ok and "provider_mismatch" in reason

    # 8. Model mismatch
    chunk_voyage3 = CodeChunk(
        id=uuid.uuid4(),
        content="def i(): pass",
        embedding=dummy_vec,
        provenance={"provider": "voyage", "model": "voyage-code-3", "is_synthetic": False},
    )
    ok, reason = is_chunk_embedding_compatible(chunk_voyage3, voyage_q)
    assert not ok and "model_mismatch" in reason

    # 9. Fully compatible
    ok, reason = is_chunk_embedding_compatible(chunk_valid, voyage_q)
    assert ok and reason == "ok"

    ok, reason = is_chunk_embedding_compatible(synth_chunk, synth_q)
    assert ok and reason == "ok"



