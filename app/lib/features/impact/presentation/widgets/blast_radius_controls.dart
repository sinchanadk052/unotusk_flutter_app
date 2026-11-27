import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';

class BlastRadiusControls extends StatelessWidget {
  final UnoPalette? palette;
  final int currentDepth;
  final ValueChanged<int> onDepthChanged;
  final bool showBreakingOnly;
  final ValueChanged<bool> onToggleBreakingOnly;
  final VoidCallback onResetZoom;
  final VoidCallback? onExport;
  final VoidCallback? onFullscreen;

  const BlastRadiusControls({
    super.key,
    this.palette,
    required this.currentDepth,
    required this.onDepthChanged,
    required this.showBreakingOnly,
    required this.onToggleBreakingOnly,
    required this.onResetZoom,
    this.onExport,
    this.onFullscreen,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette ?? UnoPalette.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.div),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Depth Slider + Breaking Toggle + Export
          Row(
            children: [
              // Hop Depth Label & Value
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BLAST RADIUS DEPTH',
                    style: UnoTypography.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: p.textSec,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        '$currentDepth / 5 Hops',
                        style: UnoTypography.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(width: 14),

              // Slider
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: p.accent,
                    inactiveTrackColor: p.div,
                    thumbColor: p.accent,
                    overlayColor: p.accent.withValues(alpha: 0.16),
                    trackHeight: 3.5,
                  ),
                  child: Slider(
                    value: currentDepth.toDouble(),
                    min: 1.0,
                    max: 5.0,
                    divisions: 4,
                    label: '$currentDepth Hops',
                    onChanged: (val) => onDepthChanged(val.round()),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Filter Toggle: Breaking Changes Only
              InkWell(
                onTap: () => onToggleBreakingOnly(!showBreakingOnly),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: showBreakingOnly
                        ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                        : p.bgElevated,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: showBreakingOnly
                          ? const Color(0xFFEF4444)
                          : p.div,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        showBreakingOnly
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        size: 14,
                        color: showBreakingOnly
                            ? const Color(0xFFEF4444)
                            : p.textSec,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Breaking Only',
                        style: UnoTypography.body(
                          fontSize: 11,
                          fontWeight: showBreakingOnly
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: showBreakingOnly
                              ? const Color(0xFFEF4444)
                              : p.textSec,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Reset Zoom
              IconButton(
                icon: Icon(Icons.fit_screen_outlined,
                    size: 18, color: p.textSec),
                tooltip: 'Recenter & Reset View',
                onPressed: onResetZoom,
              ),

              if (onExport != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(Icons.file_download_outlined,
                      size: 18, color: p.textSec),
                  tooltip: 'Export Graph Snapshot',
                  onPressed: onExport,
                ),
              ],

              if (onFullscreen != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(Icons.fullscreen,
                      size: 20, color: p.textSec),
                  tooltip: 'Fullscreen (double-click canvas)',
                  onPressed: onFullscreen,
                ),
              ],
            ],
          ),

          const SizedBox(height: 8),

          // Row 2: Hop Color Legend
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildLegendItem(
                    p: p, color: p.accent, label: 'Root (0-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    p: p, color: const Color(0xFFEF4444), label: 'Direct (1-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    p: p, color: const Color(0xFFF59E0B), label: 'Indirect (2-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    p: p, color: p.neutral, label: 'Cascade (3+ Hop)'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem({required UnoPalette p, required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: UnoTypography.mono(
            fontSize: 11,
            color: p.textSec,
          ),
        ),
      ],
    );
  }
}
