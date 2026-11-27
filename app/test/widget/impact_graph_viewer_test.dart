import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/impact/domain/blast_radius_node.dart';
import 'package:app/features/impact/presentation/impact_graph_viewer.dart';
import 'package:app/features/impact/presentation/widgets/blast_radius_controls.dart';
import 'package:app/features/impact/presentation/widgets/impacted_symbol_inspector.dart';

void main() {
  final sampleGraph = BlastRadiusGraph(
    rootSymbol: 'PaymentService.processRefund()',
    rootFilePath: 'apps/api/src/services/payment_service.py',
    maxDepth: 3,
    nodes: const [
      BlastRadiusNode(
        id: 'node-0',
        label: 'PaymentService.processRefund',
        filePath: 'apps/api/src/services/payment_service.py',
        lineNumber: 45,
        symbolType: 'method',
        hopDistance: 0,
        isBreakingChange: false,
        codeSnippet: 'def processRefund(order_id: str, amount: float):',
      ),
      BlastRadiusNode(
        id: 'node-1',
        label: 'RefundController.handlePost',
        filePath: 'apps/api/src/controllers/refund.py',
        lineNumber: 12,
        symbolType: 'function',
        hopDistance: 1,
        isBreakingChange: true,
        codeSnippet: 'payment_service.processRefund(req.order_id, req.amt)',
        incomingEdges: ['node-0'],
      ),
      BlastRadiusNode(
        id: 'node-2',
        label: 'WebhookListener.onStripeEvent',
        filePath: 'apps/api/src/webhooks/stripe.py',
        lineNumber: 88,
        symbolType: 'function',
        hopDistance: 2,
        isBreakingChange: false,
        incomingEdges: ['node-1'],
      ),
    ],
    edges: const [
      BlastRadiusEdge(
        sourceId: 'node-0',
        targetId: 'node-1',
        edgeType: 'calls',
        line: 12,
      ),
      BlastRadiusEdge(
        sourceId: 'node-1',
        targetId: 'node-2',
        edgeType: 'dispatches',
        line: 88,
      ),
    ],
  );

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('ImpactGraphViewer renders root and multi-hop dependent nodes',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      buildTestableWidget(
        ImpactGraphViewer(graph: sampleGraph),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Controls & Legend
    expect(find.byType(BlastRadiusControls), findsOneWidget);
    expect(find.text('3 / 5 Hops'), findsOneWidget);

    // Verify Nodes render
    expect(find.text('PaymentService.processRefund'), findsOneWidget);
    expect(find.text('RefundController.handlePost'), findsOneWidget);
    expect(find.text('WebhookListener.onStripeEvent'), findsOneWidget);

    // Initially inspector is hidden
    expect(find.byType(ImpactedSymbolInspector), findsNothing);

    // Tap on Node 1 (RefundController)
    await tester.tap(find.text('RefundController.handlePost'));
    await tester.pumpAndSettle();

    // Verify Inspector opens
    expect(find.byType(ImpactedSymbolInspector), findsOneWidget);
    expect(find.text('DIRECT DEPENDENT (1-HOP)'), findsOneWidget);
    expect(find.textContaining('Potential Breaking Change'), findsOneWidget);

    // Tap Close on Inspector
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.byType(ImpactedSymbolInspector), findsNothing);
  });

  testWidgets('BlastRadiusControls depth slider changes trigger callback',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    int? changedDepth;

    await tester.pumpWidget(
      buildTestableWidget(
        Scaffold(
          body: BlastRadiusControls(
            currentDepth: 3,
            onDepthChanged: (d) => changedDepth = d,
            showBreakingOnly: false,
            onToggleBreakingOnly: (_) {},
            onResetZoom: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 / 5 Hops'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(changedDepth, isNotNull);
  });
}
