import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/core/network/api_client.dart';
import 'package:app/core/storage/storage_service.dart';
import 'package:app/features/impact/application/impact_notifier.dart';
import 'package:app/features/impact/data/impact_repository.dart';
import 'package:app/features/impact/domain/blast_radius_node.dart';

class MockImpactRepository extends ImpactRepository {
  MockImpactRepository(super.apiClient);

  int lastRequestedDepth = 3;
  bool returnEmpty = false;

  @override
  Future<BlastRadiusGraph> getBlastRadius(
    String projectId, {
    required String symbol,
    required String filePath,
    int maxDepth = 3,
  }) async {
    lastRequestedDepth = maxDepth;
    if (returnEmpty) {
      return BlastRadiusGraph.empty(
        rootSymbol: symbol,
        rootFilePath: filePath,
        maxDepth: maxDepth,
      );
    }
    return BlastRadiusGraph.sample();
  }
}

void main() {
  late MockImpactRepository mockRepo;
  late ImpactNotifier notifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final client = ApiClient(storage);
    mockRepo = MockImpactRepository(client);
    notifier = ImpactNotifier(mockRepo, 'test-project-1');
  });

  group('ImpactNotifier & ImpactState', () {
    test('initializes and loads blast radius graph', () async {
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.graphAsync.hasValue, isTrue);
      final graph = notifier.state.graphAsync.value!;
      expect(graph.rootSymbol, 'PaymentService.processRefund()');
      expect(graph.nodes.length, 5);
      expect(notifier.state.currentDepth, 3);
      expect(notifier.state.showBreakingOnly, isFalse);
    });

    test('setDepth updates depth and queries repository with new depth',
        () async {
      await Future.delayed(const Duration(milliseconds: 50));

      notifier.setDepth(5);
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.currentDepth, 5);
      expect(mockRepo.lastRequestedDepth, 5);
    });

    test('toggleBreakingOnly toggles boolean filter state', () async {
      await Future.delayed(const Duration(milliseconds: 50));

      notifier.toggleBreakingOnly(true);
      expect(notifier.state.showBreakingOnly, isTrue);

      notifier.toggleBreakingOnly(false);
      expect(notifier.state.showBreakingOnly, isFalse);
    });

    test('selectNode and clearSelection manages selected blast node', () async {
      await Future.delayed(const Duration(milliseconds: 50));

      const testNode = BlastRadiusNode(
        id: 'node-test',
        label: 'TestComponent',
        filePath: 'test.py',
        symbolType: 'class',
        hopDistance: 1,
      );

      notifier.selectNode(testNode);
      expect(notifier.state.selectedNode, isNotNull);
      expect(notifier.state.selectedNode?.id, 'node-test');

      notifier.clearSelection();
      expect(notifier.state.selectedNode, isNull);
    });

    test('handles empty dependency graphs cleanly without crashing', () async {
      mockRepo.returnEmpty = true;
      final emptyNotifier = ImpactNotifier(mockRepo, 'empty-project');
      await Future.delayed(const Duration(milliseconds: 50));

      expect(emptyNotifier.state.graphAsync.hasValue, isTrue);
      expect(emptyNotifier.state.graphAsync.value!.nodes, isEmpty);
    });
  });
}
