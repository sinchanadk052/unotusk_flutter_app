import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../domain/project_graph.dart';
import '../workspace_controller.dart';
import '../widgets/constellation_loader.dart';

class PositionedNode {
  final ProjectGraphNode node;
  final double x;
  final double y;

  const PositionedNode({
    required this.node,
    required this.x,
    required this.y,
  });
}

class PositionedNode3D {
  final ProjectGraphNode node;
  final double x;
  final double y;
  final double z;

  const PositionedNode3D({
    required this.node,
    required this.x,
    required this.y,
    required this.z,
  });
}

class ProjectedNode2D {
  final ProjectGraphNode node;
  final double screenX;
  final double screenY;
  final double depth;
  final double scale;

  const ProjectedNode2D({
    required this.node,
    required this.screenX,
    required this.screenY,
    required this.depth,
    required this.scale,
  });
}

class OntologyTab extends ConsumerStatefulWidget {
  final String projectId;

  const OntologyTab({
    super.key,
    required this.projectId,
  });

  @override
  ConsumerState<OntologyTab> createState() => _OntologyTabState();
}

class _OntologyTabState extends ConsumerState<OntologyTab> {
  bool _is3DMode = false;
  double _yaw = 0.45;
  double _pitch = 0.28;
  double _zoom = 1.0;

  String _searchQuery = '';
  String? _selectedTypeFilter;
  CircularHotspot? _selectedHotspot;
  bool _showHotspotsPanel = false;

  String? _hoveredNodeId;
  ProjectGraphNode? _selectedNode;

  final TextEditingController _searchController = TextEditingController();

  static const Map<String, Color> nodeTypeColors = {
    'SERVICE': Color(0xFF6EC8B8),
    'REPOSITORY': Color(0xFF5B8FF9),
    'FILE': Color(0xFFE8A455),
    'CLASS': Color(0xFFD4A843),
    'FUNCTION': Color(0xFFD4909A),
    'METHOD': Color(0xFFD4909A),
    'INTERFACE': Color(0xFFD4A843),
    'EXTERNAL_PACKAGE': Color(0xFFA89070),
    'TYPE': Color(0xFFA89070),
    'MODULE': Color(0xFFE8A455),
  };

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _getNodeColor(String type) {
    return nodeTypeColors[type.toUpperCase()] ?? const Color(0xFF6EC8B8);
  }

  int _getTier(String type) {
    switch (type.toUpperCase()) {
      case 'SERVICE':
        return 0;
      case 'REPOSITORY':
        return 1;
      case 'FILE':
      case 'MODULE':
        return 2;
      default:
        return 3;
    }
  }

  bool _isNodeMatching(ProjectGraphNode node) {
    if (_selectedTypeFilter != null && _selectedTypeFilter!.isNotEmpty) {
      if (_selectedTypeFilter == 'CLASS_OR_FUNCTION') {
        final t = node.type.toUpperCase();
        if (t != 'CLASS' && t != 'FUNCTION' && t != 'METHOD' && t != 'INTERFACE') {
          return false;
        }
      } else if (node.type.toUpperCase() != _selectedTypeFilter) {
        return false;
      }
    }
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      final inLabel = node.label.toLowerCase().contains(q);
      final inType = node.type.toLowerCase().contains(q);
      final inPath = (node.metadata['path'] as String? ?? '').toLowerCase().contains(q);
      if (!inLabel && !inType && !inPath) return false;
    }
    return true;
  }

  Map<String, PositionedNode> _calculateLayout2D(
    List<ProjectGraphNode> nodes,
    double width,
    double height,
  ) {
    final Map<int, List<ProjectGraphNode>> tiers = {};
    for (final node in nodes) {
      final tier = _getTier(node.type);
      tiers.setdefault(tier, []).add(node);
    }

    final activeTiers = tiers.keys.toList()..sort();
    final Map<String, PositionedNode> positions = {};

    if (activeTiers.isEmpty) return positions;

    final double colSpacing = activeTiers.length > 1
        ? (width - 160) / (activeTiers.length - 1)
        : width / 2;

    for (int tIdx = 0; tIdx < activeTiers.length; tIdx++) {
      final tierKey = activeTiers[tIdx];
      final tierNodes = tiers[tierKey]!;
      final double colX = activeTiers.length > 1
          ? 80 + (tIdx * colSpacing)
          : width / 2;

      final int count = tierNodes.length;
      final double rowSpacing = count > 1 ? (height - 120) / (count - 1) : 0;

      for (int i = 0; i < count; i++) {
        final node = tierNodes[i];
        final double nodeY = count > 1 ? 60 + (i * rowSpacing) : height / 2;
        positions[node.id] = PositionedNode(
          node: node,
          x: colX,
          y: nodeY,
        );
      }
    }

    return positions;
  }

  Map<String, PositionedNode3D> _calculateLayout3D(List<ProjectGraphNode> nodes) {
    final Map<int, List<ProjectGraphNode>> tiers = {};
    for (final node in nodes) {
      final tier = _getTier(node.type);
      tiers.setdefault(tier, []).add(node);
    }

    final Map<String, PositionedNode3D> positions = {};

    // 3D Orbital Layer Distribution
    const tierRadii = [40.0, 140.0, 240.0, 340.0];
    const tierHeights = [-120.0, -40.0, 40.0, 120.0];

    for (final entry in tiers.entries) {
      final tierIdx = entry.key.clamp(0, 3);
      final tierNodes = entry.value;
      final double radius = tierRadii[tierIdx];
      final double y = tierHeights[tierIdx];

      final count = tierNodes.length;
      for (int i = 0; i < count; i++) {
        final angle = count > 1 ? (2 * math.pi * i) / count : 0.0;
        final double x = radius * math.cos(angle);
        final double z = radius * math.sin(angle);
        positions[tierNodes[i].id] = PositionedNode3D(
          node: tierNodes[i],
          x: x,
          y: y,
          z: z,
        );
      }
    }

    return positions;
  }

  List<ProjectedNode2D> _projectNodes3D(
    Map<String, PositionedNode3D> nodes3D,
    double width,
    double height,
  ) {
    final cx = width / 2;
    final cy = height / 2;
    const double cameraDistance = 800.0;
    final double focalLength = 550.0 * _zoom;

    final cosYaw = math.cos(_yaw);
    final sinYaw = math.sin(_yaw);
    final cosPitch = math.cos(_pitch);
    final sinPitch = math.sin(_pitch);

    final List<ProjectedNode2D> projected = [];

    for (final p3d in nodes3D.values) {
      // Rotate around Y axis (yaw)
      final x1 = p3d.x * cosYaw - p3d.z * sinYaw;
      final z1 = p3d.x * sinYaw + p3d.z * cosYaw;

      // Rotate around X axis (pitch)
      final y2 = p3d.y * cosPitch - z1 * sinPitch;
      final z2 = p3d.y * sinPitch + z1 * cosPitch;

      // Perspective projection
      final depth = z2 + cameraDistance;
      final clampedDepth = depth < 60.0 ? 60.0 : depth;
      final scale = focalLength / clampedDepth;

      final screenX = cx + x1 * scale;
      final screenY = cy + y2 * scale;

      projected.add(ProjectedNode2D(
        node: p3d.node,
        screenX: screenX,
        screenY: screenY,
        depth: depth,
        scale: scale.clamp(0.25, 2.5),
      ));
    }

    // Depth sort: farthest rendered first
    projected.sort((a, b) => b.depth.compareTo(a.depth));
    return projected;
  }

  @override
  Widget build(BuildContext context) {
    final graphAsync = ref.watch(projectGraphProvider(widget.projectId));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ONTOLOGY GRAPH', style: AppTextStyles.sectionLabel),
                          const SizedBox(height: 6),
                          Text('Knowledge Graph', style: AppTextStyles.authHeading),
                          const SizedBox(height: 4),
                          Text(
                            'Live service & codebase ontology: Service → Repository → File → Symbol.',
                            style: AppTextStyles.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 2D / 3D Mode Toggle
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: AppColors.bgSurface,
                            border: Border.all(color: AppColors.divider),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              _modeToggleButton(label: '2D Hierarchy', is3D: false),
                              _modeToggleButton(label: '3D Orbit', is3D: true),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          tooltip: 'Refresh Graph',
                          icon: const Icon(Icons.refresh, size: 18, color: AppColors.textSecondary),
                          onPressed: () => ref.refresh(projectGraphProvider(widget.projectId)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Search & Filter Bar + Circular Hotspots Pill
                graphAsync.maybeWhen(
                  data: (graph) => _buildFilterAndHotspotsBar(graph),
                  orElse: () => const SizedBox.shrink(),
                ),
                const SizedBox(height: 16),

                // Interactive Graph Canvas Container
                Container(
                  height: 560,
                  decoration: BoxDecoration(
                    color: AppColors.bgSurface,
                    border: Border.all(color: AppColors.divider),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: graphAsync.when(
                      loading: () => const Center(
                        child: ConstellationLoader(phase: 'deepScoring'),
                      ),
                      error: (err, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline, size: 36, color: AppColors.error),
                              const SizedBox(height: 12),
                              Text(
                                'Unable to load ontology graph',
                                style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                err.toString(),
                                style: AppTextStyles.caption,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () => ref.refresh(projectGraphProvider(widget.projectId)),
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (graph) {
                        if (graph.nodes.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.hub_outlined, size: 48, color: AppColors.textMuted.withValues(alpha: 0.5)),
                                  const SizedBox(height: 16),
                                  Text(
                                    'No Ontology Entities Indexed',
                                    style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Define services or ingest a repository to populate the real knowledge graph.',
                                    style: AppTextStyles.caption,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return _is3DMode
                            ? _build3DCanvas(graph)
                            : _build2DCanvas(graph);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Circular Hotspot Inspector Card (if selected or toggled)
                if (_selectedHotspot != null) ...[
                  _buildHotspotInspector(_selectedHotspot!),
                  const SizedBox(height: 18),
                ],

                // Selected Node Inspector Card
                if (_selectedNode != null) ...[
                  _buildNodeInspector(_selectedNode!),
                  const SizedBox(height: 18),
                ],

                // Legend Bar
                Wrap(
                  spacing: 18,
                  runSpacing: 10,
                  children: [
                    _legendItem('SERVICE', const Color(0xFF6EC8B8), isService: true),
                    _legendItem('REPOSITORY', const Color(0xFF5B8FF9)),
                    _legendItem('FILE', const Color(0xFFE8A455)),
                    _legendItem('SYMBOL', const Color(0xFFD4A843)),
                    _legendItem('EXT PACKAGE', const Color(0xFFA89070)),
                    if (_is3DMode)
                      Text(
                        '• Drag to rotate orbit | Scroll to zoom',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textMuted, fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeToggleButton({required String label, required bool is3D}) {
    final active = _is3DMode == is3D;
    return GestureDetector(
      onTap: () => setState(() => _is3DMode = is3D),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.bgElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: active ? Border.all(color: AppColors.accent.withValues(alpha: 0.5)) : null,
        ),
        child: Text(
          label,
          style: AppTextStyles.mono(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppColors.textPrimary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterAndHotspotsBar(ProjectGraph graph) {
    final hotspots = graph.circularHotspots;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Live Search Input
          SizedBox(
            width: 240,
            height: 38,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.divider),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 16, color: AppColors.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: AppTextStyles.mono(fontSize: 12, color: AppColors.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Search entities or files...',
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      child: const Icon(Icons.close, size: 14, color: AppColors.textMuted),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Type Filter Chips
          _buildFilterChip('All', null),
          const SizedBox(width: 6),
          _buildFilterChip('Service', 'SERVICE'),
          const SizedBox(width: 6),
          _buildFilterChip('Repo', 'REPOSITORY'),
          const SizedBox(width: 6),
          _buildFilterChip('File', 'FILE'),
          const SizedBox(width: 6),
          _buildFilterChip('Symbol', 'CLASS_OR_FUNCTION'),
          const SizedBox(width: 12),

          // Circular Hotspots Pill Button
          if (hotspots.isNotEmpty)
            GestureDetector(
              onTap: () {
                setState(() {
                  _showHotspotsPanel = !_showHotspotsPanel;
                  if (_showHotspotsPanel && _selectedHotspot == null) {
                    _selectedHotspot = hotspots.first;
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.redAccent),
                    const SizedBox(width: 6),
                    Text(
                      '${hotspots.length} Circular Hotspot${hotspots.length > 1 ? 's' : ''}',
                      style: AppTextStyles.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String? type) {
    final active = _selectedTypeFilter == type;
    return GestureDetector(
      onTap: () => setState(() => _selectedTypeFilter = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.15) : AppColors.bgSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? AppColors.accent : AppColors.divider,
            width: active ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.mono(
            fontSize: 11,
            color: active ? AppColors.accent : AppColors.textSecondary,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _build2DCanvas(ProjectGraph graph) {
    return InteractiveViewer(
      minScale: 0.5,
      maxScale: 2.5,
      boundaryMargin: const EdgeInsets.all(300),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final positionedNodes = _calculateLayout2D(graph.nodes, width, height);

          return Stack(
            children: [
              CustomPaint(
                size: Size(width, height),
                painter: _RealGraphPainter(
                  positionedNodes: positionedNodes,
                  edges: graph.edges,
                  hoveredNodeId: _hoveredNodeId,
                  selectedNodeId: _selectedNode?.id,
                  selectedHotspot: _selectedHotspot,
                ),
              ),
              ...positionedNodes.values.map((pNode) {
                final node = pNode.node;
                final isMatch = _isNodeMatching(node);
                final opacity = isMatch ? 1.0 : 0.15;

                return Positioned(
                  left: pNode.x - 50,
                  top: pNode.y - 14,
                  child: Opacity(
                    opacity: opacity,
                    child: _buildNodeWidget(node, 1.0),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _build3DCanvas(ProjectGraph graph) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final nodes3D = _calculateLayout3D(graph.nodes);
        final projectedNodes = _projectNodes3D(nodes3D, width, height);
        final projectedMap = {for (final p in projectedNodes) p.node.id: p};

        return Listener(
          onPointerSignal: (pointerSignal) {
            if (pointerSignal is PointerScrollEvent) {
              setState(() {
                final delta = pointerSignal.scrollDelta.dy;
                _zoom = (_zoom - (delta * 0.001)).clamp(0.5, 2.5);
              });
            }
          },
          child: GestureDetector(
            onPanUpdate: (details) {
              setState(() {
                _yaw += details.delta.dx * 0.008;
                _pitch = (_pitch + details.delta.dy * 0.008).clamp(-1.2, 1.2);
              });
            },
            child: Stack(
              children: [
                // 3D Edges and Background Grid Painter
                CustomPaint(
                  size: Size(width, height),
                  painter: _RealGraph3DPainter(
                    projectedNodes: projectedMap,
                    edges: graph.edges,
                    hoveredNodeId: _hoveredNodeId,
                    selectedNodeId: _selectedNode?.id,
                    selectedHotspot: _selectedHotspot,
                  ),
                ),
                // 3D Nodes Depth-Sorted
                ...projectedNodes.map((pNode) {
                  final node = pNode.node;
                  final isMatch = _isNodeMatching(node);
                  final opacity = isMatch ? (pNode.scale * 0.9).clamp(0.3, 1.0) : 0.12;

                  return Positioned(
                    left: pNode.screenX - (50 * pNode.scale),
                    top: pNode.screenY - (14 * pNode.scale),
                    child: Opacity(
                      opacity: opacity,
                      child: _buildNodeWidget(node, pNode.scale),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNodeWidget(ProjectGraphNode node, double scale) {
    final color = _getNodeColor(node.type);
    final isHovered = _hoveredNodeId == node.id;
    final isSelected = _selectedNode?.id == node.id;
    final isService = node.type.toUpperCase() == 'SERVICE';
    final isRepo = node.type.toUpperCase() == 'REPOSITORY';
    final hasCycle = node.metadata['has_circular_dependency'] == true;
    final isHotspot = node.metadata['is_hotspot'] == true;
    final isInSelectedHotspot = _selectedHotspot != null && _selectedHotspot!.nodeIds.contains(node.id);

    final double baseSize = isService ? 28 : (isRepo ? 22 : 16);
    final double size = baseSize * scale;
    final double activeSize = size + (isHovered || isSelected ? 6 * scale : 0);

    final borderColor = isInSelectedHotspot || hasCycle
        ? Colors.redAccent
        : (isHotspot ? const Color(0xFFFFA726) : color);

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredNodeId = node.id),
      onExit: (_) => setState(() {
        if (_hoveredNodeId == node.id) _hoveredNodeId = null;
      }),
      child: GestureDetector(
        onTap: () => setState(() {
          _selectedNode = _selectedNode?.id == node.id ? null : node;
        }),
        child: SizedBox(
          width: 100 * scale,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: activeSize,
                height: activeSize,
                decoration: BoxDecoration(
                  shape: isService ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: isService ? BorderRadius.circular(8 * scale) : null,
                  color: (isHovered || isSelected || isInSelectedHotspot)
                      ? (isInSelectedHotspot ? Colors.redAccent.withValues(alpha: 0.3) : color)
                      : (isService ? color.withValues(alpha: 0.25) : AppColors.bgElevated),
                  border: Border.all(
                    color: borderColor,
                    width: (isHovered || isSelected || hasCycle || isHotspot || isInSelectedHotspot) ? 2.5 : 1.5,
                  ),
                  boxShadow: (isHovered || isSelected || isService || hasCycle || isHotspot || isInSelectedHotspot)
                      ? [
                          BoxShadow(
                            color: borderColor.withValues(alpha: isInSelectedHotspot ? 0.6 : (isService ? 0.35 : 0.4)),
                            blurRadius: (hasCycle || isHotspot || isInSelectedHotspot) ? 14 : (isService ? 12 : 8),
                          ),
                        ]
                      : null,
                ),
                child: isService
                    ? Center(
                        child: Icon(
                          Icons.cloud_outlined,
                          size: activeSize * 0.55,
                          color: (isHovered || isSelected) ? AppColors.bgSurface : color,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: 5 * scale),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: (isHovered || isSelected) ? AppColors.bgElevated : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  node.label,
                  style: AppTextStyles.mono(
                    fontSize: (isService ? 11 : 9.5) * scale.clamp(0.7, 1.3),
                    fontWeight: (isHovered || isSelected || isService || isInSelectedHotspot)
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: (isHovered || isSelected || isInSelectedHotspot)
                        ? AppColors.textPrimary
                        : (isService ? AppColors.textPrimary : AppColors.textSecondary),
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHotspotInspector(CircularHotspot hotspot) {
    Color badgeColor;
    switch (hotspot.severityLevel.toUpperCase()) {
      case 'CRITICAL':
        badgeColor = const Color(0xFFFF5252);
        break;
      case 'HIGH':
        badgeColor = const Color(0xFFFF7A00);
        break;
      case 'MEDIUM':
        badgeColor = const Color(0xFFFFC107);
        break;
      default:
        badgeColor = const Color(0xFF6EC8B8);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        border: Border.all(color: badgeColor.withValues(alpha: 0.6), width: 1.5),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: badgeColor.withValues(alpha: 0.1),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  '${hotspot.severityLevel} COUPLING • SCORE ${hotspot.severityScore}',
                  style: AppTextStyles.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Circular Dependency Hotspot (${hotspot.size} components)',
                style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, size: 16, color: AppColors.textMuted),
                onPressed: () => setState(() => _selectedHotspot = null),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Cycle Path:',
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: hotspot.cycleLabels.asMap().entries.map((entry) {
              final idx = entry.key;
              final label = entry.value;
              final isLast = idx == hotspot.cycleLabels.length - 1;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.bgElevated,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      label,
                      style: AppTextStyles.mono(fontSize: 11, color: AppColors.textPrimary),
                    ),
                  ),
                  if (!isLast) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward, size: 12, color: AppColors.textMuted),
                  ],
                ],
              );
            }).toList(),
          ),
          if (hotspot.participatingFiles.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Participating Files:',
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: hotspot.participatingFiles.map((f) {
                return Text(
                  f,
                  style: AppTextStyles.mono(fontSize: 10, color: AppColors.textSecondary),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNodeInspector(ProjectGraphNode node) {
    final color = _getNodeColor(node.type);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                ),
                child: Text(
                  node.type.toUpperCase(),
                  style: AppTextStyles.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  node.label,
                  style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16, color: AppColors.textMuted),
                onPressed: () => setState(() => _selectedNode = null),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          if (node.metadata['has_circular_dependency'] == true) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 16, color: Colors.redAccent),
                  const SizedBox(width: 8),
                  Text(
                    'Circular Dependency Detected in Cycle',
                    style: AppTextStyles.caption.copyWith(color: Colors.redAccent, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          if (node.metadata['is_hotspot'] == true) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFA726).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFA726).withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt, size: 16, color: Color(0xFFFFA726)),
                  const SizedBox(width: 8),
                  Text(
                    'High Architectural Coupling Hotspot (in: ${node.metadata['in_degree'] ?? 0}, out: ${node.metadata['out_degree'] ?? 0})',
                    style: AppTextStyles.caption.copyWith(color: const Color(0xFFFFA726), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          if (node.metadata.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(color: AppColors.divider, height: 1),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: node.metadata.entries.map((entry) {
                if (entry.value == null) return const SizedBox.shrink();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${entry.key}: ',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      '${entry.value}',
                      style: AppTextStyles.mono(
                        fontSize: 11,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color, {bool isService = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: isService ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: isService ? BorderRadius.circular(2) : null,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTextStyles.mono(
            fontSize: 10,
            letterSpacing: 0.6,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

extension _TiersMapExt on Map<int, List<ProjectGraphNode>> {
  List<ProjectGraphNode> setdefault(int key, List<ProjectGraphNode> defaultValue) {
    if (!containsKey(key)) {
      this[key] = defaultValue;
    }
    return this[key]!;
  }
}

class _RealGraphPainter extends CustomPainter {
  final Map<String, PositionedNode> positionedNodes;
  final List<ProjectGraphEdge> edges;
  final String? hoveredNodeId;
  final String? selectedNodeId;
  final CircularHotspot? selectedHotspot;

  _RealGraphPainter({
    required this.positionedNodes,
    required this.edges,
    this.hoveredNodeId,
    this.selectedNodeId,
    this.selectedHotspot,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Background dot grid
    final gridPaint = Paint()
      ..color = AppColors.divider.withValues(alpha: 0.35)
      ..strokeWidth = 1;

    for (double x = 20; x < size.width; x += 30) {
      for (double y = 20; y < size.height; y += 30) {
        canvas.drawCircle(Offset(x, y), 0.75, gridPaint);
      }
    }

    // Edges
    for (final edge in edges) {
      final pSource = positionedNodes[edge.source];
      final pTarget = positionedNodes[edge.target];

      if (pSource == null || pTarget == null) continue;

      final bool isConnectedToHovered =
          hoveredNodeId == edge.source || hoveredNodeId == edge.target;
      final bool isConnectedToSelected =
          selectedNodeId == edge.source || selectedNodeId == edge.target;
      final bool isActive = isConnectedToHovered || isConnectedToSelected;

      final bool isInHotspot = selectedHotspot != null &&
          selectedHotspot!.nodeIds.contains(edge.source) &&
          selectedHotspot!.nodeIds.contains(edge.target);

      Color edgeColor;
      if (isInHotspot) {
        edgeColor = Colors.redAccent;
      } else if (isActive) {
        edgeColor = AppColors.accent;
      } else if (edge.type == 'CONTAINS') {
        edgeColor = AppColors.divider.withValues(alpha: 0.55);
      } else if (edge.type == 'DEPENDS_ON') {
        edgeColor = const Color(0xFFE8A455).withValues(alpha: 0.4);
      } else {
        edgeColor = AppColors.divider.withValues(alpha: 0.35);
      }

      final linePaint = Paint()
        ..color = edgeColor
        ..strokeWidth = isInHotspot ? 2.8 : (isActive ? 2.2 : 1.2)
        ..style = PaintingStyle.stroke;

      final path = Path();
      path.moveTo(pSource.x, pSource.y);

      final double midX = (pSource.x + pTarget.x) / 2;
      path.cubicTo(
        midX,
        pSource.y,
        midX,
        pTarget.y,
        pTarget.x,
        pTarget.y,
      );

      canvas.drawPath(path, linePaint);

      final dotPaint = Paint()
        ..color = isInHotspot ? Colors.redAccent : (isActive ? AppColors.accent : edgeColor)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(pTarget.x, pTarget.y), (isInHotspot || isActive) ? 3.5 : 2.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RealGraphPainter oldDelegate) =>
      oldDelegate.hoveredNodeId != hoveredNodeId ||
      oldDelegate.selectedNodeId != selectedNodeId ||
      oldDelegate.selectedHotspot != selectedHotspot ||
      oldDelegate.edges.length != edges.length;
}

class _RealGraph3DPainter extends CustomPainter {
  final Map<String, ProjectedNode2D> projectedNodes;
  final List<ProjectGraphEdge> edges;
  final String? hoveredNodeId;
  final String? selectedNodeId;
  final CircularHotspot? selectedHotspot;

  _RealGraph3DPainter({
    required this.projectedNodes,
    required this.edges,
    this.hoveredNodeId,
    this.selectedNodeId,
    this.selectedHotspot,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle circular orbital guide rings
    final ringPaint = Paint()
      ..color = AppColors.divider.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, 90, ringPaint);
    canvas.drawCircle(center, 180, ringPaint);
    canvas.drawCircle(center, 260, ringPaint);

    // 3D Projected Edges
    for (final edge in edges) {
      final pSource = projectedNodes[edge.source];
      final pTarget = projectedNodes[edge.target];

      if (pSource == null || pTarget == null) continue;

      final bool isConnectedToHovered =
          hoveredNodeId == edge.source || hoveredNodeId == edge.target;
      final bool isConnectedToSelected =
          selectedNodeId == edge.source || selectedNodeId == edge.target;
      final bool isActive = isConnectedToHovered || isConnectedToSelected;

      final bool isInHotspot = selectedHotspot != null &&
          selectedHotspot!.nodeIds.contains(edge.source) &&
          selectedHotspot!.nodeIds.contains(edge.target);

      Color edgeColor;
      if (isInHotspot) {
        edgeColor = Colors.redAccent;
      } else if (isActive) {
        edgeColor = AppColors.accent;
      } else if (edge.type == 'CONTAINS') {
        edgeColor = AppColors.divider.withValues(alpha: 0.45);
      } else if (edge.type == 'DEPENDS_ON') {
        edgeColor = const Color(0xFFE8A455).withValues(alpha: 0.35);
      } else {
        edgeColor = AppColors.divider.withValues(alpha: 0.25);
      }

      final avgScale = (pSource.scale + pTarget.scale) / 2;
      final strokeW = (isInHotspot ? 2.6 : (isActive ? 2.0 : 1.0)) * avgScale;

      final linePaint = Paint()
        ..color = edgeColor
        ..strokeWidth = strokeW.clamp(0.8, 3.5)
        ..style = PaintingStyle.stroke;

      canvas.drawLine(
        Offset(pSource.screenX, pSource.screenY),
        Offset(pTarget.screenX, pTarget.screenY),
        linePaint,
      );

      final dotPaint = Paint()
        ..color = isInHotspot ? Colors.redAccent : (isActive ? AppColors.accent : edgeColor)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(pTarget.screenX, pTarget.screenY),
        ((isInHotspot || isActive) ? 3.0 : 1.8) * pTarget.scale,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RealGraph3DPainter oldDelegate) => true;
}
