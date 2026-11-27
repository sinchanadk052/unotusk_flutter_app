import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/ci_gate_repository.dart';
import '../domain/ci_validation_run.dart';
import '../domain/violation_detail.dart';

class CiGateState {
  final AsyncValue<CiValidationRun?> runAsync;
  final List<CiValidationRun> historyRuns;
  final String filterClassification; // 'ALL', 'NEW', 'DEBT'
  final String searchQuery;

  const CiGateState({
    required this.runAsync,
    this.historyRuns = const [],
    this.filterClassification = 'ALL',
    this.searchQuery = '',
  });

  CiGateState copyWith({
    AsyncValue<CiValidationRun?>? runAsync,
    List<CiValidationRun>? historyRuns,
    String? filterClassification,
    String? searchQuery,
  }) {
    return CiGateState(
      runAsync: runAsync ?? this.runAsync,
      historyRuns: historyRuns ?? this.historyRuns,
      filterClassification: filterClassification ?? this.filterClassification,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  List<ViolationDetail> get filteredViolations {
    final run = runAsync.value;
    if (run == null) return [];

    return run.violations.where((v) {
      if (filterClassification == 'NEW' &&
          v.classification != ViolationClassification.newViolation) {
        return false;
      }
      if (filterClassification == 'DEBT' &&
          v.classification != ViolationClassification.preExistingDebt) {
        return false;
      }
      if (searchQuery.isNotEmpty) {
        final q = searchQuery.toLowerCase();
        final matchTitle = v.adrTitle.toLowerCase().contains(q);
        final matchRule = v.rulePredicate.toLowerCase().contains(q);
        final matchSource = v.sourceFile.toLowerCase().contains(q);
        final matchTarget = v.targetFile.toLowerCase().contains(q);
        if (!matchTitle && !matchRule && !matchSource && !matchTarget) {
          return false;
        }
      }
      return true;
    }).toList();
  }
}

class CiGateNotifier extends StateNotifier<CiGateState> {
  final CiGateRepository _repository;
  final String _projectId;

  CiGateNotifier(this._repository, this._projectId)
      : super(const CiGateState(runAsync: AsyncValue.loading())) {
    loadLatestRun();
  }

  Future<void> loadLatestRun() async {
    state = state.copyWith(runAsync: const AsyncValue.loading());
    try {
      final runs = await _repository.getValidationRuns(_projectId);
      if (runs.isNotEmpty) {
        state = state.copyWith(
          runAsync: AsyncValue.data(runs.first),
          historyRuns: runs,
        );
      } else {
        state = state.copyWith(
          runAsync: const AsyncValue.data(null),
          historyRuns: const [],
        );
      }
    } catch (e, st) {
      state = state.copyWith(runAsync: AsyncValue.error(e, st));
    }
  }

  Future<void> selectRun(String runId) async {
    state = state.copyWith(runAsync: const AsyncValue.loading());
    try {
      final run = await _repository.getValidationRunDetail(_projectId, runId);
      state = state.copyWith(runAsync: AsyncValue.data(run));
    } catch (e, st) {
      state = state.copyWith(runAsync: AsyncValue.error(e, st));
    }
  }

  Future<void> triggerValidation({
    required String pullRequestId,
    required String headSha,
  }) async {
    state = state.copyWith(runAsync: const AsyncValue.loading());
    try {
      final run = await _repository.triggerValidation(
        _projectId,
        pullRequestId: pullRequestId,
        headSha: headSha,
      );
      if (run != null) {
        state = state.copyWith(
          runAsync: AsyncValue.data(run),
          historyRuns: [run, ...state.historyRuns],
        );
      } else {
        state = state.copyWith(
          runAsync: const AsyncValue.data(null),
        );
      }
    } catch (e, st) {
      state = state.copyWith(runAsync: AsyncValue.error(e, st));
    }
  }

  void setFilterClassification(String classification) {
    state = state.copyWith(filterClassification: classification);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }
}

final ciGateNotifierProvider =
    StateNotifierProvider.family<CiGateNotifier, CiGateState, String>(
  (ref, projectId) {
    final repo = ref.watch(ciGateRepositoryProvider);
    return CiGateNotifier(repo, projectId);
  },
);
