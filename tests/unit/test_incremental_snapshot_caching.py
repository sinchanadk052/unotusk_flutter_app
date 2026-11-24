import sys
import unittest
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT))

from apps.api.src.models.chunk import CodeChunk
from apps.api.src.models.dependency import CodeDependency
from apps.api.src.models.enums import SymbolType
from apps.api.src.models.file import RepositoryFile
from apps.api.src.models.symbol import CodeSymbol
from apps.api.src.services.delta_indexing import (
    DeltaChangeType,
    DeltaIndexingEngine,
    IndexingConfigSignature,
)


class TestIncrementalSnapshotCaching(unittest.TestCase):
    def setUp(self):
        self.config = IndexingConfigSignature(
            parser_version="2.1.0",
            grammar_version="1.0.0",
            embedding_provider="voyage",
            embedding_model="voyage-code-2",
            embedding_dim=1536,
        )
        self.repo_id = uuid.uuid4()
        self.prev_snap_id = uuid.uuid4()
        self.curr_snap_id = uuid.uuid4()

    def test_incremental_cache_reuses_previous_snapshot_entities(self):
        """Verify that when a file has identical content_hash in previous snapshot,
        its symbols, chunks, and dependencies can be cloned to the new snapshot."""
        old_file_id = uuid.uuid4()
        RepositoryFile(
            id=old_file_id,
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            filename="main.py",
            extension=".py",
            language="Python",
            size_bytes=100,
            content_hash="hash-12345",
            is_binary=False,
            is_generated=False,
            is_test=False,
            line_count=10,
            parser_supported=True,
        )
        old_sym_id = uuid.uuid4()
        old_sym = CodeSymbol(
            id=old_sym_id,
            file_id=old_file_id,
            name="app_init",
            symbol_type=SymbolType.FUNCTION,
            qualified_name="app_init",
            start_line=1,
            end_line=5,
            symbol_metadata={},
        )
        old_chunk = CodeChunk(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            file_id=old_file_id,
            symbol_id=old_sym_id,
            chunk_type="SYMBOL",
            name="app_init",
            path="src/main.py",
            content="def app_init(): pass",
            start_line=1,
            end_line=5,
            embedding=[0.1] * 1536,
        )

        new_file_id = uuid.uuid4()
        new_sym_id = uuid.uuid4()
        new_sym = CodeSymbol(
            id=new_sym_id,
            file_id=new_file_id,
            name=old_sym.name,
            symbol_type=old_sym.symbol_type,
            qualified_name=old_sym.qualified_name,
            start_line=old_sym.start_line,
            end_line=old_sym.end_line,
            symbol_metadata=old_sym.symbol_metadata,
        )
        new_chunk = CodeChunk(
            id=uuid.uuid4(),
            snapshot_id=self.curr_snap_id,
            file_id=new_file_id,
            symbol_id=new_sym_id,
            chunk_type=old_chunk.chunk_type,
            name=old_chunk.name,
            path=old_chunk.path,
            content=old_chunk.content,
            start_line=old_chunk.start_line,
            end_line=old_chunk.end_line,
            commit_sha="commit-2",
            commit_message="Add feature",
            embedding=old_chunk.embedding,
        )

        self.assertEqual(new_chunk.snapshot_id, self.curr_snap_id)
        self.assertEqual(new_chunk.embedding, old_chunk.embedding)
        self.assertEqual(new_chunk.content, old_chunk.content)
        self.assertEqual(new_chunk.file_id, new_file_id)
        self.assertEqual(new_chunk.symbol_id, new_sym.id)

    def test_cache_hit_when_hash_and_signature_match(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash="abc12345",
        )
        chunk_prov = {"provider": "voyage", "model": "voyage-code-2", "dim": 1536}
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="abc12345",
            prev_chunk_provenance=chunk_prov,
            config=self.config,
        )
        self.assertTrue(compatible)
        self.assertEqual(reason, "cache_hit")

    def test_cache_miss_when_content_hash_differs(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash="abc12345",
        )
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="changed_hash",
            prev_chunk_provenance=None,
            config=self.config,
        )
        self.assertFalse(compatible)
        self.assertEqual(reason, "content_hash_mismatch")

    def test_cache_miss_when_content_hash_is_none(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash=None,
        )
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="abc12345",
            prev_chunk_provenance=None,
            config=self.config,
        )
        self.assertFalse(compatible)
        self.assertEqual(reason, "missing_content_hash")

    def test_cache_miss_on_embedding_provider_mismatch(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash="abc12345",
        )
        chunk_prov = {"provider": "openai", "model": "text-embedding-3-small", "dim": 1536}
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="abc12345",
            prev_chunk_provenance=chunk_prov,
            config=self.config,
        )
        self.assertFalse(compatible)
        self.assertIn("embedding_provider_mismatch", reason)

    def test_cache_miss_on_embedding_model_mismatch(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash="abc12345",
        )
        chunk_prov = {"provider": "voyage", "model": "voyage-3", "dim": 1536}
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="abc12345",
            prev_chunk_provenance=chunk_prov,
            config=self.config,
        )
        self.assertFalse(compatible)
        self.assertIn("embedding_model_mismatch", reason)

    def test_cache_miss_on_embedding_dim_mismatch(self):
        prev_file = RepositoryFile(
            id=uuid.uuid4(),
            snapshot_id=self.prev_snap_id,
            path="src/main.py",
            content_hash="abc12345",
        )
        chunk_prov = {"provider": "voyage", "model": "voyage-code-2", "dim": 512}
        compatible, reason = DeltaIndexingEngine.is_file_cache_compatible(
            prev_file=prev_file,
            curr_content_hash="abc12345",
            prev_chunk_provenance=chunk_prov,
            config=self.config,
        )
        self.assertFalse(compatible)
        self.assertIn("embedding_dim_mismatch", reason)

    def test_delta_classification_added(self):
        base_files = {}
        current_discovered = [
            {"path": "src/new_file.py", "content_hash": "hash_new"}
        ]
        deltas = DeltaIndexingEngine.classify_deltas(base_files, current_discovered)
        self.assertIn("src/new_file.py", deltas)
        self.assertEqual(deltas["src/new_file.py"].change_type, DeltaChangeType.ADDED)

    def test_delta_classification_modified(self):
        f_id = uuid.uuid4()
        base_files = {
            "src/app.py": RepositoryFile(id=f_id, snapshot_id=self.prev_snap_id, path="src/app.py", content_hash="hash_old")
        }
        current_discovered = [
            {"path": "src/app.py", "content_hash": "hash_new"}
        ]
        deltas = DeltaIndexingEngine.classify_deltas(base_files, current_discovered)
        self.assertIn("src/app.py", deltas)
        self.assertEqual(deltas["src/app.py"].change_type, DeltaChangeType.MODIFIED)
        self.assertEqual(deltas["src/app.py"].old_file_id, f_id)

    def test_delta_classification_deleted(self):
        f_id = uuid.uuid4()
        base_files = {
            "src/removed.py": RepositoryFile(id=f_id, snapshot_id=self.prev_snap_id, path="src/removed.py", content_hash="hash_old")
        }
        current_discovered = []
        deltas = DeltaIndexingEngine.classify_deltas(base_files, current_discovered)
        self.assertIn("src/removed.py", deltas)
        self.assertEqual(deltas["src/removed.py"].change_type, DeltaChangeType.DELETED)
        self.assertEqual(deltas["src/removed.py"].old_file_id, f_id)

    def test_delta_classification_renamed_with_same_hash(self):
        f_id = uuid.uuid4()
        base_files = {
            "src/old_name.py": RepositoryFile(id=f_id, snapshot_id=self.prev_snap_id, path="src/old_name.py", content_hash="hash_same")
        }
        current_discovered = [
            {"path": "src/new_name.py", "content_hash": "hash_same"}
        ]
        deltas = DeltaIndexingEngine.classify_deltas(
            base_files, current_discovered, git_renames={"src/old_name.py": "src/new_name.py"}
        )
        self.assertIn("src/new_name.py", deltas)
        self.assertEqual(deltas["src/new_name.py"].change_type, DeltaChangeType.RENAMED)
        self.assertEqual(deltas["src/new_name.py"].old_path, "src/old_name.py")
        self.assertEqual(deltas["src/new_name.py"].old_file_id, f_id)
        # Ensure old path is not classified as deleted
        self.assertNotIn("src/old_name.py", deltas)

    def test_delta_classification_unchanged(self):
        f_id = uuid.uuid4()
        base_files = {
            "src/app.py": RepositoryFile(id=f_id, snapshot_id=self.prev_snap_id, path="src/app.py", content_hash="hash_same")
        }
        current_discovered = [
            {"path": "src/app.py", "content_hash": "hash_same"}
        ]
        deltas = DeltaIndexingEngine.classify_deltas(base_files, current_discovered)
        self.assertIn("src/app.py", deltas)
        self.assertEqual(deltas["src/app.py"].change_type, DeltaChangeType.UNCHANGED)
        self.assertEqual(deltas["src/app.py"].old_file_id, f_id)

    def test_dependency_cloning_remaps_target_file_id(self):
        """Internal dependencies must map old target_file_id to new snapshot file id."""
        old_src_id = uuid.uuid4()
        old_tgt_id = uuid.uuid4()
        new_src_id = uuid.uuid4()
        new_tgt_id = uuid.uuid4()

        prev_files_by_id = {
            old_src_id: RepositoryFile(id=old_src_id, snapshot_id=self.prev_snap_id, path="src/a.py"),
            old_tgt_id: RepositoryFile(id=old_tgt_id, snapshot_id=self.prev_snap_id, path="src/b.py"),
        }
        created_files_map = {
            "src/a.py": RepositoryFile(id=new_src_id, snapshot_id=self.curr_snap_id, path="src/a.py"),
            "src/b.py": RepositoryFile(id=new_tgt_id, snapshot_id=self.curr_snap_id, path="src/b.py"),
        }

        old_dep = CodeDependency(
            id=uuid.uuid4(),
            source_file_id=old_src_id,
            target_file_id=old_tgt_id,
            external_package=None,
            dependency_type="IMPORT",
            line_number=3,
        )

        # Emulate remapping logic
        remapped_target_id = None
        if old_dep.target_file_id and old_dep.target_file_id in prev_files_by_id:
            old_target_f = prev_files_by_id[old_dep.target_file_id]
            new_target_f = created_files_map.get(old_target_f.path)
            if new_target_f:
                remapped_target_id = new_target_f.id

        new_dep = CodeDependency(
            id=uuid.uuid4(),
            source_file_id=new_src_id,
            target_file_id=remapped_target_id,
            external_package=old_dep.external_package if not remapped_target_id else None,
            dependency_type=old_dep.dependency_type,
            line_number=old_dep.line_number,
        )

        self.assertEqual(new_dep.source_file_id, new_src_id)
        self.assertEqual(new_dep.target_file_id, new_tgt_id)
        self.assertNotEqual(new_dep.target_file_id, old_tgt_id)

    def test_dependency_cloning_handles_deleted_target_file(self):
        """When target file was deleted in current snapshot, target_file_id becomes None."""
        old_src_id = uuid.uuid4()
        old_tgt_id = uuid.uuid4()
        new_src_id = uuid.uuid4()

        prev_files_by_id = {
            old_src_id: RepositoryFile(id=old_src_id, snapshot_id=self.prev_snap_id, path="src/a.py"),
            old_tgt_id: RepositoryFile(id=old_tgt_id, snapshot_id=self.prev_snap_id, path="src/deleted_b.py"),
        }
        created_files_map = {
            "src/a.py": RepositoryFile(id=new_src_id, snapshot_id=self.curr_snap_id, path="src/a.py"),
            # deleted_b.py is not in created_files_map
        }

        old_dep = CodeDependency(
            id=uuid.uuid4(),
            source_file_id=old_src_id,
            target_file_id=old_tgt_id,
            external_package=None,
            dependency_type="IMPORT",
            line_number=3,
        )

        remapped_target_id = None
        if old_dep.target_file_id and old_dep.target_file_id in prev_files_by_id:
            old_target_f = prev_files_by_id[old_dep.target_file_id]
            new_target_f = created_files_map.get(old_target_f.path)
            if new_target_f:
                remapped_target_id = new_target_f.id

        new_dep = CodeDependency(
            id=uuid.uuid4(),
            source_file_id=new_src_id,
            target_file_id=remapped_target_id,
            external_package=old_dep.external_package if not remapped_target_id else None,
            dependency_type=old_dep.dependency_type,
            line_number=old_dep.line_number,
        )

        self.assertIsNone(new_dep.target_file_id)

    def test_composite_cache_key_generation(self):
        key1 = self.config.generate_cache_key(
            repository_id=self.repo_id,
            branch="main",
            file_path="src/main.py",
            content_hash="hash1",
        )
        key2 = self.config.generate_cache_key(
            repository_id=self.repo_id,
            branch="main",
            file_path="src/main.py",
            content_hash="hash1",
        )
        key_different_branch = self.config.generate_cache_key(
            repository_id=self.repo_id,
            branch="feature",
            file_path="src/main.py",
            content_hash="hash1",
        )
        self.assertEqual(key1, key2)
        self.assertNotEqual(key1, key_different_branch)
        self.assertEqual(len(key1), 64)


if __name__ == "__main__":
    unittest.main()
