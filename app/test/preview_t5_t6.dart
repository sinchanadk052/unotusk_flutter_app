import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/app/theme/app_colors.dart';
import 'package:app/app/theme/app_text_styles.dart';
import 'package:app/features/ci_gate/domain/ci_validation_run.dart';
import 'package:app/features/ci_gate/presentation/ci_validation_screen.dart';
import 'package:app/features/impact/domain/blast_radius_node.dart';
import 'package:app/features/impact/presentation/impact_graph_viewer.dart';
import 'package:app/features/knowledge/domain/adr_model.dart';
import 'package:app/features/knowledge/presentation/widgets/decision_management_view.dart';

void main() {
  runApp(
    const ProviderScope(
      child: T5T6InteractivePreviewApp(),
    ),
  );
}

class T5T6InteractivePreviewApp extends StatefulWidget {
  const T5T6InteractivePreviewApp({super.key});

  @override
  State<T5T6InteractivePreviewApp> createState() =>
      _T5T6InteractivePreviewAppState();
}

class _T5T6InteractivePreviewAppState extends State<T5T6InteractivePreviewApp> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Unotusk T5/T6 Desktop Preview',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF181816),
        canvasColor: const Color(0xFF22221F),
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFF181816),
        appBar: AppBar(
          backgroundColor: const Color(0xFF22221F),
          elevation: 0,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFD97706),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'UNOTUSK',
                  style: AppTextStyles.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF181816),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Text(
                'Track T5 / T6 Feature Preview',
                style: AppTextStyles.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate100,
                ),
              ),
              const Spacer(),
              _buildTabButton(0, 'T5: Decision Management', Icons.rule_folder_outlined),
              const SizedBox(width: 8),
              _buildTabButton(1, 'T5: CI Pre-Merge Gate', Icons.verified_user_outlined),
              const SizedBox(width: 8),
              _buildTabButton(2, 'T6: Blast Radius Visualizer', Icons.radar_outlined),
            ],
          ),
        ),
        body: IndexedStack(
          index: _selectedTab,
          children: [
            // Tab 0: Decision Management Interface (Task 1)
            DecisionManagementView(
              initialAdrs: AdrRecord.sampleRecords(),
            ),
            // Tab 1: CI Pre-Merge Gate Audit Dashboard (Task 2)
            CiValidationScreen(
              initialRun: CiValidationRun.sampleRun(),
            ),
            // Tab 2: T6 Blast Radius Multi-Hop Graph (Task 3)
            ImpactGraphViewer(
              graph: BlastRadiusGraph.sample(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(int index, String label, IconData icon) {
    final isSelected = _selectedTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFD97706) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? const Color(0xFFD97706) : const Color(0xFF33332D),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? const Color(0xFF181816) : const Color(0xFF9E9E94),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTextStyles.inter(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? const Color(0xFF181816) : const Color(0xFFE5E5DF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
