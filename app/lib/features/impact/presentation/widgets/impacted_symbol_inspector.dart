import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/blast_radius_node.dart';

class ImpactedSymbolInspector extends StatelessWidget {
  final UnoPalette? palette;
  final BlastRadiusNode node;
  final VoidCallback onClose;
  final ValueChanged<String>? onOpenFile;

  const ImpactedSymbolInspector({
    super.key,
    this.palette,
    required this.node,
    required this.onClose,
    this.onOpenFile,
  });

  Color _getHopColor(UnoPalette p, int hop) {
    switch (hop) {
      case 0:
        return p.accent;
      case 1:
        return const Color(0xFFEF4444);
      case 2:
        return const Color(0xFFF59E0B);
      default:
        return p.neutral;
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
    final p = palette ?? UnoPalette.dark;
    final hopColor = _getHopColor(p, node.hopDistance);
    final hopLabel = _getHopLabel(node.hopDistance);

    return Container(
      width: 380,
      decoration: BoxDecoration(
        color: p.bgElevated,
        border: Border(left: BorderSide(color: p.div)),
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
                  style: UnoTypography.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hopColor,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.close, size: 18, color: p.textSec),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Symbol Name
          Text(
            node.label,
            style: AppTextStyles.ibmPlexSerif(
              fontSize: 20,
              color: p.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),

          // File Path + Line
          Row(
            children: [
              Icon(Icons.insert_drive_file_outlined,
                  size: 13, color: p.textSec),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  node.lineNumber != null
                      ? '${node.filePath}:${node.lineNumber}'
                      : node.filePath,
                  style: UnoTypography.mono(
                    fontSize: 11,
                    color: p.textSec,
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
                      style: UnoTypography.body(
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
              style: UnoTypography.mono(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: p.textSec,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.bgSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.div),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  node.codeSnippet!,
                  style: UnoTypography.mono(
                    fontSize: 11,
                    color: p.text,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Inbound Callers & Outbound references
          Text(
            'DEPENDENCY EDGES',
            style: UnoTypography.mono(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: p.textSec,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.bgSurface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: p.div),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Incoming Callers: ${node.incomingEdges.length}',
                  style: UnoTypography.body(
                    fontSize: 12,
                    color: p.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Outgoing References: ${node.outgoingEdges.length}',
                  style: UnoTypography.body(
                    fontSize: 12,
                    color: p.textSec,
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
                backgroundColor: p.accent,
                foregroundColor: p.bgBase,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => onOpenFile?.call(node.filePath),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(
                'Open Source Location',
                style: UnoTypography.body(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.bgBase,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
