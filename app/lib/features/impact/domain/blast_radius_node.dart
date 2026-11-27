class BlastRadiusNode {
  final String id;
  final String label;
  final String filePath;
  final int? lineNumber;
  final String symbolType; // function, class, module, interface
  final int hopDistance; // 0 = root, 1 = direct, 2 = indirect, 3+ = cascade
  final bool isBreakingChange;
  final String? codeSnippet;
  final List<String> incomingEdges;
  final List<String> outgoingEdges;

  const BlastRadiusNode({
    required this.id,
    required this.label,
    required this.filePath,
    this.lineNumber,
    required this.symbolType,
    required this.hopDistance,
    this.isBreakingChange = false,
    this.codeSnippet,
    this.incomingEdges = const [],
    this.outgoingEdges = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'file_path': filePath,
        if (lineNumber != null) 'line_number': lineNumber,
        'symbol_type': symbolType,
        'hop_distance': hopDistance,
        'is_breaking_change': isBreakingChange,
        if (codeSnippet != null) 'code_snippet': codeSnippet,
        'incoming_edges': incomingEdges,
        'outgoing_edges': outgoingEdges,
      };

  factory BlastRadiusNode.fromJson(Map<String, dynamic> json) {
    return BlastRadiusNode(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      filePath: json['file_path'] as String? ?? '',
      lineNumber: json['line_number'] as int?,
      symbolType: json['symbol_type'] as String? ?? 'symbol',
      hopDistance: json['hop_distance'] as int? ?? 0,
      isBreakingChange: json['is_breaking_change'] as bool? ?? false,
      codeSnippet: json['code_snippet'] as String?,
      incomingEdges: (json['incoming_edges'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      outgoingEdges: (json['outgoing_edges'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class BlastRadiusEdge {
  final String sourceId;
  final String targetId;
  final String edgeType; // calls, imports, inherits, type_references
  final int? line;

  const BlastRadiusEdge({
    required this.sourceId,
    required this.targetId,
    required this.edgeType,
    this.line,
  });

  Map<String, dynamic> toJson() => {
        'source_id': sourceId,
        'target_id': targetId,
        'edge_type': edgeType,
        if (line != null) 'line': line,
      };

  factory BlastRadiusEdge.fromJson(Map<String, dynamic> json) {
    return BlastRadiusEdge(
      sourceId: json['source_id'] as String? ?? '',
      targetId: json['target_id'] as String? ?? '',
      edgeType: json['edge_type'] as String? ?? 'references',
      line: json['line'] as int?,
    );
  }
}

class BlastRadiusGraph {
  final String rootSymbol;
  final String rootFilePath;
  final int maxDepth;
  final List<BlastRadiusNode> nodes;
  final List<BlastRadiusEdge> edges;

  const BlastRadiusGraph({
    required this.rootSymbol,
    required this.rootFilePath,
    required this.maxDepth,
    required this.nodes,
    required this.edges,
  });

  int get directDependentsCount =>
      nodes.where((n) => n.hopDistance == 1).length;

  int get breakingChangesCount =>
      nodes.where((n) => n.isBreakingChange).length;

  Map<String, dynamic> toJson() => {
        'root_symbol': rootSymbol,
        'root_file_path': rootFilePath,
        'max_depth': maxDepth,
        'nodes': nodes.map((n) => n.toJson()).toList(),
        'edges': edges.map((e) => e.toJson()).toList(),
      };

  factory BlastRadiusGraph.fromJson(Map<String, dynamic> json) {
    return BlastRadiusGraph(
      rootSymbol: json['root_symbol'] as String? ?? '',
      rootFilePath: json['root_file_path'] as String? ?? '',
      maxDepth: json['max_depth'] as int? ?? 1,
      nodes: (json['nodes'] as List<dynamic>? ?? [])
          .map((n) => BlastRadiusNode.fromJson(Map<String, dynamic>.from(n as Map)))
          .toList(),
      edges: (json['edges'] as List<dynamic>? ?? [])
          .map((e) => BlastRadiusEdge.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  factory BlastRadiusGraph.empty({
    String rootSymbol = '',
    String rootFilePath = '',
    int maxDepth = 1,
  }) {
    return BlastRadiusGraph(
      rootSymbol: rootSymbol,
      rootFilePath: rootFilePath,
      maxDepth: maxDepth,
      nodes: const [],
      edges: const [],
    );
  }

  factory BlastRadiusGraph.sample() {
    return const BlastRadiusGraph(
      rootSymbol: 'PaymentService.processRefund()',
      rootFilePath: 'apps/api/src/services/payment_service.py',
      maxDepth: 3,
      nodes: [
        BlastRadiusNode(
          id: 'node-0',
          label: 'PaymentService.processRefund',
          filePath: 'apps/api/src/services/payment_service.py',
          lineNumber: 45,
          symbolType: 'method',
          hopDistance: 0,
          isBreakingChange: false,
          codeSnippet: 'def processRefund(order_id: str, amount: float):',
        ),
        BlastRadiusNode(
          id: 'node-1',
          label: 'RefundController.handlePost',
          filePath: 'apps/api/src/controllers/refund.py',
          lineNumber: 12,
          symbolType: 'function',
          hopDistance: 1,
          isBreakingChange: true,
          codeSnippet: 'payment_service.processRefund(req.order_id, req.amt)',
          incomingEdges: ['node-0'],
        ),
        BlastRadiusNode(
          id: 'node-2',
          label: 'WebhookListener.onStripeEvent',
          filePath: 'apps/api/src/webhooks/stripe.py',
          lineNumber: 88,
          symbolType: 'function',
          hopDistance: 2,
          isBreakingChange: false,
          incomingEdges: ['node-1'],
        ),
        BlastRadiusNode(
          id: 'node-3',
          label: 'LedgerService.recordAdjustment',
          filePath: 'apps/api/src/services/ledger.py',
          lineNumber: 104,
          symbolType: 'method',
          hopDistance: 2,
          isBreakingChange: true,
          incomingEdges: ['node-1'],
        ),
        BlastRadiusNode(
          id: 'node-4',
          label: 'AnalyticsDispatcher.logRefundEvent',
          filePath: 'apps/api/src/analytics/events.py',
          lineNumber: 33,
          symbolType: 'function',
          hopDistance: 3,
          isBreakingChange: false,
          incomingEdges: ['node-2'],
        ),
      ],
      edges: [
        BlastRadiusEdge(
          sourceId: 'node-0',
          targetId: 'node-1',
          edgeType: 'calls',
          line: 12,
        ),
        BlastRadiusEdge(
          sourceId: 'node-1',
          targetId: 'node-2',
          edgeType: 'dispatches',
          line: 88,
        ),
        BlastRadiusEdge(
          sourceId: 'node-1',
          targetId: 'node-3',
          edgeType: 'calls',
          line: 104,
        ),
        BlastRadiusEdge(
          sourceId: 'node-2',
          targetId: 'node-4',
          edgeType: 'publishes',
          line: 33,
        ),
      ],
    );
  }
}
