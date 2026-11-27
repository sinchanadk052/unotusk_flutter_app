import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../domain/adr_model.dart';
import 'adr_constraint_modal.dart';

class DecisionManagementView extends StatefulWidget {
  final List<AdrRecord> initialAdrs;
  final ValueChanged<List<AdrRecord>>? onAdrsChanged;
  final void Function(AdrRecord adr, AdrConstraint constraint)?
      onConstraintAdded;

  const DecisionManagementView({
    super.key,
    this.initialAdrs = const [],
    this.onAdrsChanged,
    this.onConstraintAdded,
  });

  @override
  State<DecisionManagementView> createState() => _DecisionManagementViewState();
}

class _DecisionManagementViewState extends State<DecisionManagementView> {
  late List<AdrRecord> _adrs;
  String _selectedFilter = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _adrs = List.from(widget.initialAdrs.isEmpty ? _mockDefaultAdrs() : widget.initialAdrs);
  }

  @override
  void didUpdateWidget(covariant DecisionManagementView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialAdrs.isNotEmpty && widget.initialAdrs != oldWidget.initialAdrs) {
      setState(() {
        _adrs = List.from(widget.initialAdrs);
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AdrRecord> get _filteredAdrs {
    return _adrs.where((adr) {
      if (_selectedFilter == 'APPROVED' && adr.status != AdrStatus.approved) {
        return false;
      }
      if (_selectedFilter == 'DRAFT' && adr.status != AdrStatus.draft) {
        return false;
      }
      if (_selectedFilter == 'SUPERSEDED' && adr.status != AdrStatus.superseded) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = adr.title.toLowerCase().contains(q);
        final matchDesc = adr.decision.toLowerCase().contains(q);
        final matchConstraint = adr.constraints.any((c) =>
            c.name.toLowerCase().contains(q) ||
            c.sourcePattern.toLowerCase().contains(q) ||
            c.targetPattern.toLowerCase().contains(q));
        if (!matchTitle && !matchDesc && !matchConstraint) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openConstraintModal(AdrRecord adr) async {
    final constraint = await AdrConstraintModal.show(
      context,
      adrTitle: adr.title,
    );
    if (constraint != null) {
      setState(() {
        final idx = _adrs.indexWhere((a) => a.id == adr.id);
        if (idx != -1) {
          final updatedConstraints = List<AdrConstraint>.from(_adrs[idx].constraints)
            ..add(constraint);
          _adrs[idx] = _adrs[idx].copyWith(constraints: updatedConstraints);
          widget.onAdrsChanged?.call(_adrs);
          widget.onConstraintAdded?.call(_adrs[idx], constraint);
        }
      });
    }
  }

  void _markSuperseded(AdrRecord adr) {
    showDialog(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          backgroundColor: const Color(0xFF181816),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF2D2D28)),
          ),
          title: Text(
            'Supersede Decision Record',
            style: AppTextStyles.instrumentSerif(fontSize: 18, color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mark "${adr.title}" as superseded by an updated architectural decision.',
                style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF9E9E94)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                style: AppTextStyles.inter(fontSize: 13, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Superseding ADR ID (e.g. ADR-014)',
                  hintStyle: AppTextStyles.inter(color: const Color(0xFF5A5A52)),
                  filled: true,
                  fillColor: const Color(0xFF22221F),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: AppTextStyles.inter(color: const Color(0xFF9E9E94))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706)),
              onPressed: () {
                final targetId = controller.text.trim();
                if (targetId.isNotEmpty) {
                  setState(() {
                    final idx = _adrs.indexWhere((a) => a.id == adr.id);
                    if (idx != -1) {
                      _adrs[idx] = _adrs[idx].copyWith(
                        status: AdrStatus.superseded,
                        supersedingAdrId: targetId,
                      );
                      widget.onAdrsChanged?.call(_adrs);
                    }
                  });
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Confirm Supersede', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _addWaiverException(AdrRecord adr) {
    showDialog(
      context: context,
      builder: (ctx) {
        final pathController = TextEditingController();
        final rationaleController = TextEditingController();
        return AlertDialog(
          backgroundColor: const Color(0xFF181816),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF2D2D28)),
          ),
          title: Text(
            'Add Time-Bounded Exception Waiver',
            style: AppTextStyles.instrumentSerif(fontSize: 18, color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Temporarily waive constraint checks for a specific file or module path.',
                style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF9E9E94)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pathController,
                style: AppTextStyles.inter(fontSize: 13, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Waived Path (e.g. legacy/payments/old_gateway.py)',
                  hintStyle: AppTextStyles.inter(color: const Color(0xFF5A5A52)),
                  filled: true,
                  fillColor: const Color(0xFF22221F),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: rationaleController,
                maxLines: 2,
                style: AppTextStyles.inter(fontSize: 13, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Waiver Rationale / Migration Target...',
                  hintStyle: AppTextStyles.inter(color: const Color(0xFF5A5A52)),
                  filled: true,
                  fillColor: const Color(0xFF22221F),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: AppTextStyles.inter(color: const Color(0xFF9E9E94))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706)),
              onPressed: () {
                final path = pathController.text.trim();
                if (path.isNotEmpty) {
                  final ex = AdrException(
                    id: UniqueKey().toString(),
                    constraintId: adr.constraints.isNotEmpty ? adr.constraints.first.id : 'general',
                    waivedPath: path,
                    rationale: rationaleController.text.trim(),
                    approvedBy: 'Sinchana (Architect)',
                    expiresAt: DateTime.now().add(const Duration(days: 30)),
                  );
                  setState(() {
                    final idx = _adrs.indexWhere((a) => a.id == adr.id);
                    if (idx != -1) {
                      final updated = List<AdrException>.from(_adrs[idx].exceptions)..add(ex);
                      _adrs[idx] = _adrs[idx].copyWith(exceptions: updated);
                      widget.onAdrsChanged?.call(_adrs);
                    }
                  });
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Grant Waiver', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final adrs = _filteredAdrs;

    return Container(
      color: const Color(0xFF181816),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toolbar: Search + Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                // Search Field
                Expanded(
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22221F),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2D2D28)),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: AppTextStyles.inter(fontSize: 13, color: Colors.white),
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search architectural decisions, rules, patterns...',
                        hintStyle: AppTextStyles.inter(
                          fontSize: 13,
                          color: const Color(0xFF5A5A52),
                        ),
                        prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF9E9E94)),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('ALL', 'All'),
                      const SizedBox(width: 6),
                      _buildFilterChip('APPROVED', 'Approved'),
                      const SizedBox(width: 6),
                      _buildFilterChip('DRAFT', 'Draft'),
                      const SizedBox(width: 6),
                      _buildFilterChip('SUPERSEDED', 'Superseded'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(color: Color(0xFF2D2D28), height: 1),

          // ADR List
          Expanded(
            child: adrs.isEmpty
                ? _buildEmptyState()
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: adrs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, idx) => _buildAdrCard(adrs[idx]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSelected = _selectedFilter == key;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = key),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFD97706).withValues(alpha: 0.16) : const Color(0xFF22221F),
          borderRadius: BorderRadius.circular(8),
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

  Widget _buildAdrCard(AdrRecord adr) {
    Color statusColor;
    switch (adr.status) {
      case AdrStatus.approved:
        statusColor = const Color(0xFF10B981);
        break;
      case AdrStatus.draft:
        statusColor = const Color(0xFFF59E0B);
        break;
      case AdrStatus.superseded:
        statusColor = const Color(0xFF84878F);
        break;
      case AdrStatus.rejected:
        statusColor = const Color(0xFFEF4444);
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF22221F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2D2D28)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header: Title + Status + Author
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adr.title,
                      style: AppTextStyles.instrumentSerif(
                        fontSize: 19,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Author: ${adr.author} • Updated: ${_formatDate(adr.updatedAt)}',
                      style: AppTextStyles.inter(
                        fontSize: 11,
                        color: const Color(0xFF9E9E94),
                      ),
                    ),
                  ],
                ),
              ),
              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  adr.status.displayName,
                  style: AppTextStyles.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Context & Decision Summary
          Text(
            adr.decision,
            style: AppTextStyles.inter(
              fontSize: 13,
              color: const Color(0xFFDCDCD5),
              height: 1.4,
            ),
          ),

          if (adr.supersedingAdrId != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.history_toggle_off, size: 14, color: Color(0xFF84878F)),
                const SizedBox(width: 6),
                Text(
                  'Superseded by decision: ${adr.supersedingAdrId}',
                  style: AppTextStyles.inter(
                    fontSize: 11,
                    color: const Color(0xFF84878F),
                  ).copyWith(fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),

          // Constraints Section
          Row(
            children: [
              Text(
                'FORMAL CONSTRAINTS (${adr.constraints.length})',
                style: AppTextStyles.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF9E9E94),
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (adr.exceptions.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${adr.exceptions.length} Active Waiver',
                    style: AppTextStyles.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFF59E0B),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          if (adr.constraints.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF181816),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF2D2D28)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 16, color: Color(0xFF9E9E94)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No formal machine-executable constraints attached to this decision yet.',
                      style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF9E9E94)),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: adr.constraints.map((c) => _buildConstraintItem(c)).toList(),
            ),

          const SizedBox(height: 16),

          // Card Action Buttons
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF2D2D28)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () => _addWaiverException(adr),
                icon: const Icon(Icons.shield_outlined, size: 14, color: Color(0xFF9E9E94)),
                label: Text(
                  'Add Waiver',
                  style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF9E9E94)),
                ),
              ),
              if (adr.status != AdrStatus.superseded) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF2D2D28)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onPressed: () => _markSuperseded(adr),
                  icon: const Icon(Icons.archive_outlined, size: 14, color: Color(0xFF84878F)),
                  label: Text(
                    'Supersede',
                    style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF84878F)),
                  ),
                ),
              ],
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () => _openConstraintModal(adr),
                icon: const Icon(Icons.add, size: 14),
                label: Text(
                  'Add Constraint',
                  style: AppTextStyles.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConstraintItem(AdrConstraint c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF181816),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF2D2D28)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFD97706).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c.type.displayName,
              style: AppTextStyles.mono(
                fontSize: 10,
                color: const Color(0xFFD97706),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${c.name}: ${c.sourcePattern} ──> ${c.targetPattern}',
              style: AppTextStyles.mono(fontSize: 11, color: const Color(0xFFDCDCD5)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: c.enforcementMode == EnforcementMode.enforced
                  ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                  : const Color(0xFFF59E0B).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c.enforcementMode.displayName,
              style: AppTextStyles.inter(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: c.enforcementMode == EnforcementMode.enforced
                    ? const Color(0xFFEF4444)
                    : const Color(0xFFF59E0B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.rule_folder_outlined, size: 48, color: Color(0xFF5A5A52)),
          const SizedBox(height: 12),
          Text(
            'No architectural decision records found',
            style: AppTextStyles.instrumentSerif(fontSize: 18, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            'Change your filter criteria or author a new architectural constraint.',
            style: AppTextStyles.inter(fontSize: 12, color: const Color(0xFF9E9E94)),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static List<AdrRecord> _mockDefaultAdrs() {
    return [
      AdrRecord(
        id: 'adr-001',
        projectId: 'current',
        title: 'ADR-001: Strict Layer Boundary Isolation Between UI and Database',
        contextRationale:
            'Direct database queries from Flutter UI components bypass caching, audit logs, and security policies.',
        decision:
            'UI Presentation widgets must never import or call the database directly. All data access must pass through repository services.',
        consequences:
            'Enforces clean separation of concerns and allows caching and mocking in unit tests.',
        status: AdrStatus.approved,
        author: 'Sinchana (Principal Architect)',
        createdAt: DateTime.now().subtract(const Duration(days: 14)),
        updatedAt: DateTime.now().subtract(const Duration(days: 2)),
        constraints: [
          const AdrConstraint(
            id: 'c-01',
            type: ConstraintType.forbiddenDependency,
            name: 'ui-cannot-import-db',
            sourcePattern: 'app/lib/screens/**',
            targetPattern: 'apps/api/src/db/**',
            enforcementMode: EnforcementMode.enforced,
            rationale: 'All UI components must go through ApiService or Repository.',
          ),
        ],
      ),
      AdrRecord(
        id: 'adr-002',
        projectId: 'current',
        title: 'ADR-002: Mandatory Payment Mediator for Checkout and Refund Flows',
        contextRationale:
            'Multiple payment gateways require centralized transaction locking and idempotency guarantees.',
        decision:
            'Order and refund controllers must invoke PaymentMediator before communicating with external gateways.',
        consequences:
            'Ensures all financial transactions maintain ACID properties and zero duplicate charges.',
        status: AdrStatus.approved,
        author: 'Sinchana (Principal Architect)',
        createdAt: DateTime.now().subtract(const Duration(days: 7)),
        updatedAt: DateTime.now().subtract(const Duration(days: 1)),
        constraints: [
          const AdrConstraint(
            id: 'c-02',
            type: ConstraintType.requiredMediator,
            name: 'payments-require-mediator',
            sourcePattern: 'apps/api/src/orders/**',
            targetPattern: 'apps/api/src/gateways/**',
            mediatorPattern: 'apps/api/src/services/payment_mediator.py',
            enforcementMode: EnforcementMode.enforced,
            rationale: 'Must invoke payment mediator to ensure idempotent ledger logging.',
          ),
        ],
      ),
    ];
  }
}
