import hashlib
import logging
import uuid
from dataclasses import dataclass
from enum import Enum
from typing import Any

from apps.api.src.models.file import RepositoryFile

logger = logging.getLogger("unotusk-delta-indexing")

# Authoritative parser & embedding indexing versions
PARSER_ENGINE_VERSION = "2.1.0"
TREE_SITTER_GRAMMAR_VERSION = "1.0.0"


class DeltaChangeType(str, Enum):
    ADDED = "ADDED"
    MODIFIED = "MODIFIED"
    DELETED = "DELETED"
    RENAMED = "RENAMED"
    UNCHANGED = "UNCHANGED"


@dataclass
class FileDelta:
    path: str
    change_type: DeltaChangeType
    old_path: str | None = None
    old_file_id: uuid.UUID | None = None
    content_hash: str | None = None
    old_content_hash: str | None = None
    file_info: dict[str, Any] | None = None


@dataclass
class IndexingConfigSignature:
    parser_version: str = PARSER_ENGINE_VERSION
    grammar_version: str = TREE_SITTER_GRAMMAR_VERSION
    embedding_provider: str = "voyage"
    embedding_model: str = "voyage-code-2"
    embedding_dim: int = 1536

    def generate_cache_key(
        self,
        repository_id: uuid.UUID | str,
        branch: str,
        file_path: str,
        content_hash: str,
    ) -> str:
        """
        Computes composite cache key incorporating repository, branch, path, content,
        parser version, and active embedding model.
        """
        raw = (
            f"{repository_id}:{branch}:{file_path}:{content_hash}:"
            f"{self.parser_version}:{self.grammar_version}:{self.embedding_provider}:"
            f"{self.embedding_model}:{self.embedding_dim}"
        )
        return hashlib.sha256(raw.encode("utf-8")).hexdigest()


class DeltaIndexingEngine:
    """
    Classifies repository file changes between two snapshots and validates delta cache compatibility.
    """

    @staticmethod
    def is_file_cache_compatible(
        prev_file: RepositoryFile,
        curr_content_hash: str,
        prev_chunk_provenance: dict[str, Any] | None,
        config: IndexingConfigSignature,
    ) -> tuple[bool, str]:
        """
        Verifies if an existing file from a previous snapshot can be reused via delta cache.
        Returns (compatible, reason).
        """
        if not curr_content_hash or not prev_file.content_hash:
            return False, "missing_content_hash"

        if prev_file.content_hash != curr_content_hash:
            return False, "content_hash_mismatch"

        # Check embedding provenance compatibility if chunks exist
        if prev_chunk_provenance:
            prov_provider = prev_chunk_provenance.get("embedding_provider") or prev_chunk_provenance.get("provider")
            prov_model = prev_chunk_provenance.get("embedding_model") or prev_chunk_provenance.get("model")
            prov_dim = prev_chunk_provenance.get("embedding_dim") or prev_chunk_provenance.get("dim")

            if prov_provider and prov_provider != config.embedding_provider:
                return False, f"embedding_provider_mismatch({prov_provider}!={config.embedding_provider})"

            if prov_model and prov_model != config.embedding_model:
                return False, f"embedding_model_mismatch({prov_model}!={config.embedding_model})"

            if prov_dim and int(prov_dim) != config.embedding_dim:
                return False, f"embedding_dim_mismatch({prov_dim}!={config.embedding_dim})"

        return True, "cache_hit"

    @staticmethod
    def classify_deltas(
        base_files: dict[str, RepositoryFile],
        current_discovered: list[dict[str, Any]],
        git_renames: dict[str, str] | None = None,
    ) -> dict[str, FileDelta]:
        """
        Deterministically categorizes files into ADDED, MODIFIED, DELETED, RENAMED, or UNCHANGED.
        """
        deltas: dict[str, FileDelta] = {}
        curr_by_path = {f["path"]: f for f in current_discovered}
        base_by_hash: dict[str, list[RepositoryFile]] = {}
        for bf in base_files.values():
            if bf.content_hash:
                base_by_hash.setdefault(bf.content_hash, []).append(bf)

        matched_base_paths: set[str] = set()

        # 1. Process current discovered files
        for path, f_info in curr_by_path.items():
            curr_hash = f_info.get("content_hash", "")
            base_file = base_files.get(path)

            if base_file is not None:
                matched_base_paths.add(path)
                if base_file.content_hash == curr_hash and curr_hash:
                    deltas[path] = FileDelta(
                        path=path,
                        change_type=DeltaChangeType.UNCHANGED,
                        old_path=path,
                        old_file_id=base_file.id,
                        content_hash=curr_hash,
                        old_content_hash=base_file.content_hash,
                        file_info=f_info,
                    )
                else:
                    deltas[path] = FileDelta(
                        path=path,
                        change_type=DeltaChangeType.MODIFIED,
                        old_path=path,
                        old_file_id=base_file.id,
                        content_hash=curr_hash,
                        old_content_hash=base_file.content_hash,
                        file_info=f_info,
                    )
            else:
                # Check if it was renamed from an old file
                old_path_candidate = None
                if git_renames:
                    # git_renames maps old_path -> new_path
                    for old_p, new_p in git_renames.items():
                        if new_p == path and old_p in base_files:
                            old_path_candidate = old_p
                            break

                # Fallback: check matching content hash in base files not yet matched
                if not old_path_candidate and curr_hash in base_by_hash:
                    for candidate in base_by_hash[curr_hash]:
                        if candidate.path not in curr_by_path and candidate.path not in matched_base_paths:
                            old_path_candidate = candidate.path
                            break

                if old_path_candidate and old_path_candidate in base_files:
                    old_bf = base_files[old_path_candidate]
                    matched_base_paths.add(old_path_candidate)
                    deltas[path] = FileDelta(
                        path=path,
                        change_type=DeltaChangeType.RENAMED,
                        old_path=old_path_candidate,
                        old_file_id=old_bf.id,
                        content_hash=curr_hash,
                        old_content_hash=old_bf.content_hash,
                        file_info=f_info,
                    )
                else:
                    deltas[path] = FileDelta(
                        path=path,
                        change_type=DeltaChangeType.ADDED,
                        content_hash=curr_hash,
                        file_info=f_info,
                    )

        # 2. Files in base but missing from current are DELETED
        for path, base_file in base_files.items():
            if path not in matched_base_paths:
                deltas[path] = FileDelta(
                    path=path,
                    change_type=DeltaChangeType.DELETED,
                    old_path=path,
                    old_file_id=base_file.id,
                    old_content_hash=base_file.content_hash,
                )

        return deltas

    # Alias for API/service callers
    categorize_snapshot_deltas = classify_deltas


# Module-level convenience function
def categorize_snapshot_deltas(
    base_files: dict[str, RepositoryFile],
    current_discovered: list[dict[str, Any]],
    git_renames: dict[str, str] | None = None,
) -> dict[str, FileDelta]:
    """Convenience alias for DeltaIndexingEngine.classify_deltas."""
    return DeltaIndexingEngine.classify_deltas(base_files, current_discovered, git_renames)
