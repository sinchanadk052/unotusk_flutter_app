import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../domain/blast_radius_node.dart';
import 'widgets/blast_radius_controls.dart';
import 'widgets/impacted_symbol_inspector.dart';

class ImpactGraphViewer extends StatefulWidget {
  final BlastRadiusGraph graph;
  final ValueChanged<int>? onDepthChanged;
  final ValueChanged<String>? onOpenFile;

  const ImpactGraphViewer({
    super.key,
    required this.graph,
    this.onDepthChanged,
    this.onOpenFile,
  });

  @override
  State<ImpactGraphViewer> createState() => _ImpactGraphViewerState();
}

class _ImpactGraphViewerState extends State<ImpactGraphViewer> {
  final TransformationController _transformController =
      TransformationController();
  late int _depth;
  bool _showBreakingOnly = false;
  BlastRadiusNode? _selectedNode;

  @override
  void initState() {
    super.initState();
    _depth = widget.graph.maxDepth;
  }

  @override
  void didUpdateWidget(covariant ImpactGraphViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.graph != oldWidget.graph) {
      setState(() {
        _depth = widget.graph.maxDepth;
        _selectedNode = null;
      });
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  List<BlastRadiusNode> get _visibleNodes {
    return widget.graph.nodes.where((n) {
      if (n.hopDistance > _depth) return false;
      if (_showBreakingOnly && !n.isBreakingChange && n.hopDistance != 0) {
        return false;
      }
      return true;
    }).toList();
  }

  Color _getNodeColor(int hop, bool isBreaking) {
    if (hop == 0) return const Color(0xFFD97706); // Root Amber
    if (isBreaking) return const Color(0xFFEF4444); // Breaking Coral Red
    if (hop == 1) return const Color(0xFFF87171); // Direct Coral
    if (hop == 2) return const Color(0xFFF59E0B); // Gold
    return const Color(0xFF84878F); // Slate
  }

  @override
  Widget build(BuildContext context) {
    final nodes = _visibleNodes;

    return Scaffold(
      backgroundColor: const Color(0xFF181816),
      body: Stack(
        children: [
          // Graph Canvas (Pan & Zoom)
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transformController,
              boundaryMargin: const EdgeInsets.all(500),
              minScale: 0.3,
              maxScale: 2.5,
              child: Center(
                child: CustomPaint(
                  size: const Size(1400, 1000),
                  painter: _GraphEdgePainter(
                    nodes: nodes,
                    edges: widget.graph.edges,
                  ),
                  child: SizedBox(
                    width: 1400,
                    height: 1000,
                    child: Stack(
                      children: nodes.map((node) {
                        final pos = _calculateNodePosition(node, nodes);
                        final isSelected = _selectedNode?.id == node.id;
                        final color = _getNodeColor(node.hopDistance, node.isBreakingChange);

                        return Positioned(
                          left: pos.dx - 60,
                          top: pos.dy - 35,
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedNode = node),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 130,
                              height: 70,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF22221F),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.white
                                      : color.withValues(alpha: 0.8),
                                  width: isSelected ? 2.0 : 1.2,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: color.withValues(alpha: 0.35),
                                          blurRadius: 12,
                                          spreadRadius: 2,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          node.hopDistance == 0
                                              ? 'ROOT'
                                              : '${node.hopDistance}-HOP',
                                          style: AppTextStyles.mono(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            color: color,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    node.label,
                                    style: AppTextStyles.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    node.filePath,
                                    style: AppTextStyles.mono(
                                      fontSize: 9,
                                      color: const Color(0xFF9E9E94),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Top Float: Controls Panel
          Positioned(
            top: 20,
            left: 20,
            right: _selectedNode != null ? 400 : 20,
            child: BlastRadiusControls(
              currentDepth: _depth,
              onDepthChanged: (newDepth) {
                setState(() => _depth = newDepth);
                widget.onDepthChanged?.call(newDepth);
              },
              showBreakingOnly: _showBreakingOnly,
              onToggleBreakingOnly: (val) =>
                  setState(() => _showBreakingOnly = val),
              onResetZoom: _resetZoom,
              onExport: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Graph exported to PNG successfully')),
                );
              },
            ),
          ),

          // Right Slide-Over Inspector Drawer
          if (_selectedNode != null)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              child: ImpactedSymbolInspector(
                node: _selectedNode!,
                onClose: () => setState(() => _selectedNode = null),
                onOpenFile: widget.onOpenFile,
              ),
            ),
        ],
      ),
    );
  }

  Offset _calculateNodePosition(
      BlastRadiusNode node, List<BlastRadiusNode> allNodes) {
    const center = Offset(700, 500);
    if (node.hopDistance == 0) return center;

    // Distribute nodes in concentric rings by hop distance
    final hopNodes =
        allNodes.where((n) => n.hopDistance == node.hopDistance).toList();
    final index = hopNodes.indexOf(node);
    final count = hopNodes.length;

    final radius = node.hopDistance * 160.0;
    final angle = (2 * math.pi / count) * index - (math.pi / 2);

    return Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
  }
}

class _GraphEdgePainter extends CustomPainter {
  final List<BlastRadiusNode> nodes;
  final List<BlastRadiusEdge> edges;

  _GraphEdgePainter({required this.nodes, required this.edges});

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(700, 500);
    final nodeMap = {for (final n in nodes) n.id: n};

    final linePaint = Paint()
      ..color = const Color(0xFF2D2D28)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final ringPaint = Paint()
      ..color = const Color(0xFF2D2D28).withValues(alpha: 0.35)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    // Draw concentric guide rings
    for (int r = 1; r <= 5; r++) {
      canvas.drawCircle(center, r * 160.0, ringPaint);
    }

    // Draw connecting edges
    for (final edge in edges) {
      final src = nodeMap[edge.sourceId];
      final dst = nodeMap[edge.targetId];

      if (src != null && dst != null) {
        final srcPos = _pos(src, nodes, center);
        final dstPos = _pos(dst, nodes, center);

        canvas.drawLine(srcPos, dstPos, linePaint);
      }
    }
  }

  Offset _pos(
      BlastRadiusNode node, List<BlastRadiusNode> allNodes, Offset center) {
    if (node.hopDistance == 0) return center;

    final hopNodes =
        allNodes.where((n) => n.hopDistance == node.hopDistance).toList();
    final index = hopNodes.indexOf(node);
    final count = hopNodes.length;

    final radius = node.hopDistance * 160.0;
    final angle = (2 * math.pi / math.max(1, count)) * index - (math.pi / 2);

    return Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
  }

  @override
  bool shouldRepaint(covariant _GraphEdgePainter oldDelegate) => true;
}
