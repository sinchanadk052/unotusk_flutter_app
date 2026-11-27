import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../domain/blast_radius_node.dart';

class ImpactedSymbolInspector extends StatelessWidget {
  final BlastRadiusNode node;
  final VoidCallback onClose;
  final ValueChanged<String>? onOpenFile;

  const ImpactedSymbolInspector({
    super.key,
    required this.node,
    required this.onClose,
    this.onOpenFile,
  });

  Color _getHopColor(int hop) {
    switch (hop) {
      case 0:
        return const Color(0xFFD97706);
      case 1:
        return const Color(0xFFEF4444);
      case 2:
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF84878F);
    }
  }

  String _getHopLabel(int hop) {
    switch (hop) {
      case 0:
        return 'ROOT MODIFIED SYMBOL';
      case 1:
        return 'DIRECT DEPENDENT (1-HOP)';
      case 2:
        return 'INDIRECT DEPENDENT (2-HOP)';
      default:
        return 'CASCADE DEPENDENT ($hop-HOP)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final hopColor = _getHopColor(node.hopDistance);
    final hopLabel = _getHopLabel(node.hopDistance);

    return Container(
      width: 380,
      decoration: const BoxDecoration(
        color: Color(0xFF1E2336),
        border: Border(left: BorderSide(color: Color(0xFF2D2D28))),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Hop Badge + Close Button
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: hopColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: hopColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  hopLabel,
                  style: AppTextStyles.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hopColor,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, size: 18, color: Color(0xFF9E9E94)),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Symbol Name
          Text(
            node.label,
            style: AppTextStyles.instrumentSerif(
              fontSize: 22,
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),

          // File Path + Line
          Row(
            children: [
              const Icon(Icons.insert_drive_file_outlined,
                  size: 13, color: Color(0xFF9E9E94)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  node.lineNumber != null
                      ? '${node.filePath}:${node.lineNumber}'
                      : node.filePath,
                  style: AppTextStyles.mono(
                    fontSize: 11,
                    color: const Color(0xFF9E9E94),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Breaking Change Warning Banner
          if (node.isBreakingChange)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Color(0xFFEF4444), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Potential Breaking Change: Function signature or contract altered.',
                      style: AppTextStyles.inter(
                        fontSize: 11,
                        color: const Color(0xFFEF4444),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Code Context Snippet (if available)
          if (node.codeSnippet != null && node.codeSnippet!.isNotEmpty) ...[
            Text(
              'CALL SITE CONTEXT',
              style: AppTextStyles.inter(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF9E9E94),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF181816),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF2D2D28)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  node.codeSnippet!,
                  style: AppTextStyles.mono(
                    fontSize: 11,
                    color: const Color(0xFFDCDCD5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Inbound Callers & Outbound references
          Text(
            'DEPENDENCY EDGES',
            style: AppTextStyles.inter(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF9E9E94),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF181816),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF2D2D28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Incoming Callers: ${node.incomingEdges.length}',
                  style: AppTextStyles.inter(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Outgoing References: ${node.outgoingEdges.length}',
                  style: AppTextStyles.inter(
                    fontSize: 12,
                    color: const Color(0xFF9E9E94),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Open in Editor Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => onOpenFile?.call(node.filePath),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(
                'Open Source Location',
                style: AppTextStyles.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
