import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/knowledge/domain/adr_model.dart';
import 'package:app/features/knowledge/presentation/widgets/decision_management_view.dart';
import 'package:app/features/knowledge/presentation/widgets/adr_constraint_modal.dart';

void main() {
  final testAdrs = [
    AdrRecord(
      id: 'adr-test-1',
      projectId: 'test-project',
      title: 'ADR-001: Layer Isolation Test',
      contextRationale: 'Testing layer boundary rationale',
      decision: 'UI Presentation must not touch database',
      consequences: 'Clean separation of concerns',
      status: AdrStatus.approved,
      author: 'Sinchana',
      createdAt: DateTime(2026, 11, 20),
      updatedAt: DateTime(2026, 11, 24),
      constraints: const [
        AdrConstraint(
          id: 'c-1',
          type: ConstraintType.forbiddenDependency,
          name: 'no-direct-db',
          sourcePattern: 'app/lib/screens/**',
          targetPattern: 'apps/api/src/db/**',
          enforcementMode: EnforcementMode.enforced,
          rationale: 'Must use repository',
        ),
      ],
    ),
    AdrRecord(
      id: 'adr-test-2',
      projectId: 'test-project',
      title: 'ADR-002: Payment Mediator Test',
      contextRationale: 'Testing mediator rationale',
      decision: 'Orders must use mediator',
      consequences: 'Idempotency guaranteed',
      status: AdrStatus.draft,
      author: 'Benaka',
      createdAt: DateTime(2026, 11, 21),
      updatedAt: DateTime(2026, 11, 25),
      constraints: const [],
    ),
  ];

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: Scaffold(
        body: child,
      ),
    );
  }

  testWidgets('DecisionManagementView renders ADR cards and filters properly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildTestableWidget(
        DecisionManagementView(initialAdrs: testAdrs),
      ),
    );
    await tester.pumpAndSettle();

    // Verify both ADRs appear initially
    expect(find.text('ADR-001: Layer Isolation Test'), findsOneWidget);
    expect(find.text('ADR-002: Payment Mediator Test'), findsOneWidget);

    // Verify search filter
    await tester.enterText(find.byType(TextField).first, 'Layer');
    await tester.pumpAndSettle();

    expect(find.text('ADR-001: Layer Isolation Test'), findsOneWidget);
    expect(find.text('ADR-002: Payment Mediator Test'), findsNothing);

    // Clear search
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    // Test filter chip: 'Draft'
    await tester.tap(find.text('Draft'));
    await tester.pumpAndSettle();

    expect(find.text('ADR-001: Layer Isolation Test'), findsNothing);
    expect(find.text('ADR-002: Payment Mediator Test'), findsOneWidget);

    // Switch back to 'All'
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    expect(find.text('ADR-001: Layer Isolation Test'), findsOneWidget);
    expect(find.text('ADR-002: Payment Mediator Test'), findsOneWidget);
  });

  testWidgets('AdrConstraintModal allows authoring and saving a constraint',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    AdrConstraint? savedConstraint;

    await tester.pumpWidget(
      buildTestableWidget(
        AdrConstraintModal(
          adrTitle: 'ADR-001: Test',
          onSave: (c) => savedConstraint = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Attach Formal Constraint'), findsOneWidget);

    // Enter fields
    final textFields = find.byType(TextFormField);
    expect(textFields, findsNWidgets(4)); // Name, Source, Target, Rationale

    await tester.enterText(textFields.at(0), 'rule-test-name');
    await tester.enterText(textFields.at(1), 'src/**');
    await tester.enterText(textFields.at(2), 'dst/**');
    await tester.enterText(textFields.at(3), 'Rationale description test');
    await tester.pumpAndSettle();

    // Tap Save
    await tester.tap(find.text('Save Constraint'));
    await tester.pumpAndSettle();

    expect(savedConstraint, isNotNull);
    expect(savedConstraint!.name, 'rule-test-name');
    expect(savedConstraint!.sourcePattern, 'src/**');
    expect(savedConstraint!.targetPattern, 'dst/**');
    expect(savedConstraint!.rationale, 'Rationale description test');
  });
}
