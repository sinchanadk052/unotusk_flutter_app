import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';

class BlastRadiusControls extends StatelessWidget {
  final int currentDepth;
  final ValueChanged<int> onDepthChanged;
  final bool showBreakingOnly;
  final ValueChanged<bool> onToggleBreakingOnly;
  final VoidCallback onResetZoom;
  final VoidCallback? onExport;

  const BlastRadiusControls({
    super.key,
    required this.currentDepth,
    required this.onDepthChanged,
    required this.showBreakingOnly,
    required this.onToggleBreakingOnly,
    required this.onResetZoom,
    this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF22221F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2D2D28)),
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
                    style: AppTextStyles.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF9E9E94),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        '$currentDepth / 5 Hops',
                        style: AppTextStyles.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFD97706),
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
                    activeTrackColor: const Color(0xFFD97706),
                    inactiveTrackColor: const Color(0xFF2D2D28),
                    thumbColor: const Color(0xFFD97706),
                    overlayColor: const Color(0xFFD97706).withValues(alpha: 0.16),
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
                        : const Color(0xFF181816),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: showBreakingOnly
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF2D2D28),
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
                            : const Color(0xFF9E9E94),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Breaking Only',
                        style: AppTextStyles.inter(
                          fontSize: 11,
                          fontWeight: showBreakingOnly
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: showBreakingOnly
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF9E9E94),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Reset Zoom
              IconButton(
                icon: const Icon(Icons.fit_screen_outlined,
                    size: 18, color: Color(0xFF9E9E94)),
                tooltip: 'Recenter & Reset View',
                onPressed: onResetZoom,
              ),

              if (onExport != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.file_download_outlined,
                      size: 18, color: Color(0xFF9E9E94)),
                  tooltip: 'Export Graph Snapshot',
                  onPressed: onExport,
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
                    color: const Color(0xFFD97706), label: 'Root (0-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    color: const Color(0xFFEF4444), label: 'Direct (1-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    color: const Color(0xFFF59E0B), label: 'Indirect (2-Hop)'),
                const SizedBox(width: 12),
                _buildLegendItem(
                    color: const Color(0xFF84878F), label: 'Cascade (3+ Hop)'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem({required Color color, required String label}) {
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
          style: AppTextStyles.inter(
            fontSize: 11,
            color: const Color(0xFF9E9E94),
          ),
        ),
      ],
    );
  }
}
