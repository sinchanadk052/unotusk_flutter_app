import sys
import unittest
import uuid
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT))

if "httpx" not in sys.modules:
    sys.modules["httpx"] = MagicMock()


from apps.api.src.models.dependency import CodeDependency
from apps.api.src.models.enums import DependencyType
from apps.api.src.models.file import RepositoryFile
from apps.api.src.models.project import Project
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.schemas.graph import (
    CircularHotspot,
    GraphEdge,
    GraphEdgeType,
    GraphNode,
    GraphNodeType,
    GraphResponse,
)
from apps.api.src.services.graph_service import GraphService


class TestGraphServiceHotspotsCycles(unittest.IsolatedAsyncioTestCase):
    def test_empty_graph_no_cycles(self):
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots([], {})
        self.assertEqual(len(hotspots), 0)
        self.assertEqual(len(cycles), 0)

    def test_single_node_no_cycle(self):
        nodes = {"n1": GraphNode(id="n1", type=GraphNodeType.FILE, label="n1.py")}
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots([], nodes)
        self.assertEqual(len(hotspots), 0)
        self.assertEqual(len(cycles), 0)

    def test_acyclic_edge_no_cycle(self):
        nodes = {
            "n1": GraphNode(id="n1", type=GraphNodeType.FILE, label="n1.py"),
            "n2": GraphNode(id="n2", type=GraphNodeType.FILE, label="n2.py"),
        }
        edges = [
            GraphEdge(id="e1", source="n1", target="n2", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 0)
        self.assertEqual(len(cycles), 0)

    def test_self_loop_detected(self):
        nodes = {"n1": GraphNode(id="n1", type=GraphNodeType.FILE, label="self.py")}
        edges = [
            GraphEdge(id="e1", source="n1", target="n1", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 1)
        self.assertEqual(hotspots[0].size, 1)
        self.assertEqual(hotspots[0].cycle_path, ["n1", "n1"])

    def test_two_node_cycle_detected(self):
        nodes = {
            "n1": GraphNode(id="n1", type=GraphNodeType.FILE, label="a.py"),
            "n2": GraphNode(id="n2", type=GraphNodeType.FILE, label="b.py"),
        }
        edges = [
            GraphEdge(id="e1", source="n1", target="n2", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e2", source="n2", target="n1", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 1)
        self.assertEqual(hotspots[0].size, 2)
        self.assertIn("n1", hotspots[0].node_ids)
        self.assertIn("n2", hotspots[0].node_ids)
        self.assertEqual(hotspots[0].cycle_path[0], hotspots[0].cycle_path[-1])

    def test_multi_node_cycle_detected(self):
        nodes = {
            "n1": GraphNode(id="n1", type=GraphNodeType.FILE, label="a.py"),
            "n2": GraphNode(id="n2", type=GraphNodeType.FILE, label="b.py"),
            "n3": GraphNode(id="n3", type=GraphNodeType.FILE, label="c.py"),
        }
        edges = [
            GraphEdge(id="e1", source="n1", target="n2", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e2", source="n2", target="n3", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e3", source="n3", target="n1", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 1)
        self.assertEqual(hotspots[0].size, 3)
        self.assertEqual(len(hotspots[0].cycle_path), 4)  # n1 -> n2 -> n3 -> n1
        self.assertEqual(hotspots[0].cycle_path[0], hotspots[0].cycle_path[-1])

    def test_independent_sccs_detected(self):
        nodes = {
            "a": GraphNode(id="a", type=GraphNodeType.FILE, label="a.py"),
            "b": GraphNode(id="b", type=GraphNodeType.FILE, label="b.py"),
            "c": GraphNode(id="c", type=GraphNodeType.FILE, label="c.py"),
            "d": GraphNode(id="d", type=GraphNodeType.FILE, label="d.py"),
        }
        edges = [
            GraphEdge(id="e1", source="a", target="b", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e2", source="b", target="a", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e3", source="c", target="d", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e4", source="d", target="c", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 2)
        scc_sizes = {h.size for h in hotspots}
        self.assertEqual(scc_sizes, {2})

    def test_diamond_graph_acyclic_no_cycles(self):
        nodes = {
            "a": GraphNode(id="a", type=GraphNodeType.FILE, label="a.py"),
            "b": GraphNode(id="b", type=GraphNodeType.FILE, label="b.py"),
            "c": GraphNode(id="c", type=GraphNodeType.FILE, label="c.py"),
            "d": GraphNode(id="d", type=GraphNodeType.FILE, label="d.py"),
        }
        edges = [
            GraphEdge(id="e1", source="a", target="b", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e2", source="a", target="c", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e3", source="b", target="d", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="e4", source="c", target="d", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 0)
        self.assertEqual(len(cycles), 0)

    def test_severity_ranking_ordering(self):
        # Component 1: 2 nodes
        # Component 2: 4 nodes with higher coupling
        nodes = {
            "a1": GraphNode(id="a1", type=GraphNodeType.FILE, label="a1.py"),
            "a2": GraphNode(id="a2", type=GraphNodeType.FILE, label="a2.py"),
            "b1": GraphNode(id="b1", type=GraphNodeType.FILE, label="b1.py"),
            "b2": GraphNode(id="b2", type=GraphNodeType.FILE, label="b2.py"),
            "b3": GraphNode(id="b3", type=GraphNodeType.FILE, label="b3.py"),
            "b4": GraphNode(id="b4", type=GraphNodeType.FILE, label="b4.py"),
        }
        edges = [
            GraphEdge(id="ea1", source="a1", target="a2", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="ea2", source="a2", target="a1", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="eb1", source="b1", target="b2", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="eb2", source="b2", target="b3", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="eb3", source="b3", target="b4", type=GraphEdgeType.DEPENDS_ON),
            GraphEdge(id="eb4", source="b4", target="b1", type=GraphEdgeType.DEPENDS_ON),
        ]
        hotspots, cycles, in_deg, out_deg = GraphService.detect_scc_and_circular_hotspots(edges, nodes)
        self.assertEqual(len(hotspots), 2)
        # Larger component should be ranked first
        self.assertGreater(hotspots[0].severity_score, hotspots[1].severity_score)
        self.assertEqual(hotspots[0].size, 4)
        self.assertEqual(hotspots[1].size, 2)

    @patch("apps.api.src.services.repository_service.RepositoryService._verify_project_access", new_callable=AsyncMock)
    @patch("apps.api.src.services.repository_service.RepositoryService._get_latest_snapshot", new_callable=AsyncMock)
    async def test_full_get_project_graph_with_mocks(self, mock_get_snap, mock_verify):
        session = AsyncMock()
        user_id = uuid.uuid4()
        project_id = uuid.uuid4()
        snapshot_id = uuid.uuid4()

        mock_project = Project(id=project_id, organization_id=uuid.uuid4(), name="Test Project")
        mock_verify.return_value = mock_project

        mock_snap = RepositorySnapshot(id=snapshot_id, repository_id=uuid.uuid4())
        mock_get_snap.return_value = mock_snap

        f1_id = uuid.uuid4()
        f2_id = uuid.uuid4()
        f3_id = uuid.uuid4()

        f1 = RepositoryFile(id=f1_id, snapshot_id=snapshot_id, path="src/a.py", filename="a.py", extension=".py", language="Python", size_bytes=100, content_hash="h1", is_binary=False, is_generated=False, is_test=False, line_count=10, parser_supported=True)
        f2 = RepositoryFile(id=f2_id, snapshot_id=snapshot_id, path="src/b.py", filename="b.py", extension=".py", language="Python", size_bytes=100, content_hash="h2", is_binary=False, is_generated=False, is_test=False, line_count=10, parser_supported=True)
        f3 = RepositoryFile(id=f3_id, snapshot_id=snapshot_id, path="src/c.py", filename="c.py", extension=".py", language="Python", size_bytes=100, content_hash="h3", is_binary=False, is_generated=False, is_test=False, line_count=10, parser_supported=True)

        d1 = CodeDependency(id=uuid.uuid4(), source_file_id=f1_id, target_file_id=f2_id, dependency_type=DependencyType.IMPORT, line_number=1)
        d2 = CodeDependency(id=uuid.uuid4(), source_file_id=f2_id, target_file_id=f3_id, dependency_type=DependencyType.IMPORT, line_number=1)
        d3 = CodeDependency(id=uuid.uuid4(), source_file_id=f3_id, target_file_id=f1_id, dependency_type=DependencyType.IMPORT, line_number=1)

        mock_services_scalars = MagicMock()
        mock_services_scalars.all.return_value = []
        mock_services_res = MagicMock()
        mock_services_res.scalars.return_value = mock_services_scalars

        mock_repo_res = MagicMock()
        mock_repo_res.scalar_one_or_none.return_value = None

        mock_files_scalars = MagicMock()
        mock_files_scalars.all.return_value = [f1, f2, f3]
        mock_files_res = MagicMock()
        mock_files_res.scalars.return_value = mock_files_scalars

        mock_syms_scalars = MagicMock()
        mock_syms_scalars.all.return_value = []
        mock_syms_res = MagicMock()
        mock_syms_res.scalars.return_value = mock_syms_scalars

        mock_deps_scalars = MagicMock()
        mock_deps_scalars.all.return_value = [d1, d2, d3]
        mock_deps_res = MagicMock()
        mock_deps_res.scalars.return_value = mock_deps_scalars

        session.execute = AsyncMock(side_effect=[
            mock_services_res,
            mock_files_res,
            mock_repo_res,
            mock_syms_res,
            mock_deps_res,
        ])

        response: GraphResponse = await GraphService.get_project_graph(session, user_id, project_id)

        self.assertGreaterEqual(len(response.circular_dependencies), 1)
        self.assertGreaterEqual(len(response.circular_hotspots), 1)
        self.assertIsInstance(response.circular_hotspots[0], CircularHotspot)
        self.assertEqual(response.circular_hotspots[0].size, 3)
        self.assertIn("src/a.py", response.circular_hotspots[0].participating_files)


if __name__ == "__main__":
    unittest.main()
