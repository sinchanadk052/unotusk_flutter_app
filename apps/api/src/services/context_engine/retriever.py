import logging
import re
import uuid
from dataclasses import dataclass, field
from typing import Any

from apps.api.src.config.settings import settings

logger = logging.getLogger(__name__)

try:
    from sqlalchemy import or_, select, text
    from sqlalchemy.ext.asyncio import AsyncSession

    from apps.api.src.models.chunk import CodeChunk
    from apps.api.src.models.dependency import CodeDependency
    from apps.api.src.models.file import RepositoryFile
    from apps.api.src.models.snapshot import RepositorySnapshot
    from apps.api.src.models.symbol import CodeSymbol
except ImportError:
    or_ = select = AsyncSession = None  # type: ignore[assignment]
    CodeChunk = CodeDependency = RepositoryFile = RepositorySnapshot = CodeSymbol = None  # type: ignore[assignment]
from apps.api.src.services.context_engine.embeddings import (
    CONCEPT_CLUSTERS,
    WORD_TO_CONCEPTS,
    compute_cosine_similarity,
    generate_text_embedding,  # noqa: F401
)
from apps.api.src.services.context_engine.query_analyzer import AnalyzedQuery

__all__ = [
    "CONCEPT_CLUSTERS",
    "WORD_TO_CONCEPTS",
    "MultiSignalRetriever",
    "RetrievedCandidate",
    "compute_cosine_similarity",
    "generate_text_embedding",
    "is_chunk_embedding_compatible",
]


@dataclass
class RetrievedCandidate:
    candidate_id: str
    entity_type: str  # "FILE", "SYMBOL", "CHUNK", "DEPENDENCY"
    name: str
    path: str
    start_line: int
    end_line: int
    content: str
    file_id: uuid.UUID
    symbol_id: uuid.UUID | None = None
    signals: dict[str, float] = field(default_factory=dict)
    metadata: dict[str, Any] = field(default_factory=dict)


def _extract_chunk_metadata(chunk: CodeChunk) -> dict[str, Any]:
    meta: dict[str, Any] = {}
    if getattr(chunk, "snapshot_id", None):
        meta["snapshot_id"] = str(chunk.snapshot_id)
    if getattr(chunk, "file_id", None):
        meta["file_id"] = str(chunk.file_id)
    if getattr(chunk, "symbol_id", None):
        meta["symbol_id"] = str(chunk.symbol_id)
    snap_val = getattr(chunk, "__dict__", {}).get("snapshot")
    if snap_val and getattr(snap_val, "repository_id", None):
        meta["repository_id"] = str(snap_val.repository_id)
    if getattr(chunk, "commit_sha", None):
        meta["commit_sha"] = chunk.commit_sha
    if getattr(chunk, "commit_message", None):
        meta["commit_message"] = chunk.commit_message
    if getattr(chunk, "fingerprint", None):
        meta["fingerprint"] = chunk.fingerprint
    if getattr(chunk, "provenance", None):
        meta["provenance"] = chunk.provenance
    if getattr(chunk, "chunk_type", None):
        meta["chunk_type"] = chunk.chunk_type
    if getattr(chunk, "created_at", None):
        created_val = chunk.created_at
        meta["created_at"] = (
            created_val.isoformat() if hasattr(created_val, "isoformat") else str(created_val)
        )

    prov = getattr(chunk, "provenance", None)
    if isinstance(prov, dict):
        if prov.get("repository_id"):
            meta["repository_id"] = str(prov.get("repository_id"))
        if prov.get("file_id"):
            meta["file_id"] = str(prov.get("file_id"))
        if prov.get("symbol_id"):
            meta["symbol_id"] = str(prov.get("symbol_id"))
        if prov.get("committed_at"):
            meta["committed_at"] = prov.get("committed_at")
        if prov.get("old_file_path"):
            meta["old_file_path"] = prov.get("old_file_path")
        if prov.get("file_path"):
            meta["file_path"] = prov.get("file_path")
        if prov.get("symbol_name"):
            meta["symbol_name"] = prov.get("symbol_name")
        if prov.get("change_type"):
            meta["change_type"] = prov.get("change_type")
        if prov.get("author_name") or prov.get("author"):
            meta["author"] = prov.get("author_name") or prov.get("author")
        if prov.get("atomic_code_facts"):
            meta["atomic_code_facts"] = prov.get("atomic_code_facts")
        if prov.get("temporal_relations"):
            meta["temporal_relations"] = prov.get("temporal_relations")

    return meta


DEFINITION_PATTERN = re.compile(
    r"""^\s*(?:(?:public|private|protected|static|final|async|override|virtual|const|export|default|pub)\s+)*(?:(?:def|class|function|func|fn|struct|enum|interface|type|trait|mixin|extension|record)\s+[a-zA-Z0-9_]+|(?:\w+\s+)+[a-zA-Z0-9_]+\s*\()""",
    re.MULTILINE,
)


def _check_definition_match(content: str, term: str) -> bool:
    """Checks if term appears in a definition line rather than a comment or string."""
    term_lower = term.lower()
    for line in content.splitlines():
        if term_lower in line.lower() and DEFINITION_PATTERN.search(line):
            return True
    return False


def is_chunk_embedding_compatible(
    chunk: CodeChunk,
    query_prov: dict[str, Any] | None,
    expected_dim: int = 1536,
) -> tuple[bool, str]:
    """
    Evaluates whether a CodeChunk's embedding is strictly compatible with the active query vector.

    Guarantees:
    - Voyage neural query vectors NEVER compare against synthetic MD5 vectors or unknown provenance.
    - Synthetic query vectors NEVER compare against real Voyage neural vectors or unknown provenance.
    - Unknown provenance (missing, null, or non-dict) is strictly rejected for BOTH query types.
    - Chunks with missing or mismatched vector dimensions or models are strictly rejected.

    Returns:
        (is_compatible: bool, rejection_reason: str)
    """
    if not chunk or not chunk.embedding:
        return False, "no_embedding"

    chunk_emb = chunk.embedding
    if not isinstance(chunk_emb, list | tuple):
        return False, "invalid_vector_format"

    if len(chunk_emb) != expected_dim:
        return False, f"dimension_mismatch (chunk={len(chunk_emb)}, expected={expected_dim})"

    if not query_prov or not isinstance(query_prov, dict):
        return False, "unknown_query_provenance"

    query_is_synthetic = bool(query_prov.get("is_synthetic", False))
    prov = getattr(chunk, "provenance", None)
    if not isinstance(prov, dict) or not prov:
        if not query_is_synthetic:
            return False, "unknown_provenance_rejected_for_neural_query"
        return False, "unknown_provenance"

    chunk_provider = prov.get("embedding_provider") or prov.get("provider")
    chunk_is_synthetic = prov.get("is_synthetic")
    chunk_model = prov.get("embedding_model") or prov.get("model")

    if chunk_is_synthetic is None:
        return False, "unknown_synthetic_status"

    query_provider = (query_prov.get("provider") or "").lower().strip()
    query_is_synthetic = bool(query_prov.get("is_synthetic", False))
    query_model = query_prov.get("model")

    if not query_is_synthetic:
        # Query is a genuine neural embedding (e.g. Voyage)
        if chunk_is_synthetic is True:
            return False, "synthetic_chunk_in_neural_query"
        if not chunk_provider or chunk_provider.lower().strip() != query_provider:
            return False, f"provider_mismatch (query={query_provider}, chunk={chunk_provider or 'unknown'})"
        if query_model and chunk_model and chunk_model != query_model:
            return False, f"model_mismatch (query={query_model}, chunk={chunk_model})"
        return True, "ok"
    else:
        # Query is synthetic (development / offline / test)
        if chunk_is_synthetic is False:
            return False, "neural_chunk_in_synthetic_query"
        if not chunk_provider or chunk_provider.lower().strip() != query_provider:
            return False, f"provider_mismatch (query={query_provider}, chunk={chunk_provider or 'unknown'})"
        if query_model and chunk_model and chunk_model != query_model:
            return False, f"model_mismatch (query={query_model}, chunk={chunk_model})"
        return True, "ok"


class MultiSignalRetriever:
    @staticmethod
    async def retrieve_candidates(
        session: AsyncSession,
        snapshot_id: uuid.UUID,
        analyzed_query: AnalyzedQuery,
        limit_per_signal: int = 15,
        query_embedding: list[float] | None = None,
        repository_id: uuid.UUID | None = None,
        query_provenance: dict[str, Any] | None = None,
    ) -> list[RetrievedCandidate]:
        if repository_id is not None:
            snap_check = await session.execute(
                select(RepositorySnapshot.id).where(
                    RepositorySnapshot.id == snapshot_id,
                    RepositorySnapshot.repository_id == repository_id,
                )
            )
            if snap_check.scalar_one_or_none() is None:
                return []

        candidates: dict[str, RetrievedCandidate] = {}

        # 1. FILE SEARCH: Match paths & filenames with exact / prefix / substring differentiation
        file_conditions = []
        for p in analyzed_query.path_candidates:
            file_conditions.append(RepositoryFile.path.ilike(f"%{p}%"))
        for kw in analyzed_query.keywords:
            file_conditions.append(RepositoryFile.filename.ilike(f"%{kw}%"))
            file_conditions.append(RepositoryFile.path.ilike(f"%{kw}%"))

        if file_conditions:
            file_stmt = (
                select(RepositoryFile)
                .where(
                    RepositoryFile.snapshot_id == snapshot_id,
                    or_(*file_conditions),
                )
                .limit(limit_per_signal)
            )
            file_res = await session.execute(file_stmt)
            matched_files = file_res.scalars().all()
            for f in matched_files:
                cid = f"file:{f.id}"
                fn_lower = f.filename.lower()
                fn_stem = fn_lower.rsplit(".", 1)[0]
                path_lower = f.path.lower()

                # Differentiate exact filename match vs prefix match vs substring
                is_exact = any(
                    kw.lower() in (fn_lower, fn_stem) for kw in analyzed_query.keywords
                ) or any(p.lower() == path_lower for p in analyzed_query.path_candidates)
                is_prefix = any(
                    fn_lower.startswith(kw.lower()) for kw in analyzed_query.keywords
                ) or any(path_lower.startswith(p.lower()) for p in analyzed_query.path_candidates)

                if is_exact:
                    score = 1.5
                elif is_prefix:
                    score = 1.2
                else:
                    score = 0.8

                candidates[cid] = RetrievedCandidate(
                    candidate_id=cid,
                    entity_type="FILE",
                    name=f.filename,
                    path=f.path,
                    start_line=1,
                    end_line=f.line_count or 1,
                    content=f"// File: {f.path} ({f.language or 'text'}, {f.line_count} lines)",
                    file_id=f.id,
                    signals={"file_match": score},
                )

        # 2. SYMBOL SEARCH: Match symbol names with exact / prefix / substring differentiation
        symbol_conditions = []
        for sym in analyzed_query.symbol_candidates:
            symbol_conditions.append(CodeSymbol.name.ilike(sym))
            symbol_conditions.append(CodeSymbol.qualified_name.ilike(f"%{sym}%"))
        for kw in analyzed_query.keywords:
            if len(kw) >= 3:
                symbol_conditions.append(CodeSymbol.name.ilike(f"%{kw}%"))
        for p in analyzed_query.path_candidates:
            symbol_conditions.append(RepositoryFile.path.ilike(f"%{p}%"))

        if symbol_conditions:
            sym_stmt = (
                select(CodeSymbol, RepositoryFile)
                .join(RepositoryFile, RepositoryFile.id == CodeSymbol.file_id)
                .where(
                    RepositoryFile.snapshot_id == snapshot_id,
                    or_(*symbol_conditions),
                )
                .limit(limit_per_signal)
            )
            sym_res = await session.execute(sym_stmt)
            for sym, f in sym_res.all():
                cid = f"sym:{sym.id}"
                sym_lower = sym.name.lower()

                # Differentiate exact symbol match vs prefix vs qualified substring
                exact_sym = any(
                    s.lower() == sym_lower for s in analyzed_query.symbol_candidates
                ) or any(kw.lower() == sym_lower for kw in analyzed_query.keywords)
                prefix_sym = any(
                    sym_lower.startswith(s.lower()) for s in analyzed_query.symbol_candidates
                ) or any(sym_lower.startswith(kw.lower()) for kw in analyzed_query.keywords)

                if exact_sym:
                    score = 1.6
                elif prefix_sym:
                    score = 1.2
                else:
                    score = 0.8

                candidates[cid] = RetrievedCandidate(
                    candidate_id=cid,
                    entity_type="SYMBOL",
                    name=sym.name,
                    path=f.path,
                    start_line=sym.start_line,
                    end_line=sym.end_line,
                    content=f"{sym.symbol_type.value} {sym.qualified_name} (lines {sym.start_line}-{sym.end_line} in {f.path})",
                    file_id=f.id,
                    symbol_id=sym.id,
                    signals={"symbol_match": score},
                )

        # 3. CONTENT / CODE CHUNK SEARCH: Match chunk name, path, commit message, and content with definition weighting
        chunk_conditions = []
        for kw in analyzed_query.keywords:
            if len(kw) >= 3:
                chunk_conditions.append(CodeChunk.name.ilike(f"%{kw}%"))
                chunk_conditions.append(CodeChunk.path.ilike(f"%{kw}%"))
                chunk_conditions.append(CodeChunk.content.ilike(f"%{kw}%"))
                chunk_conditions.append(CodeChunk.commit_message.ilike(f"%{kw}%"))
            if len(kw) >= 7:
                chunk_conditions.append(CodeChunk.commit_sha.ilike(f"{kw}%"))
                chunk_conditions.append(CodeChunk.fingerprint.ilike(f"{kw}%"))
        for sym in analyzed_query.symbol_candidates:
            chunk_conditions.append(CodeChunk.name.ilike(f"%{sym}%"))
            chunk_conditions.append(CodeChunk.content.ilike(f"%{sym}%"))
            chunk_conditions.append(CodeChunk.commit_message.ilike(f"%{sym}%"))
        for p in analyzed_query.path_candidates:
            chunk_conditions.append(CodeChunk.path.ilike(f"%{p}%"))

        if chunk_conditions:
            chunk_stmt = (
                select(CodeChunk)
                .where(
                    CodeChunk.snapshot_id == snapshot_id,
                    or_(*chunk_conditions),
                )
                .limit(limit_per_signal)
            )
            chunk_res = await session.execute(chunk_stmt)
            for chunk in chunk_res.scalars().all():
                cid = f"chunk:{chunk.id}"
                cname_lower = chunk.name.lower()
                cname_stem = cname_lower.split(" (")[0].strip()
                cpath_lower = chunk.path.lower()
                cm_lower = (chunk.commit_message or "").lower()

                # Determine lexical match quality:
                # 1. Exact match on chunk definition name or stem (e.g. UserService (ADD) -> UserService)
                # 2. Definition line match in content (e.g. def foo, class Bar)
                # 3. Path / filename match
                # 4. Commit message match
                # 5. Standard content / comment match
                exact_name = any(
                    kw.lower() in (cname_lower, cname_stem) for kw in analyzed_query.keywords
                ) or any(
                    sym.lower() in (cname_lower, cname_stem)
                    for sym in analyzed_query.symbol_candidates
                )

                def_match = any(
                    _check_definition_match(chunk.content, kw) for kw in analyzed_query.keywords
                ) or any(
                    _check_definition_match(chunk.content, sym)
                    for sym in analyzed_query.symbol_candidates
                )

                path_match = any(
                    p.lower() in cpath_lower for p in analyzed_query.path_candidates
                ) or any(kw.lower() in cpath_lower for kw in analyzed_query.keywords)

                commit_match = any(
                    kw.lower() in cm_lower for kw in analyzed_query.keywords if len(kw) >= 3
                ) or any(sym.lower() in cm_lower for sym in analyzed_query.symbol_candidates)

                if exact_name:
                    content_score = 1.4
                elif def_match:
                    content_score = 1.2
                elif path_match:
                    content_score = 1.0
                elif commit_match:
                    content_score = 0.95
                else:
                    content_score = 0.6

                chunk_meta = _extract_chunk_metadata(chunk)
                if cid in candidates:
                    candidates[cid].signals["content_match"] = max(
                        candidates[cid].signals.get("content_match", 0.0), content_score
                    )
                    if chunk_meta:
                        candidates[cid].metadata.update(chunk_meta)
                else:
                    candidates[cid] = RetrievedCandidate(
                        candidate_id=cid,
                        entity_type="CHUNK",
                        name=chunk.name,
                        path=chunk.path,
                        start_line=chunk.start_line,
                        end_line=chunk.end_line,
                        content=chunk.content,
                        file_id=chunk.file_id,
                        symbol_id=chunk.symbol_id,
                        signals={"content_match": content_score},
                        metadata=chunk_meta,
                    )

        # 4. DEPENDENCY SEARCH: Match packages and imported modules
        dep_conditions = []
        for kw in analyzed_query.keywords:
            if len(kw) >= 3:
                dep_conditions.append(CodeDependency.external_package.ilike(f"%{kw}%"))

        if dep_conditions:
            dep_stmt = (
                select(CodeDependency, RepositoryFile)
                .join(RepositoryFile, RepositoryFile.id == CodeDependency.source_file_id)
                .where(
                    RepositoryFile.snapshot_id == snapshot_id,
                    or_(*dep_conditions),
                )
                .limit(limit_per_signal)
            )
            dep_res = await session.execute(dep_stmt)
            for dep, f in dep_res.all():
                cid = f"dep:{dep.id}"
                candidates[cid] = RetrievedCandidate(
                    candidate_id=cid,
                    entity_type="DEPENDENCY",
                    name=dep.external_package or "dependency",
                    path=f.path,
                    start_line=dep.line_number,
                    end_line=dep.line_number,
                    content=f"Import {dep.external_package} at line {dep.line_number} in {f.path}",
                    file_id=f.id,
                    signals={"dependency_match": 0.75},
                )

        # 5. VECTOR SEARCH: Match chunks with precomputed embeddings using vector similarity
        effective_query_embedding = query_embedding
        effective_query_provenance = query_provenance

        if effective_query_embedding is None:
            query_text = (
                analyzed_query.raw_query.strip()
                if analyzed_query.raw_query and analyzed_query.raw_query.strip()
                else ""
            )
            if not query_text:
                query_parts = []
                if analyzed_query.keywords:
                    query_parts.extend(analyzed_query.keywords)
                if analyzed_query.symbol_candidates:
                    query_parts.extend(analyzed_query.symbol_candidates)
                if analyzed_query.concept_keywords:
                    query_parts.extend(analyzed_query.concept_keywords)
                query_text = " ".join(query_parts)

            if query_text:
                try:
                    from apps.api.src.services.code_atom.embedding import (
                        generate_code_embedding,
                        get_code_embedding_backend,
                        get_embedding_provenance,
                    )

                    backend = get_code_embedding_backend()
                    if effective_query_provenance is None:
                        effective_query_provenance = get_embedding_provenance(backend)
                    effective_query_embedding = generate_code_embedding(
                        query_text, input_type="query", backend=backend
                    )
                except Exception:
                    effective_query_embedding = None
        else:
            if effective_query_provenance is None:
                try:
                    from apps.api.src.services.code_atom.embedding import (
                        get_code_embedding_backend,
                        get_embedding_provenance,
                    )

                    backend = get_code_embedding_backend()
                    if len(effective_query_embedding) == backend.dimension:
                        effective_query_provenance = get_embedding_provenance(backend)
                except Exception:
                    effective_query_provenance = None

        if effective_query_embedding is not None:
            scored_vector_chunks = []
            bind = getattr(session, "bind", None)
            if bind is None and hasattr(session, "get_bind"):
                try:
                    bind = session.get_bind()
                except Exception:
                    bind = None
            dialect_name = getattr(getattr(bind, "dialect", None), "name", "")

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
                    try:
                        # Dynamically tune transaction-local HNSW search quality
                        from apps.api.src.services.hnsw_tuning_service import (
                            HNSWVectorTuningService,
                        )
                        await HNSWVectorTuningService.set_search_parameters(
                            session, ef_search=HNSWVectorTuningService.get_active_ef_search()
                        )

                        distance_expr = CodeChunk.embedding.cosine_distance(effective_query_embedding)
                        pg_conditions = [
                            CodeChunk.snapshot_id == snapshot_id,
                            CodeChunk.embedding.isnot(None),
                        ]
                        if effective_query_provenance and not effective_query_provenance.get("is_synthetic", False):
                            q_prov = effective_query_provenance.get("provider", "voyage")
                            pg_conditions.extend([
                                CodeChunk.provenance.isnot(None),
                                CodeChunk.provenance["embedding_provider"].astext == q_prov,
                                CodeChunk.provenance["is_synthetic"].astext == "false",
                            ])
                            q_model = effective_query_provenance.get("model")
                            if q_model:
                                pg_conditions.append(
                                    CodeChunk.provenance["embedding_model"].astext == q_model
                                )
                        elif effective_query_provenance and effective_query_provenance.get("is_synthetic", False):
                            q_prov = effective_query_provenance.get("provider", "development")
                            pg_conditions.extend([
                                CodeChunk.provenance.isnot(None),
                                CodeChunk.provenance["embedding_provider"].astext == q_prov,
                                CodeChunk.provenance["is_synthetic"].astext == "true",
                            ])
                            q_model = effective_query_provenance.get("model")
                            if q_model:
                                pg_conditions.append(
                                    CodeChunk.provenance["embedding_model"].astext == q_model
                                )
                        else:
                            # Unknown query provenance - strictly disallow all vector matches
                            pg_conditions.append(text("1 = 0"))

                        pg_vec_stmt = (
                            select(CodeChunk, distance_expr.label("distance"))
                            .where(*pg_conditions)
                            .order_by(distance_expr.asc())
                            .limit(limit_per_signal)
                        )
                        pg_res = await session.execute(pg_vec_stmt)
                        for chunk, dist in pg_res.all():
                            sim = 1.0 - float(dist) if dist is not None else 0.0
                            if sim > 0.2:
                                scored_vector_chunks.append((sim, chunk))
                    except Exception:
                        scored_vector_chunks = []

            # 2. In-memory fallback if native query did not execute, failed, or yielded no matches
            if not scored_vector_chunks:
                vec_stmt = (
                    select(CodeChunk)
                    .where(
                        CodeChunk.snapshot_id == snapshot_id,
                        CodeChunk.embedding.isnot(None),
                    )
                )
                vec_res = await session.execute(vec_stmt)
                vector_chunks = vec_res.scalars().all()
                excluded_counts: dict[str, int] = {}
                for chunk in vector_chunks:
                    compatible, reason = is_chunk_embedding_compatible(
                        chunk,
                        query_prov=effective_query_provenance,
                        expected_dim=len(effective_query_embedding),
                    )
                    if not compatible:
                        excluded_counts[reason] = excluded_counts.get(reason, 0) + 1
                        continue

                    sim = compute_cosine_similarity(effective_query_embedding, chunk.embedding)
                    if sim > 0.2:
                        scored_vector_chunks.append((sim, chunk))

                if excluded_counts:
                    logger.info(
                        "Vector retrieval excluded incompatible chunks: %s",
                        excluded_counts,
                    )
                scored_vector_chunks.sort(key=lambda x: x[0], reverse=True)

            for sim, chunk in scored_vector_chunks[:limit_per_signal]:
                cid = f"chunk:{chunk.id}"
                chunk_meta = _extract_chunk_metadata(chunk)
                if cid in candidates:
                    candidates[cid].signals["vector_similarity"] = sim
                    candidates[cid].signals["semantic_match"] = max(
                        candidates[cid].signals.get("semantic_match", 0.0), sim
                    )
                    if chunk_meta:
                        candidates[cid].metadata.update(chunk_meta)
                else:
                    candidates[cid] = RetrievedCandidate(
                        candidate_id=cid,
                        entity_type="CHUNK",
                        name=chunk.name,
                        path=chunk.path,
                        start_line=chunk.start_line,
                        end_line=chunk.end_line,
                        content=chunk.content,
                        file_id=chunk.file_id,
                        symbol_id=chunk.symbol_id,
                        signals={"vector_similarity": sim, "semantic_match": sim},
                        metadata=chunk_meta,
                    )

        # 6. SEMANTIC / CONCEPT SEARCH: Match domain concept synonyms across chunks and symbols
        if analyzed_query.concept_keywords:
            concept_chunk_conditions = []
            for concept in analyzed_query.concept_keywords:
                if len(concept) >= 3:
                    concept_chunk_conditions.append(CodeChunk.name.ilike(f"%{concept}%"))
                    concept_chunk_conditions.append(CodeChunk.content.ilike(f"%{concept}%"))
                    concept_chunk_conditions.append(CodeChunk.commit_message.ilike(f"%{concept}%"))

            if concept_chunk_conditions:
                concept_chunk_stmt = (
                    select(CodeChunk)
                    .where(
                        CodeChunk.snapshot_id == snapshot_id,
                        or_(*concept_chunk_conditions),
                    )
                    .limit(limit_per_signal)
                )
                concept_chunk_res = await session.execute(concept_chunk_stmt)
                for chunk in concept_chunk_res.scalars().all():
                    cid = f"chunk:{chunk.id}"
                    chunk_meta = _extract_chunk_metadata(chunk)
                    if cid in candidates:
                        candidates[cid].signals["semantic_match"] = max(
                            candidates[cid].signals.get("semantic_match", 0.0), 0.85
                        )
                        if chunk_meta:
                            candidates[cid].metadata.update(chunk_meta)
                    else:
                        candidates[cid] = RetrievedCandidate(
                            candidate_id=cid,
                            entity_type="CHUNK",
                            name=chunk.name,
                            path=chunk.path,
                            start_line=chunk.start_line,
                            end_line=chunk.end_line,
                            content=chunk.content,
                            file_id=chunk.file_id,
                            symbol_id=chunk.symbol_id,
                            signals={"semantic_match": 0.85},
                            metadata=chunk_meta,
                        )

            # Match concept keywords in symbols
            concept_sym_conditions = []
            for concept in analyzed_query.concept_keywords:
                if len(concept) >= 3:
                    concept_sym_conditions.append(CodeSymbol.name.ilike(f"%{concept}%"))
                    concept_sym_conditions.append(CodeSymbol.qualified_name.ilike(f"%{concept}%"))

            if concept_sym_conditions:
                concept_sym_stmt = (
                    select(CodeSymbol, RepositoryFile)
                    .join(RepositoryFile, RepositoryFile.id == CodeSymbol.file_id)
                    .where(
                        RepositoryFile.snapshot_id == snapshot_id,
                        or_(*concept_sym_conditions),
                    )
                    .limit(limit_per_signal)
                )
                concept_sym_res = await session.execute(concept_sym_stmt)
                for sym, f in concept_sym_res.all():
                    cid = f"sym:{sym.id}"
                    if cid in candidates:
                        candidates[cid].signals["semantic_match"] = max(
                            candidates[cid].signals.get("semantic_match", 0.0), 0.85
                        )
                    else:
                        candidates[cid] = RetrievedCandidate(
                            candidate_id=cid,
                            entity_type="SYMBOL",
                            name=sym.name,
                            path=f.path,
                            start_line=sym.start_line,
                            end_line=sym.end_line,
                            content=f"{sym.symbol_type.value} {sym.qualified_name} (lines {sym.start_line}-{sym.end_line} in {f.path})",
                            file_id=f.id,
                            symbol_id=sym.id,
                            signals={"semantic_match": 0.85},
                        )

        if repository_id is not None:
            for c in candidates.values():
                c.metadata.setdefault("repository_id", str(repository_id))

        # 7. ORDER CANDIDATES BY QUERY RELEVANCE
        weights = {
            "symbol_match": 1.5,
            "file_match": 1.3,
            "vector_similarity": 1.4,
            "semantic_match": 1.2,
            "content_match": 1.1,
            "dependency_match": 0.9,
        }

        def initial_score(c: RetrievedCandidate) -> float:
            return sum(c.signals.get(k, 0.0) * w for k, w in weights.items())

        ordered_candidates = sorted(candidates.values(), key=initial_score, reverse=True)
        return ordered_candidates
