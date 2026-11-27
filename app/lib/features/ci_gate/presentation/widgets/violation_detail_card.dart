import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/violation_detail.dart';
import 'proof_path_diagram.dart';

class ViolationDetailCard extends StatefulWidget {
  final UnoPalette? palette;
  final ViolationDetail violation;
  final bool initialExpanded;

  const ViolationDetailCard({
    super.key,
    this.palette,
    required this.violation,
    this.initialExpanded = false,
  });

  @override
  State<ViolationDetailCard> createState() => _ViolationDetailCardState();
}

class _ViolationDetailCardState extends State<ViolationDetailCard> {
  UnoPalette get p => widget.palette ?? UnoPalette.dark;
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initialExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.violation;
    final isNew = v.classification == ViolationClassification.newViolation;
    final isBlock = v.severity.toUpperCase() == 'BLOCK';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isBlock
              ? const Color(0xFFEF4444).withValues(alpha: 0.35)
              : const Color(0xFFF59E0B).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isBlock
                          ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isBlock ? Icons.gavel_rounded : Icons.warning_amber_rounded,
                      color: isBlock
                          ? const Color(0xFFEF4444)
                          : const Color(0xFFF59E0B),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Title & Predicate
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // Classification Pill
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isNew
                                    ? const Color(0xFFEF4444)
                                        .withValues(alpha: 0.14)
                                    : p.neutral.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                v.classification.displayName,
                                style: UnoTypography.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isNew
                                      ? const Color(0xFFEF4444)
                                      : p.neutral,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Severity Pill
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isBlock
                                    ? const Color(0xFFEF4444)
                                        .withValues(alpha: 0.2)
                                    : const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                v.severity,
                                style: UnoTypography.body(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: isBlock
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFFF59E0B),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          v.adrTitle,
                          style: AppTextStyles.ibmPlexSerif(
                            fontSize: 18,
                            color: p.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Rule: ${v.rulePredicate}',
                          style: UnoTypography.mono(
                            fontSize: 11,
                            color: p.textSec,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Expand Icon
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: p.textSec,
                  ),
                ],
              ),
            ),
          ),

          // Expandable Body
          if (_expanded) ...[
            Divider(color: p.div, height: 1),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Proof Path Section
                  _buildSectionLabel('DEPENDENCY PROOF PATH'),
                  const SizedBox(height: 8),
                  ProofPathDiagram(
                    palette: p,
                    sourceFile: v.sourceFile,
                    sourceLine: v.sourceLine,
                    targetFile: v.targetFile,
                    targetLine: v.targetLine,
                    edgeType: v.edgeType,
                  ),
                  const SizedBox(height: 18),

                  // Code Diff Viewer Section
                  _buildSectionLabel('DIFF CHUNK & CODE CONTEXT'),
                  const SizedBox(height: 8),
                  _buildDiffSnippet(v.diffSnippet, v.sourceLine),
                  const SizedBox(height: 18),

                  // Actionable Remediation Advice Card
                  _buildSectionLabel('AUTOMATED REMEDIATION ADVICE'),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.lightbulb_outline_rounded,
                                color: p.accent, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              'Remediation Guidance',
                              style: UnoTypography.body(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          v.remediationAdvice,
                          style: UnoTypography.body(
                            fontSize: 12,
                            color: p.text,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: UnoTypography.mono(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: p.textSec,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildDiffSnippet(String diff, int startLine) {
    final lines = diff.split('\n');

    return Container(
      decoration: BoxDecoration(
        color: p.bgElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.div),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(lines.length, (idx) {
              final line = lines[idx];
              final lineNum = startLine + idx;
              final isAdded = line.startsWith('+');
              final isRemoved = line.startsWith('-');

              Color lineBg = Colors.transparent;
              Color textColor = p.text;

              if (isAdded) {
                lineBg = const Color(0xFF10B981).withValues(alpha: 0.12);
                textColor = const Color(0xFF10B981);
              } else if (isRemoved) {
                lineBg = const Color(0xFFEF4444).withValues(alpha: 0.12);
                textColor = const Color(0xFFEF4444);
              }

              return Container(
                color: lineBg,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Row(
                  children: [
                    // Gutter line number
                    SizedBox(
                      width: 40,
                      child: Text(
                        '$lineNum',
                        style: UnoTypography.mono(
                          fontSize: 11,
                          color: p.textSec.withValues(alpha: 0.6),
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Code string
                    Text(
                      line,
                      style: UnoTypography.mono(
                        fontSize: 12,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
