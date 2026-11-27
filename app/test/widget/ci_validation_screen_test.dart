import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/ci_gate/domain/ci_validation_run.dart';
import 'package:app/features/ci_gate/domain/violation_detail.dart';
import 'package:app/features/ci_gate/presentation/ci_validation_screen.dart';
import 'package:app/features/ci_gate/presentation/widgets/violation_detail_card.dart';
import 'package:app/features/ci_gate/presentation/widgets/proof_path_diagram.dart';

void main() {
  final sampleRun = CiValidationRun(
    id: 'run-101',
    projectId: 'test-project',
    pullRequestId: '42',
    pullRequestTitle: 'Add Automated Refund Processing',
    baseBranch: 'main',
    baseSha: 'a1b2c3d4e5f6',
    headBranch: 'feat/refund-auto',
    headSha: 'f6e5d4c3b2a1',
    author: 'Sinchana (Developer)',
    createdAt: DateTime(2026, 11, 27, 10, 30),
    outcome: GateOutcome.block,
    evaluatedRulesCount: 8,
    violations: const [
      ViolationDetail(
        id: 'viol-1',
        adrId: 'ADR-001',
        adrTitle: 'ADR-001: Strict Layer Boundary Isolation Between UI and Database',
        rulePredicate: 'app/screens/** ──> apps/api/src/db/**',
        sourceFile: 'app/screens/refund_screen.dart',
        sourceLine: 42,
        targetFile: 'apps/api/src/db/connection.py',
        targetLine: 12,
        edgeType: 'forbidden import',
        diffSnippet: '@@ -40,3 +40,4 @@\n def process_refund():\n+    import apps.api.src.db.connection\n     db.execute()',
        remediationAdvice: 'Please import and route operations through PaymentService instead of directly calling database.',
        classification: ViolationClassification.newViolation,
        severity: 'BLOCK',
      ),
      ViolationDetail(
        id: 'viol-2',
        adrId: 'ADR-004',
        adrTitle: 'ADR-004: Direct File System Access Deprecated',
        rulePredicate: 'legacy/** ──> os.system',
        sourceFile: 'legacy/file_helper.py',
        sourceLine: 15,
        targetFile: 'os',
        edgeType: 'deprecated call',
        diffSnippet: '@@ -14,2 +14,2 @@\n-    pass\n+    os.system("rm")',
        remediationAdvice: 'Use StorageService abstraction instead of os.system calls.',
        classification: ViolationClassification.preExistingDebt,
        severity: 'WARNING',
      ),
    ],
  );

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('CiValidationScreen renders status pill, branch details, and metrics',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestableWidget(CiValidationScreen(initialRun: sampleRun)));
    await tester.pumpAndSettle();

    // Verify Title & Status
    expect(find.text('PR #42: Add Automated Refund Processing'), findsOneWidget);
    expect(find.text('BLOCK'), findsWidgets);

    // Verify Metric Counts
    expect(find.text('8'), findsOneWidget); // Evaluated rules
    expect(find.text('1'), findsNWidgets(2)); // New violations (1), Debt (1)

    // Verify both violations rendered
    expect(find.byType(ViolationDetailCard), findsNWidgets(2));
    expect(find.text('NEW_VIOLATION'), findsOneWidget);
    expect(find.text('PRE_EXISTING_DEBT'), findsOneWidget);

    // Filter to New Violations Only
    await tester.tap(find.text('New Violations (1)'));
    await tester.pumpAndSettle();

    expect(find.byType(ViolationDetailCard), findsOneWidget);
    expect(find.text('NEW_VIOLATION'), findsOneWidget);
    expect(find.text('PRE_EXISTING_DEBT'), findsNothing);
  });

  testWidgets('ViolationDetailCard expands to show proof path and remediation advice',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildTestableWidget(
        Scaffold(
          body: ViolationDetailCard(violation: sampleRun.violations.first),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially collapsed
    expect(find.byType(ProofPathDiagram), findsNothing);

    // Tap header to expand
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();

    // Verify expanded elements
    expect(find.byType(ProofPathDiagram), findsOneWidget);
    expect(find.text('app/screens/refund_screen.dart:42'), findsOneWidget);
    expect(find.text('apps/api/src/db/connection.py:12'), findsOneWidget);
    expect(find.text('forbidden import'), findsOneWidget);
    expect(find.textContaining('Please import and route operations through PaymentService'), findsOneWidget);
  });

  testWidgets('CiValidationScreen renders clean celebration card when PASS',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final passingRun = CiValidationRun(
      id: 'run-pass',
      projectId: 'test-project',
      pullRequestId: '43',
      pullRequestTitle: 'Refactor Clean Architecture Components',
      baseBranch: 'main',
      baseSha: 'a1b2c3d',
      headBranch: 'feat/clean-arch',
      headSha: 'c3d4e5f',
      author: 'Sinchana',
      createdAt: DateTime.now(),
      outcome: GateOutcome.pass,
      evaluatedRulesCount: 12,
      violations: const [],
    );

    await tester.pumpWidget(buildTestableWidget(CiValidationScreen(initialRun: passingRun)));
    await tester.pumpAndSettle();

    expect(find.text('PASS'), findsOneWidget);
    expect(find.text('All Architectural Constraints Satisfied'), findsOneWidget);
    expect(find.byType(ViolationDetailCard), findsNothing);
  });
}
