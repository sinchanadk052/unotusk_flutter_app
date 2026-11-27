import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/adr_model.dart';
import 'adr_constraint_modal.dart';

class DecisionManagementView extends StatefulWidget {
  final UnoPalette? palette;
  final List<AdrRecord> initialAdrs;
  final ValueChanged<List<AdrRecord>>? onAdrsChanged;
  final void Function(AdrRecord adr, AdrConstraint constraint)?
      onConstraintAdded;

  const DecisionManagementView({
    super.key,
    this.palette,
    this.initialAdrs = const [],
    this.onAdrsChanged,
    this.onConstraintAdded,
  });

  @override
  State<DecisionManagementView> createState() => _DecisionManagementViewState();
}

class _DecisionManagementViewState extends State<DecisionManagementView> {
  UnoPalette get p => widget.palette ?? UnoPalette.dark;

  late List<AdrRecord> _adrs;
  String _selectedFilter = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _adrs = List.from(widget.initialAdrs);
  }

  @override
  void didUpdateWidget(covariant DecisionManagementView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialAdrs != oldWidget.initialAdrs) {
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
      palette: p,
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
          backgroundColor: p.bgElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: p.div),
          ),
          title: Text(
            'Supersede Decision Record',
            style: AppTextStyles.ibmPlexSerif(fontSize: 18, color: p.text),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mark "${adr.title}" as superseded by an updated architectural decision.',
                style: UnoTypography.body(fontSize: 12, color: p.textSec),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                style: UnoTypography.body(fontSize: 13, color: p.text),
                decoration: InputDecoration(
                  hintText: 'Superseding ADR ID (e.g. ADR-014)',
                  hintStyle: UnoTypography.body(color: p.textSec, fontSize: 13),
                  filled: true,
                  fillColor: p.bgSurface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.accent)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: UnoTypography.body(color: p.textSec, fontSize: 13)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.bgBase),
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
              child: const Text('Confirm Supersede', style: TextStyle(fontWeight: FontWeight.w600)),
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
          backgroundColor: p.bgElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: p.div),
          ),
          title: Text(
            'Add Time-Bounded Exception Waiver',
            style: AppTextStyles.ibmPlexSerif(fontSize: 18, color: p.text),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Temporarily waive constraint checks for a specific file or module path.',
                style: UnoTypography.body(fontSize: 12, color: p.textSec),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pathController,
                style: UnoTypography.mono(fontSize: 12, color: p.text),
                decoration: InputDecoration(
                  hintText: 'Waived Path (e.g. legacy/payments/old_gateway.py)',
                  hintStyle: UnoTypography.mono(color: p.textSec, fontSize: 11),
                  filled: true,
                  fillColor: p.bgSurface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.accent)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: rationaleController,
                maxLines: 2,
                style: UnoTypography.body(fontSize: 12, color: p.text),
                decoration: InputDecoration(
                  hintText: 'Waiver Rationale / Migration Target...',
                  hintStyle: UnoTypography.body(color: p.textSec, fontSize: 12),
                  filled: true,
                  fillColor: p.bgSurface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.div)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.accent)),
                  contentPadding: const EdgeInsets.all(10),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: UnoTypography.body(color: p.textSec, fontSize: 13)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.bgBase),
              onPressed: () {
                final path = pathController.text.trim();
                if (path.isNotEmpty) {
                  final ex = AdrException(
                    id: UniqueKey().toString(),
                    constraintId: adr.constraints.isNotEmpty ? adr.constraints.first.id : 'general',
                    waivedPath: path,
                    rationale: rationaleController.text.trim(),
                    approvedBy: 'Architect',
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
              child: const Text('Grant Waiver', style: TextStyle(fontWeight: FontWeight.w600)),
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
      color: p.bgBase,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toolbar: Search + Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                // Search Field
                Expanded(
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.bgElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.div),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: UnoTypography.body(fontSize: 13, color: p.text),
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search architectural decisions, rules, patterns...',
                        hintStyle: UnoTypography.body(
                          fontSize: 12,
                          color: p.textSec,
                        ),
                        prefixIcon: Icon(LucideIcons.search, size: 16, color: p.textSec),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),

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

          Divider(color: p.div, height: 1),

          // ADR List
          Expanded(
            child: adrs.isEmpty
                ? _buildEmptyState()
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: adrs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? p.accent.withValues(alpha: 0.16) : p.bgSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? p.accent : p.div,
          ),
        ),
        child: Text(
          label,
          style: UnoTypography.body(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? p.accent : p.textSec,
          ),
        ),
      ),
    );
  }

  Widget _buildAdrCard(AdrRecord adr) {
    Color statusColor;
    switch (adr.status) {
      case AdrStatus.approved:
        statusColor = p.live;
        break;
      case AdrStatus.draft:
        statusColor = const Color(0xFFF59E0B);
        break;
      case AdrStatus.superseded:
        statusColor = p.neutral;
        break;
      case AdrStatus.rejected:
        statusColor = const Color(0xFFEF4444);
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.div),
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
                      style: AppTextStyles.ibmPlexSerif(
                        fontSize: 18,
                        color: p.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Author: ${adr.author} • Updated: ${_formatDate(adr.updatedAt)}',
                      style: UnoTypography.mono(
                        fontSize: 11,
                        color: p.textSec,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                ),
                child: Text(
                  adr.status.displayName,
                  style: UnoTypography.mono(
                    fontSize: 10,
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
            style: UnoTypography.body(
              fontSize: 13,
              color: p.textSec,
              height: 1.45,
            ),
          ),

          if (adr.supersedingAdrId != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(LucideIcons.history, size: 14, color: p.neutral),
                const SizedBox(width: 6),
                Text(
                  'Superseded by decision: ${adr.supersedingAdrId}',
                  style: UnoTypography.mono(
                    fontSize: 11,
                    color: p.neutral,
                  ),
                ),
              ],
            ),
          ],

          if (adr.exceptions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.shieldAlert, size: 14, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${adr.exceptions.length} Active Exception Waiver(s) granted on this decision.',
                      style: UnoTypography.body(fontSize: 11, color: const Color(0xFFF59E0B)),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Constraints Section
          Row(
            children: [
              Text(
                'FORMAL CONSTRAINTS (${adr.constraints.length})',
                style: UnoTypography.mono(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: p.textSec,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (adr.constraints.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: p.bgElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.div),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.info, size: 15, color: p.textSec),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No formal machine-executable constraints attached to this decision yet.',
                      style: UnoTypography.body(fontSize: 12, color: p.textSec),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: adr.constraints.map((c) => _buildConstraintItem(c)).toList(),
            ),

          const SizedBox(height: 14),

          // Card Action Buttons
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: p.div),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () => _addWaiverException(adr),
                icon: Icon(LucideIcons.shield, size: 13, color: p.textSec),
                label: Text(
                  'Add Waiver',
                  style: UnoTypography.body(fontSize: 12, color: p.textSec),
                ),
              ),
              if (adr.status != AdrStatus.superseded) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: p.div),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onPressed: () => _markSuperseded(adr),
                  icon: Icon(LucideIcons.archive, size: 13, color: p.neutral),
                  label: Text(
                    'Supersede',
                    style: UnoTypography.body(fontSize: 12, color: p.neutral),
                  ),
                ),
              ],
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.bgBase,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () => _openConstraintModal(adr),
                icon: const Icon(LucideIcons.plus, size: 14),
                label: Text(
                  'Add Constraint',
                  style: UnoTypography.body(
                    fontSize: 12,
                    color: p.bgBase,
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
        color: p.bgElevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: p.div),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE8A455).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c.type.displayName,
              style: UnoTypography.mono(
                fontSize: 10,
                color: const Color(0xFFE8A455),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${c.name}: ${c.sourcePattern} ──> ${c.targetPattern}',
              style: UnoTypography.mono(fontSize: 11, color: p.text),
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
              style: UnoTypography.mono(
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
          Icon(LucideIcons.scale, size: 44, color: p.div),
          const SizedBox(height: 12),
          Text(
            'No architectural decision records found',
            style: AppTextStyles.ibmPlexSerif(fontSize: 18, color: p.text),
          ),
          const SizedBox(height: 6),
          Text(
            'Change your filter criteria or author a new architectural constraint.',
            style: UnoTypography.body(fontSize: 12, color: p.textSec),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}
