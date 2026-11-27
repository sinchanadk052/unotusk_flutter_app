import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/impact_repository.dart';
import '../domain/blast_radius_node.dart';

class ImpactState {
  final AsyncValue<BlastRadiusGraph> graphAsync;
  final int currentDepth;
  final bool showBreakingOnly;
  final BlastRadiusNode? selectedNode;
  final String rootSymbol;
  final String rootFilePath;

  const ImpactState({
    required this.graphAsync,
    this.currentDepth = 3,
    this.showBreakingOnly = false,
    this.selectedNode,
    this.rootSymbol = 'PaymentService.processRefund()',
    this.rootFilePath = 'apps/api/src/services/payment_service.py',
  });

  ImpactState copyWith({
    AsyncValue<BlastRadiusGraph>? graphAsync,
    int? currentDepth,
    bool? showBreakingOnly,
    BlastRadiusNode? selectedNode,
    bool clearSelectedNode = false,
    String? rootSymbol,
    String? rootFilePath,
  }) {
    return ImpactState(
      graphAsync: graphAsync ?? this.graphAsync,
      currentDepth: currentDepth ?? this.currentDepth,
      showBreakingOnly: showBreakingOnly ?? this.showBreakingOnly,
      selectedNode: clearSelectedNode ? null : (selectedNode ?? this.selectedNode),
      rootSymbol: rootSymbol ?? this.rootSymbol,
      rootFilePath: rootFilePath ?? this.rootFilePath,
    );
  }
}

class ImpactNotifier extends StateNotifier<ImpactState> {
  final ImpactRepository _repository;
  final String _projectId;

  ImpactNotifier(this._repository, this._projectId)
      : super(const ImpactState(graphAsync: AsyncValue.loading())) {
    loadBlastRadius();
  }

  Future<void> loadBlastRadius({
    String? symbol,
    String? filePath,
    int? depth,
  }) async {
    final targetSymbol = symbol ?? state.rootSymbol;
    final targetFilePath = filePath ?? state.rootFilePath;
    final targetDepth = depth ?? state.currentDepth;

    state = state.copyWith(
      graphAsync: const AsyncValue.loading(),
      rootSymbol: targetSymbol,
      rootFilePath: targetFilePath,
      currentDepth: targetDepth,
      clearSelectedNode: true,
    );

    try {
      final graph = await _repository.getBlastRadius(
        _projectId,
        symbol: targetSymbol,
        filePath: targetFilePath,
        maxDepth: targetDepth,
      );
      state = state.copyWith(
        graphAsync: AsyncValue.data(graph),
      );
    } catch (e, st) {
      state = state.copyWith(
        graphAsync: AsyncValue.error(e, st),
      );
    }
  }

  void setDepth(int depth) {
    if (depth == state.currentDepth) return;
    loadBlastRadius(depth: depth);
  }

  void toggleBreakingOnly(bool value) {
    state = state.copyWith(showBreakingOnly: value);
  }

  void selectNode(BlastRadiusNode? node) {
    state = state.copyWith(selectedNode: node);
  }

  void clearSelection() {
    state = state.copyWith(clearSelectedNode: true);
  }
}

final impactNotifierProvider =
    StateNotifierProvider.family<ImpactNotifier, ImpactState, String>(
  (ref, projectId) {
    final repo = ref.watch(impactRepositoryProvider);
    return ImpactNotifier(repo, projectId);
  },
);
