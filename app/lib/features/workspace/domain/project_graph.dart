class ProjectGraphNode {
  final String id;
  final String type; // SERVICE, REPOSITORY, FILE, CLASS, FUNCTION, METHOD, EXTERNAL_PACKAGE, etc.
  final String label;
  final Map<String, dynamic> metadata;

  const ProjectGraphNode({
    required this.id,
    required this.type,
    required this.label,
    this.metadata = const {},
  });

  factory ProjectGraphNode.fromJson(Map<String, dynamic> json) {
    return ProjectGraphNode(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'UNKNOWN',
      label: json['label'] as String? ?? '',
      metadata: Map<String, dynamic>.from(json['metadata'] as Map? ?? {}),
    );
  }
}

class ProjectGraphEdge {
  final String id;
  final String source;
  final String target;
  final String type; // CONTAINS, DEFINES, DEPENDS_ON
  final Map<String, dynamic> metadata;

  const ProjectGraphEdge({
    required this.id,
    required this.source,
    required this.target,
    required this.type,
    this.metadata = const {},
  });

  factory ProjectGraphEdge.fromJson(Map<String, dynamic> json) {
    return ProjectGraphEdge(
      id: json['id'] as String? ?? '',
      source: json['source'] as String? ?? '',
      target: json['target'] as String? ?? '',
      type: json['type'] as String? ?? 'DEPENDS_ON',
      metadata: Map<String, dynamic>.from(json['metadata'] as Map? ?? {}),
    );
  }
}

class CircularHotspot {
  final String componentId;
  final int size;
  final double severityScore;
  final String severityLevel; // LOW, MEDIUM, HIGH, CRITICAL
  final List<String> cyclePath;
  final List<String> cycleLabels;
  final List<String> participatingFiles;
  final List<String> nodeIds;
  final List<String> edgeIds;

  const CircularHotspot({
    required this.componentId,
    required this.size,
    required this.severityScore,
    required this.severityLevel,
    this.cyclePath = const [],
    this.cycleLabels = const [],
    this.participatingFiles = const [],
    this.nodeIds = const [],
    this.edgeIds = const [],
  });

  factory CircularHotspot.fromJson(Map<String, dynamic> json) {
    return CircularHotspot(
      componentId: json['component_id'] as String? ?? '',
      size: json['size'] as int? ?? 0,
      severityScore: (json['severity_score'] as num?)?.toDouble() ?? 0.0,
      severityLevel: json['severity_level'] as String? ?? 'LOW',
      cyclePath: (json['cycle_path'] as List?)?.map((e) => e.toString()).toList() ?? [],
      cycleLabels: (json['cycle_labels'] as List?)?.map((e) => e.toString()).toList() ?? [],
      participatingFiles: (json['participating_files'] as List?)?.map((e) => e.toString()).toList() ?? [],
      nodeIds: (json['node_ids'] as List?)?.map((e) => e.toString()).toList() ?? [],
      edgeIds: (json['edge_ids'] as List?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class ProjectGraph {
  final List<ProjectGraphNode> nodes;
  final List<ProjectGraphEdge> edges;
  final String? snapshotId;
  final int totalNodes;
  final int totalEdges;
  final List<CircularHotspot> circularHotspots;
  final List<List<String>> circularDependencies;

  const ProjectGraph({
    this.nodes = const [],
    this.edges = const [],
    this.snapshotId,
    this.totalNodes = 0,
    this.totalEdges = 0,
    this.circularHotspots = const [],
    this.circularDependencies = const [],
  });

  factory ProjectGraph.fromJson(Map<String, dynamic> json) {
    final nodesList = (json['nodes'] as List?)
            ?.map((e) => ProjectGraphNode.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
    final edgesList = (json['edges'] as List?)
            ?.map((e) => ProjectGraphEdge.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
    final hotspotsList = (json['circular_hotspots'] as List?)
            ?.map((e) => CircularHotspot.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
    final cyclesList = (json['circular_dependencies'] as List?)
            ?.map((e) => (e as List).map((x) => x.toString()).toList())
            .toList() ??
        [];

    return ProjectGraph(
      nodes: nodesList,
      edges: edgesList,
      snapshotId: json['snapshot_id'] as String?,
      totalNodes: json['total_nodes'] as int? ?? nodesList.length,
      totalEdges: json['total_edges'] as int? ?? edgesList.length,
      circularHotspots: hotspotsList,
      circularDependencies: cyclesList,
    );
  }
}
