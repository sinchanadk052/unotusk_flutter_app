import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';

class ProofPathDiagram extends StatelessWidget {
  final String sourceFile;
  final int sourceLine;
  final String targetFile;
  final int? targetLine;
  final String edgeType;

  const ProofPathDiagram({
    super.key,
    required this.sourceFile,
    required this.sourceLine,
    required this.targetFile,
    this.targetLine,
    required this.edgeType,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF181816),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2D2D28)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Source Node Chip
            _buildNodeChip(
              path: sourceFile,
              line: sourceLine,
              color: const Color(0xFFD97706),
              isSource: true,
            ),
            const SizedBox(width: 8),

            // Directed Edge Connector
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 20,
                  height: 1.5,
                  color: const Color(0xFFEF4444),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.block, size: 10, color: Color(0xFFEF4444)),
                      const SizedBox(width: 4),
                      Text(
                        edgeType,
                        style: AppTextStyles.mono(
                          fontSize: 10,
                          color: const Color(0xFFEF4444),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 14,
                  height: 1.5,
                  color: const Color(0xFFEF4444),
                ),
                const Icon(
                  Icons.arrow_forward,
                  size: 14,
                  color: Color(0xFFEF4444),
                ),
              ],
            ),
            const SizedBox(width: 8),

            // Target Node Chip
            _buildNodeChip(
              path: targetFile,
              line: targetLine,
              color: const Color(0xFFEF4444),
              isSource: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNodeChip({
    required String path,
    required int? line,
    required Color color,
    required bool isSource,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF22221F),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSource ? Icons.code_rounded : Icons.storage_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            line != null ? '$path:$line' : path,
            style: AppTextStyles.mono(
              fontSize: 11,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
