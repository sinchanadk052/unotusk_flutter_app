import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/core/network/api_client.dart';
import 'package:app/core/storage/storage_service.dart';
import 'package:app/features/ci_gate/application/ci_gate_notifier.dart';
import 'package:app/features/ci_gate/data/ci_gate_repository.dart';
import 'package:app/features/ci_gate/domain/ci_validation_run.dart';

class MockCiGateRepository extends CiGateRepository {
  MockCiGateRepository(super.apiClient);

  List<CiValidationRun> mockRuns = [
    CiValidationRun.sampleRun(projectId: 'test-proj')
  ];

  @override
  Future<List<CiValidationRun>> getValidationRuns(String projectId) async {
    return mockRuns;
  }

  @override
  Future<CiValidationRun?> getValidationRunDetail(
      String projectId, String runId) async {
    return mockRuns.first;
  }

  @override
  Future<CiValidationRun?> triggerValidation(
    String projectId, {
    required String pullRequestId,
    required String headSha,
  }) async {
    final run = CiValidationRun.sampleRun(projectId: projectId);
    return run;
  }
}

void main() {
  late MockCiGateRepository mockRepo;
  late CiGateNotifier notifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final client = ApiClient(storage);
    mockRepo = MockCiGateRepository(client);
    notifier = CiGateNotifier(mockRepo, 'test-proj');
  });

  group('CiGateNotifier & CiGateState', () {
    test('initializes and loads latest run into state', () async {
      // Allow async loading to finish
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.runAsync.hasValue, isTrue);
      final run = notifier.state.runAsync.value!;
      expect(run.projectId, 'test-proj');
      expect(run.pullRequestId, 'PR-142');
      expect(notifier.state.historyRuns.length, 1);
    });

    test('filteredViolations respects filterClassification ALL, NEW, DEBT',
        () async {
      await Future.delayed(const Duration(milliseconds: 50));

      // Default is ALL
      expect(notifier.state.filterClassification, 'ALL');
      expect(notifier.state.filteredViolations.length, 2);

      // Filter NEW
      notifier.setFilterClassification('NEW');
      expect(notifier.state.filteredViolations.length, 1);
      expect(notifier.state.filteredViolations.first.id, 'v-1');

      // Filter DEBT
      notifier.setFilterClassification('DEBT');
      expect(notifier.state.filteredViolations.length, 1);
      expect(notifier.state.filteredViolations.first.id, 'v-2');
    });

    test('searchQuery filters violations by keyword', () async {
      await Future.delayed(const Duration(milliseconds: 50));

      notifier.setSearchQuery('refund_controller');
      expect(notifier.state.filteredViolations.length, 1);
      expect(notifier.state.filteredViolations.first.sourceFile,
          contains('refund_controller.py'));

      notifier.setSearchQuery('non_existent_symbol');
      expect(notifier.state.filteredViolations.isEmpty, isTrue);

      notifier.setSearchQuery('');
      expect(notifier.state.filteredViolations.length, 2);
    });

    test('triggerValidation calls repository and prepends to history',
        () async {
      await Future.delayed(const Duration(milliseconds: 50));

      await notifier.triggerValidation(
        pullRequestId: 'PR-999',
        headSha: 'abc1234',
      );

      expect(notifier.state.runAsync.hasValue, isTrue);
      expect(notifier.state.historyRuns.length, 2);
    });

    test('handles empty runs cleanly without injecting dummy sample data', () async {
      mockRepo.mockRuns = [];
      final emptyNotifier = CiGateNotifier(mockRepo, 'empty-proj');
      await Future.delayed(const Duration(milliseconds: 50));

      expect(emptyNotifier.state.runAsync.value, isNull);
      expect(emptyNotifier.state.historyRuns, isEmpty);
    });
  });
}
