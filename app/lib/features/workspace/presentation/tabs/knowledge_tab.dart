import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/widgets/error_state_view.dart';
import '../../../../core/widgets/loading_state_view.dart';
import '../../../ci_gate/domain/ci_validation_run.dart';
import '../../../ci_gate/presentation/ci_validation_screen.dart';
import '../../../knowledge/data/decision_repository.dart';
import '../../../knowledge/presentation/widgets/decision_management_view.dart';
import '../../data/workspace_repository.dart';
import '../../domain/project_knowledge.dart';
import '../widgets/knowledge_card.dart';
import '../widgets/knowledge_form_dialog.dart';
import '../workspace_controller.dart';

class KnowledgeTab extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final void Function(int tabIndex)? onNavigateToTab;
  final void Function(String filePath)? onNavigateToFile;

  const KnowledgeTab({
    super.key,
    required this.projectId,
    required this.projectName,
    this.onNavigateToTab,
    this.onNavigateToFile,
  });

  @override
  ConsumerState<KnowledgeTab> createState() => _KnowledgeTabState();
}

class _KnowledgeTabState extends ConsumerState<KnowledgeTab> {
  int _activeSubViewIndex = 0; // 0: Knowledge, 1: Decisions & Constraints (ADR)
  String? _selectedCategory;
  String? _selectedStatus = 'ACTIVE';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateDialog() async {
    await showDialog(
      context: context,
      builder: (ctx) => KnowledgeFormDialog(
        onSave: ({
          required String category,
          required String title,
          required String content,
          String? relatedFilePath,
          String? relatedSymbol,
        }) async {
          await ref.read(workspaceRepositoryProvider).createKnowledge(
                widget.projectId,
                category: category,
                title: title,
                content: content,
                relatedFilePath: relatedFilePath,
                relatedSymbol: relatedSymbol,
              );
          ref.invalidate(projectKnowledgeListProvider);
        },
      ),
    );
  }

  Future<void> _openEditDialog(ProjectKnowledge item) async {
    await showDialog(
      context: context,
      builder: (ctx) => KnowledgeFormDialog(
        initialItem: item,
        onSave: ({
          required String category,
          required String title,
          required String content,
          String? relatedFilePath,
          String? relatedSymbol,
        }) async {
          await ref.read(workspaceRepositoryProvider).updateKnowledge(
                widget.projectId,
                item.id,
                category: category,
                title: title,
                content: content,
              );
          ref.invalidate(projectKnowledgeListProvider);
        },
      ),
    );
  }

  Future<void> _toggleArchive(ProjectKnowledge item) async {
    try {
      if (item.status == 'ARCHIVED') {
        await ref.read(workspaceRepositoryProvider).restoreKnowledge(widget.projectId, item.id);
      } else {
        await ref.read(workspaceRepositoryProvider).archiveKnowledge(widget.projectId, item.id);
      }
      ref.invalidate(projectKnowledgeListProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Operation failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final knowledgeAsync = ref.watch(
      projectKnowledgeListProvider((
        projectId: widget.projectId,
        category: _selectedCategory,
        status: _selectedStatus,
      )),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mode Selector Bar
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF22221F),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF2D2D28)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSubViewButton(0, 'Knowledge Context', Icons.menu_book_outlined),
                const SizedBox(width: 4),
                _buildSubViewButton(1, 'Decisions & Constraints (T5)', Icons.rule_folder_outlined),
                const SizedBox(width: 4),
                _buildSubViewButton(2, 'CI Pre-Merge Audit Gate (T5)', Icons.verified_user_outlined),
              ],
            ),
          ),
        ),
        if (_activeSubViewIndex == 1)
          Expanded(
            child: DecisionManagementView(
              initialAdrs: ref.watch(projectAdrsProvider(widget.projectId)).value ?? const [],
            ),
          )
        else if (_activeSubViewIndex == 2)
          Expanded(
            child: CiValidationScreen(
              initialRun: CiValidationRun.sampleRun(projectId: widget.projectId),
            ),
          )
        else ...[
          // Controls Row: Search + Category Filter + Status Filter + Add Button
        Row(
          children: [
            // Search Input
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: _searchController,
                  textAlignVertical: TextAlignVertical.center,
                  style: AppTextStyles.bodySmall,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search knowledge context...',
                    hintStyle: AppTextStyles.bodySmall.copyWith(color: AppColors.slate400),
                    prefixIcon: const Icon(Icons.search, size: 16, color: AppColors.slate400),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 38),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 14, color: AppColors.slate500),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 38),
                    contentPadding: const EdgeInsets.only(right: 10),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.slate200)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppColors.slate200)),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim().toLowerCase();
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Category Filter Dropdown
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.slate200),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedCategory,
                  hint: Text('All Categories', style: AppTextStyles.bodySmall),
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.slate800),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('All Categories')),
                    DropdownMenuItem(value: 'ARCHITECTURE_DECISION', child: Text('Architecture Decision')),
                    DropdownMenuItem(value: 'BUSINESS_RULE', child: Text('Business Rule')),
                    DropdownMenuItem(value: 'INTENT', child: Text('Intent')),
                    DropdownMenuItem(value: 'CONSTRAINT', child: Text('Constraint')),
                    DropdownMenuItem(value: 'EXCEPTION', child: Text('Exception')),
                    DropdownMenuItem(value: 'CRITICAL_COMPONENT', child: Text('Critical Component')),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedCategory = val;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Status Filter Dropdown
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.slate200),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedStatus,
                  hint: Text('All Status', style: AppTextStyles.bodySmall),
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.slate800),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('All Status')),
                    DropdownMenuItem(value: 'ACTIVE', child: Text('Active Only')),
                    DropdownMenuItem(value: 'ARCHIVED', child: Text('Archived Only')),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedStatus = val;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Add Knowledge Button
            ElevatedButton.icon(
              onPressed: _openCreateDialog,
              icon: const Icon(Icons.add, size: 14),
              label: const Text('Add Knowledge'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.slate900,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Knowledge Feed
        Expanded(
          child: knowledgeAsync.when(
            loading: () => const LoadingStateView(message: 'Loading knowledge items...'),
            error: (err, stack) => ErrorStateView(
              message: err.toString(),
              onRetry: () => ref.invalidate(projectKnowledgeListProvider),
            ),
            data: (items) {
              final filtered = items.where((item) {
                if (_searchQuery.isEmpty) return true;
                return item.title.toLowerCase().contains(_searchQuery) ||
                    item.content.toLowerCase().contains(_searchQuery) ||
                    (item.relatedFilePath?.toLowerCase().contains(_searchQuery) ?? false);
              }).toList();

              if (filtered.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lightbulb_outline, size: 36, color: AppColors.slate300),
                        const SizedBox(height: 12),
                        Text(
                          'No project knowledge items found',
                          style: AppTextStyles.h2.copyWith(fontSize: 15, color: AppColors.slate700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Document architecture choices, constraints, or business rules to ground the engine.',
                          style: AppTextStyles.bodySmall.copyWith(color: AppColors.slate400),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  return KnowledgeCard(
                    item: item,
                    onEdit: () => _openEditDialog(item),
                    onArchiveOrRestore: () => _toggleArchive(item),
                    onNavigateToFile: (filePath) {
                      if (widget.onNavigateToFile != null) {
                        widget.onNavigateToFile!(filePath);
                      } else {
                        widget.onNavigateToTab?.call(3);
                      }
                    },
                  );
                },
              );
            },
          ),
        ),
        ],
      ],
    );
  }

  Widget _buildSubViewButton(int index, String label, IconData icon) {
    final isSelected = _activeSubViewIndex == index;
    return InkWell(
      onTap: () => setState(() => _activeSubViewIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFD97706).withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: isSelected ? Border.all(color: const Color(0xFFD97706), width: 1.0) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? const Color(0xFFD97706) : const Color(0xFF9E9E94),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.inter(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF9E9E94),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
