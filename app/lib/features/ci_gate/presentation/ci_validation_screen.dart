import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../domain/ci_validation_run.dart';
import '../domain/violation_detail.dart';
import 'widgets/violation_detail_card.dart';

class CiValidationScreen extends StatefulWidget {
  final CiValidationRun initialRun;
  final VoidCallback? onReevaluate;

  const CiValidationScreen({
    super.key,
    required this.initialRun,
    this.onReevaluate,
  });

  @override
  State<CiValidationScreen> createState() => _CiValidationScreenState();
}

class _CiValidationScreenState extends State<CiValidationScreen> {
  late CiValidationRun _run;
  String _filter = 'ALL'; // ALL, NEW, DEBT

  @override
  void initState() {
    super.initState();
    _run = widget.initialRun;
  }

  @override
  void didUpdateWidget(covariant CiValidationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRun != oldWidget.initialRun) {
      setState(() => _run = widget.initialRun);
    }
  }

  List<ViolationDetail> get _filteredViolations {
    return _run.violations.where((v) {
      if (_filter == 'NEW' &&
          v.classification != ViolationClassification.newViolation) {
        return false;
      }
      if (_filter == 'DEBT' &&
          v.classification != ViolationClassification.preExistingDebt) {
        return false;
      }
      return true;
    }).toList();
  }

  Color _getOutcomeColor(GateOutcome outcome) {
    switch (outcome) {
      case GateOutcome.pass:
        return const Color(0xFF10B981);
      case GateOutcome.block:
        return const Color(0xFFEF4444);
      case GateOutcome.reviewRequired:
        return const Color(0xFFF59E0B);
      case GateOutcome.noApplicableConstraints:
        return const Color(0xFF84878F);
    }
  }

  IconData _getOutcomeIcon(GateOutcome outcome) {
    switch (outcome) {
      case GateOutcome.pass:
        return Icons.check_circle_rounded;
      case GateOutcome.block:
        return Icons.dangerous_rounded;
      case GateOutcome.reviewRequired:
        return Icons.warning_rounded;
      case GateOutcome.noApplicableConstraints:
        return Icons.info_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final outcomeColor = _getOutcomeColor(_run.outcome);
    final outcomeIcon = _getOutcomeIcon(_run.outcome);
    final violations = _filteredViolations;

    return Scaffold(
      backgroundColor: const Color(0xFF181816),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header / PR Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: const BoxDecoration(
              color: Color(0xFF22221F),
              border: Border(bottom: BorderSide(color: Color(0xFF2D2D28))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Breadcrumb & Status Pill
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD97706).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.verified_user_outlined,
                        size: 16,
                        color: Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'CI PRE-MERGE ARCHITECTURAL GATE AUDIT',
                      style: AppTextStyles.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF9E9E94),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),

                    // Prominent Verdict Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: outcomeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: outcomeColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(outcomeIcon, color: outcomeColor, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            _run.outcome.displayName,
                            style: AppTextStyles.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: outcomeColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // PR Title + Branch Details
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PR #${_run.pullRequestId}: ${_run.pullRequestTitle}',
                            style: AppTextStyles.instrumentSerif(
                              fontSize: 22,
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                'Author: ${_run.author} • Base: ',
                                style: AppTextStyles.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF9E9E94),
                                ),
                              ),
                              _buildBranchChip(_run.baseBranch, _run.baseSha),
                              Text(
                                ' ──> Head: ',
                                style: AppTextStyles.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF9E9E94),
                                ),
                              ),
                              _buildBranchChip(_run.headBranch, _run.headSha),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (widget.onReevaluate != null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: widget.onReevaluate,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(
                          'Re-evaluate',
                          style: AppTextStyles.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),

                // Metrics Summary Strip
                Row(
                  children: [
                    _buildMetricCard(
                      label: 'Evaluated Rules',
                      value: '${_run.evaluatedRulesCount}',
                      icon: Icons.checklist_rounded,
                      color: const Color(0xFF9E9E94),
                    ),
                    const SizedBox(width: 12),
                    _buildMetricCard(
                      label: 'New Violations (Blockers)',
                      value: '${_run.newViolationsCount}',
                      icon: Icons.gavel_rounded,
                      color: _run.newViolationsCount > 0
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF10B981),
                    ),
                    const SizedBox(width: 12),
                    _buildMetricCard(
                      label: 'Pre-existing Debt',
                      value: '${_run.preExistingDebtCount}',
                      icon: Icons.history_rounded,
                      color: const Color(0xFF84878F),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Filters Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: Row(
              children: [
                _buildFilterButton('ALL', 'All Violations (${_run.violations.length})'),
                const SizedBox(width: 8),
                _buildFilterButton('NEW', 'New Violations (${_run.newViolationsCount})'),
                const SizedBox(width: 8),
                _buildFilterButton('DEBT', 'Pre-existing Debt (${_run.preExistingDebtCount})'),
              ],
            ),
          ),

          // Violations Content Area
          Expanded(
            child: violations.isEmpty
                ? _buildCleanPassingCard()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                    itemCount: violations.length,
                    itemBuilder: (context, idx) =>
                        ViolationDetailCard(violation: violations[idx]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranchChip(String branch, String sha) {
    final shortSha = sha.length > 7 ? sha.substring(0, 7) : sha;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF181816),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF2D2D28)),
      ),
      child: Text(
        '$branch @ $shortSha',
        style: AppTextStyles.mono(
          fontSize: 11,
          color: const Color(0xFFDCDCD5),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF181816),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF2D2D28)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: AppTextStyles.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                Text(
                  label,
                  style: AppTextStyles.inter(
                    fontSize: 11,
                    color: const Color(0xFF9E9E94),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterButton(String key, String label) {
    final isSelected = _filter == key;
    return InkWell(
      onTap: () => setState(() => _filter = key),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFD97706).withValues(alpha: 0.16)
              : const Color(0xFF22221F),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? const Color(0xFFD97706) : const Color(0xFF2D2D28),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.inter(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? const Color(0xFFD97706) : const Color(0xFF9E9E94),
          ),
        ),
      ),
    );
  }

  Widget _buildCleanPassingCard() {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: const Color(0xFF22221F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.verified_rounded,
                size: 42,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'All Architectural Constraints Satisfied',
              style: AppTextStyles.instrumentSerif(
                fontSize: 22,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Zero merge-blocking violations detected against active ADR policies.',
              style: AppTextStyles.inter(
                fontSize: 13,
                color: const Color(0xFF9E9E94),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
