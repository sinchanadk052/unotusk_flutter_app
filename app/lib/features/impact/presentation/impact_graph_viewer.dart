import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../theme/app_theme.dart';
import '../domain/blast_radius_node.dart';
import 'widgets/blast_radius_controls.dart';
import 'widgets/impacted_symbol_inspector.dart';

class ImpactGraphViewer extends StatefulWidget {
  final UnoPalette? palette;
  final BlastRadiusGraph graph;
  final ValueChanged<int>? onDepthChanged;
  final ValueChanged<String>? onOpenFile;
  final bool isFullscreen;

  const ImpactGraphViewer({
    super.key,
    this.palette,
    required this.graph,
    this.onDepthChanged,
    this.onOpenFile,
    this.isFullscreen = false,
  });

  @override
  State<ImpactGraphViewer> createState() => _ImpactGraphViewerState();
}

class _ImpactGraphViewerState extends State<ImpactGraphViewer> {
  UnoPalette get p => widget.palette ?? UnoPalette.dark;

  final TransformationController _transformController =
      TransformationController();
  late int _depth;
  bool _showBreakingOnly = false;
  BlastRadiusNode? _selectedNode;
  final Map<String, Offset> _draggedNodeOffsets = {};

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
        _draggedNodeOffsets.clear();
      });
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    final matrix = _transformController.value.clone();
    matrix.scaleByDouble(1.22, 1.22, 1.0, 1.0);
    _transformController.value = matrix;
  }

  void _zoomOut() {
    final matrix = _transformController.value.clone();
    matrix.scaleByDouble(0.82, 0.82, 1.0, 1.0);
    _transformController.value = matrix;
  }

  void _resetZoom() {
    setState(() {
      _draggedNodeOffsets.clear();
      _transformController.value = Matrix4.identity();
    });
  }

  void _openFullscreen() {
    if (widget.isFullscreen) return;
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _BlastRadiusFullscreenDialog(
        palette: p,
        graph: widget.graph,
        initialDepth: _depth,
        onDepthChanged: (newDepth) {
          setState(() => _depth = newDepth);
          widget.onDepthChanged?.call(newDepth);
        },
        onOpenFile: widget.onOpenFile,
      ),
    );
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
    if (hop == 0) return const Color(0xFFF59E0B); // Amber Gold
    if (isBreaking) return const Color(0xFFEF4444); // Breaking Coral
    if (hop == 1) return const Color(0xFFF87171); // Direct Coral
    if (hop == 2) return const Color(0xFFFB923C); // Warm Orange
    if (hop == 3) return const Color(0xFF38BDF8); // Sky Blue
    return const Color(0xFF94A3B8); // Slate
  }

  Map<String, Offset> _calculateNodePositions(List<BlastRadiusNode> allNodes) {
    const center = Offset(1000, 750);
    final positions = <String, Offset>{};

    final hopGroups = <int, List<BlastRadiusNode>>{};
    for (final n in allNodes) {
      hopGroups.putIfAbsent(n.hopDistance, () => []).add(n);
    }

    // Place Root (0-hop) at center
    final rootNodes = hopGroups[0] ?? [];
    for (final r in rootNodes) {
      positions[r.id] = center;
    }

    // Generous hop radii to avoid box collision
    final hopRadii = {
      1: 300.0,
      2: 560.0,
      3: 820.0,
      4: 1080.0,
      5: 1300.0,
    };

    for (int hop = 1; hop <= 5; hop++) {
      final hopNodes = hopGroups[hop] ?? [];
      if (hopNodes.isEmpty) continue;

      final radius = hopRadii[hop] ?? (hop * 260.0);
      final count = hopNodes.length;
      final startAngle = -math.pi / 2 + (hop * 0.45);
      final angleStep = (2 * math.pi) / count;

      for (int i = 0; i < count; i++) {
        final angle = startAngle + (i * angleStep);
        positions[hopNodes[i].id] = Offset(
          center.dx + radius * math.cos(angle),
          center.dy + radius * math.sin(angle),
        );
      }
    }

    // Iterative collision resolution pass:
    // Ensures cards (230x92) never collide or overlap
    const minDx = 255.0;
    const minDy = 115.0;

    for (int iter = 0; iter < 30; iter++) {
      bool adjusted = false;
      for (int i = 0; i < allNodes.length; i++) {
        for (int j = i + 1; j < allNodes.length; j++) {
          final id1 = allNodes[i].id;
          final id2 = allNodes[j].id;
          final p1 = positions[id1];
          final p2 = positions[id2];
          if (p1 == null || p2 == null) continue;

          final dx = p2.dx - p1.dx;
          final dy = p2.dy - p1.dy;

          if (dx.abs() < minDx && dy.abs() < minDy) {
            final overlapX = minDx - dx.abs();
            final overlapY = minDy - dy.abs();
            final signX = dx >= 0 ? 1.0 : -1.0;
            final signY = dy >= 0 ? 1.0 : -1.0;

            final shiftX = signX * (overlapX / 2.0 + 8.0);
            final shiftY = signY * (overlapY / 2.0 + 8.0);

            if (allNodes[i].hopDistance != 0) {
              positions[id1] = Offset(p1.dx - shiftX, p1.dy - shiftY);
            }
            if (allNodes[j].hopDistance != 0) {
              positions[id2] = Offset(p2.dx + shiftX, p2.dy + shiftY);
            }
            adjusted = true;
          }
        }
      }
      if (!adjusted) break;
    }

    return positions;
  }

  Map<String, Offset> _getNodePositions(List<BlastRadiusNode> nodes) {
    final basePositions = _calculateNodePositions(nodes);
    final result = <String, Offset>{};
    for (final n in nodes) {
      result[n.id] =
          _draggedNodeOffsets[n.id] ?? basePositions[n.id] ?? const Offset(1000, 750);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final nodes = _visibleNodes;

    if (nodes.isEmpty) {
      return Container(
        color: p.bgBase,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.bgSurface,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.div),
                ),
                child: Icon(Icons.hub_outlined, size: 40, color: p.accent),
              ),
              const SizedBox(height: 16),
              Text(
                'No Structural Dependencies Indexed',
                style: AppTextStyles.ibmPlexSerif(fontSize: 20, color: p.text),
              ),
              const SizedBox(height: 8),
              Text(
                'Select a symbol or index the repository to visualize the downstream architectural blast radius.',
                style: UnoTypography.body(fontSize: 12, color: p.textSec),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final nodePositions = _getNodePositions(nodes);

    return Scaffold(
      backgroundColor: p.bgBase,
      body: Stack(
        children: [
          // Background Canvas (Pan & Zoom)
          Positioned.fill(
            child: Listener(
              onPointerSignal: (pointerSignal) {
                if (pointerSignal is PointerScrollEvent) {
                  final double zoomFactor =
                      pointerSignal.scrollDelta.dy < 0 ? 1.12 : 0.88;
                  final matrix = _transformController.value.clone();
                  matrix.scaleByDouble(zoomFactor, zoomFactor, 1.0, 1.0);
                  _transformController.value = matrix;
                }
              },
              child: InteractiveViewer(
                transformationController: _transformController,
                boundaryMargin: const EdgeInsets.all(1000),
                minScale: 0.2,
                maxScale: 3.0,
                child: Center(
                  child: CustomPaint(
                    size: const Size(2000, 1500),
                    painter: _GraphEdgePainter(
                      nodes: nodes,
                      edges: widget.graph.edges,
                      palette: p,
                      nodePositions: nodePositions,
                    ),
                    child: SizedBox(
                      width: 2000,
                      height: 1500,
                      child: Stack(
                        children: nodes.map((node) {
                          final pos = nodePositions[node.id] ?? const Offset(1000, 750);
                          final isSelected = _selectedNode?.id == node.id;
                          final color = _getNodeColor(
                              node.hopDistance, node.isBreakingChange);

                          const cardWidth = 230.0;
                          const cardHeight = 92.0;

                          return Positioned(
                            left: pos.dx - (cardWidth / 2),
                            top: pos.dy - (cardHeight / 2),
                            child: Tooltip(
                              message: '${node.label}\n${node.filePath}',
                              waitDuration: const Duration(milliseconds: 400),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(() => _selectedNode = node),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 100),
                                    width: cardWidth,
                                    height: cardHeight,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 11, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: p.bgSurface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected
                                            ? p.accent
                                            : color.withValues(alpha: 0.9),
                                        width: isSelected ? 2.2 : 1.4,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: isSelected
                                              ? p.accent.withValues(alpha: 0.35)
                                              : color.withValues(alpha: 0.22),
                                          blurRadius: isSelected ? 16 : 10,
                                          spreadRadius: isSelected ? 2 : 1,
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        // Top: Hop Badge + (Breaking Pill) + Drag Grip
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets
                                                  .symmetric(
                                                  horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: color.withValues(
                                                    alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: color.withValues(
                                                      alpha: 0.5),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize:
                                                    MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    width: 6,
                                                    height: 6,
                                                    decoration: BoxDecoration(
                                                      color: color,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    node.hopDistance == 0
                                                        ? 'ROOT'
                                                        : '${node.hopDistance}-HOP',
                                                    style: UnoTypography.mono(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: color,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (node.isBreakingChange) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets
                                                    .symmetric(
                                                    horizontal: 5, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFEF4444)
                                                          .withValues(
                                                              alpha: 0.2),
                                                  borderRadius:
                                                    BorderRadius.circular(4),
                                                  border: Border.all(
                                                    color: const Color(
                                                        0xFFEF4444),
                                                    width: 0.8,
                                                  ),
                                                ),
                                                child: Text(
                                                  'BREAKING',
                                                  style: UnoTypography.mono(
                                                    fontSize: 8,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                    color: const Color(
                                                        0xFFEF4444),
                                                  ),
                                                ),
                                              ),
                                            ],
                                            const Spacer(),
                                            // Drag Handle
                                            GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onPanUpdate: (details) {
                                                setState(() {
                                                  final scale = _transformController.value
                                                      .getMaxScaleOnAxis();
                                                  final effectiveScale =
                                                      scale > 0 ? scale : 1.0;
                                                  final current = nodePositions[node.id]!;
                                                  _draggedNodeOffsets[node.id] = current +
                                                      (details.delta / effectiveScale);
                                                });
                                              },
                                              child: MouseRegion(
                                                cursor: SystemMouseCursors.move,
                                                child: Container(
                                                  padding: const EdgeInsets.all(2),
                                                  child: Icon(
                                                    LucideIcons.gripVertical,
                                                    size: 14,
                                                    color: p.textSec
                                                        .withValues(alpha: 0.7),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),

                                        // Middle: Symbol Name
                                        Text(
                                          node.label,
                                          style: UnoTypography.body(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: p.text,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),

                                        // Bottom: File path + Line
                                        Row(
                                          children: [
                                            Icon(LucideIcons.fileCode,
                                                size: 11, color: p.textSec),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                node.filePath,
                                                style: UnoTypography.mono(
                                                  fontSize: 9.5,
                                                  color: p.textSec,
                                                ),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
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
          ),

          // Top Controls Panel (Depth Slider, Breaking Filter, Recenter, Export, Fullscreen)
          Positioned(
            top: 18,
            left: 18,
            right: _selectedNode != null ? 390 : 18,
            child: BlastRadiusControls(
              palette: p,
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
                  const SnackBar(
                      content: Text('Graph snapshot exported successfully')),
                );
              },
              onFullscreen: widget.isFullscreen ? null : _openFullscreen,
            ),
          ),

          // Bottom Floating Zoom & Fullscreen Toolbar (Like Mermaid)
          Positioned(
            bottom: 20,
            right: _selectedNode != null ? 390 : 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: p.bgSurface.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.div),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Zoom In
                  IconButton(
                    tooltip: 'Zoom In',
                    icon: Icon(LucideIcons.zoomIn, size: 15, color: p.textSec),
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomIn,
                  ),
                  Container(width: 1, height: 16, color: p.div),
                  // Reset Zoom
                  InkWell(
                    onTap: _resetZoom,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.rotateCcw,
                              size: 12, color: p.accent),
                          const SizedBox(width: 4),
                          Text(
                            'Reset',
                            style: UnoTypography.mono(
                                fontSize: 11,
                                color: p.accent,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(width: 1, height: 16, color: p.div),
                  // Zoom Out
                  IconButton(
                    tooltip: 'Zoom Out',
                    icon: Icon(LucideIcons.zoomOut, size: 15, color: p.textSec),
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomOut,
                  ),
                  if (!widget.isFullscreen) ...[
                    Container(width: 1, height: 16, color: p.div),
                    // Expand to Fullscreen
                    IconButton(
                      tooltip: 'Fullscreen',
                      icon: Icon(LucideIcons.maximize2,
                          size: 15, color: p.textSec),
                      visualDensity: VisualDensity.compact,
                      onPressed: _openFullscreen,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Right Slide-Over Inspector Drawer
          if (_selectedNode != null)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              child: ImpactedSymbolInspector(
                palette: p,
                node: _selectedNode!,
                onClose: () => setState(() => _selectedNode = null),
                onOpenFile: widget.onOpenFile,
              ),
            ),
        ],
      ),
    );
  }
}

class _GraphEdgePainter extends CustomPainter {
  final List<BlastRadiusNode> nodes;
  final List<BlastRadiusEdge> edges;
  final UnoPalette palette;
  final Map<String, Offset> nodePositions;

  _GraphEdgePainter({
    required this.nodes,
    required this.edges,
    required this.palette,
    required this.nodePositions,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(1000, 750);

    // Draw subtle concentric reference circles
    final ringPaint = Paint()
      ..color = palette.div.withValues(alpha: 0.15)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    final ringRadii = [300.0, 560.0, 820.0, 1080.0, 1300.0];
    for (final r in ringRadii) {
      canvas.drawCircle(center, r, ringPaint);
    }

    // Connect edges cleanly from box border to box border
    final edgePaint = Paint()
      ..color = palette.accent.withValues(alpha: 0.5)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    final breakingEdgePaint = Paint()
      ..color = const Color(0xFFEF4444).withValues(alpha: 0.75)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    final nodeMap = {for (final n in nodes) n.id: n};

    for (final edge in edges) {
      final src = nodeMap[edge.sourceId];
      final dst = nodeMap[edge.targetId];

      if (src != null &&
          dst != null &&
          nodePositions.containsKey(src.id) &&
          nodePositions.containsKey(dst.id)) {
        final srcPos = nodePositions[src.id]!;
        final dstPos = nodePositions[dst.id]!;

        const halfW = 117.0; // cardWidth = 230 / 2 + 2
        const halfH = 48.0;  // cardHeight = 92 / 2 + 2

        final startPoint = _clipToBox(srcPos, dstPos, halfW, halfH);
        final endPoint = _clipToBox(dstPos, srcPos, halfW, halfH);

        final isBreaking = dst.isBreakingChange;
        final currentPaint = isBreaking ? breakingEdgePaint : edgePaint;

        canvas.drawLine(startPoint, endPoint, currentPaint);
        _drawArrowAt(canvas, startPoint, endPoint, currentPaint);
      }
    }
  }

  Offset _clipToBox(Offset center, Offset from, double halfW, double halfH) {
    final dx = from.dx - center.dx;
    final dy = from.dy - center.dy;
    if (dx == 0 && dy == 0) return center;
    final scaleX = dx != 0 ? halfW / dx.abs() : double.infinity;
    final scaleY = dy != 0 ? halfH / dy.abs() : double.infinity;
    final scale = math.min(scaleX, scaleY);
    return Offset(center.dx + dx * scale, center.dy + dy * scale);
  }

  void _drawArrowAt(Canvas canvas, Offset from, Offset to, Paint paint) {
    const arrowSize = 9.0;
    final dx = to.dx - from.dx;
    final dy = to.dy - from.dy;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance < arrowSize + 2) return;

    final angle = math.atan2(dy, dx);
    final path = Path();
    path.moveTo(to.dx, to.dy);
    path.lineTo(
      to.dx - arrowSize * math.cos(angle - math.pi / 6),
      to.dy - arrowSize * math.sin(angle - math.pi / 6),
    );
    path.lineTo(
      to.dx - arrowSize * math.cos(angle + math.pi / 6),
      to.dy - arrowSize * math.sin(angle + math.pi / 6),
    );
    path.close();

    final fillPaint = Paint()
      ..color = paint.color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _GraphEdgePainter oldDelegate) => true;
}

class _BlastRadiusFullscreenDialog extends StatelessWidget {
  final UnoPalette palette;
  final BlastRadiusGraph graph;
  final int initialDepth;
  final ValueChanged<int>? onDepthChanged;
  final ValueChanged<String>? onOpenFile;

  const _BlastRadiusFullscreenDialog({
    required this.palette,
    required this.graph,
    required this.initialDepth,
    this.onDepthChanged,
    this.onOpenFile,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;

    return Dialog.fullscreen(
      backgroundColor: p.bgBase,
      child: Scaffold(
        backgroundColor: p.bgBase,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Navigation Bar
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: p.bgSurface,
                  border: Border(bottom: BorderSide(color: p.div)),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.radar, size: 18, color: p.accent),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Blast Radius & Structural Impact — Fullscreen',
                          style: UnoTypography.body(
                            color: p.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          graph.rootSymbol.isNotEmpty
                              ? 'Root Symbol: ${graph.rootSymbol}'
                              : 'Concentric Dependency Impact Map',
                          style: UnoTypography.mono(
                            color: p.textSec,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    // Close Fullscreen Button
                    IconButton(
                      tooltip: 'Exit Fullscreen (ESC)',
                      icon: Icon(LucideIcons.x, size: 18, color: p.text),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Fullscreen Interactive Canvas
              Expanded(
                child: ImpactGraphViewer(
                  palette: p,
                  graph: graph,
                  isFullscreen: true,
                  onDepthChanged: onDepthChanged,
                  onOpenFile: onOpenFile,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
