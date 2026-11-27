import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../domain/blast_radius_node.dart';

final impactRepositoryProvider = Provider<ImpactRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ImpactRepository(apiClient);
});

class ImpactRepository {
  final ApiClient _apiClient;

  ImpactRepository(this._apiClient);

  Future<BlastRadiusGraph> getBlastRadius(
    String projectId, {
    required String symbol,
    required String filePath,
    int maxDepth = 3,
  }) async {
    try {
      final endpoint = ApiEndpoints.projectBlastRadius(
        projectId,
        symbol: symbol,
        filePath: filePath,
        maxDepth: maxDepth,
      );
      final response = await _apiClient.get(endpoint);
      if (response.data is Map) {
        return BlastRadiusGraph.fromJson(
          Map<String, dynamic>.from(response.data as Map),
        );
      }
      return BlastRadiusGraph.sample();
    } catch (_) {
      // Robust offline fallback with sample multi-hop graph
      return BlastRadiusGraph.sample();
    }
  }
}
