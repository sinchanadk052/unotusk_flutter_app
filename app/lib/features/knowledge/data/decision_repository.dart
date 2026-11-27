import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../domain/adr_model.dart';

final decisionRepositoryProvider = Provider<DecisionRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return DecisionRepository(apiClient);
});

final projectAdrsProvider =
    FutureProvider.family<List<AdrRecord>, String>((ref, projectId) async {
  final repo = ref.watch(decisionRepositoryProvider);
  return repo.getAdrs(projectId);
});

class DecisionRepository {
  final ApiClient _apiClient;

  DecisionRepository(this._apiClient);

  Future<List<AdrRecord>> getAdrs(String projectId) async {
    try {
      final response = await _apiClient.get(ApiEndpoints.projectAdrs(projectId));
      final data = response.data;
      if (data is List) {
        return data
            .map((item) => AdrRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
      return AdrRecord.sampleRecords();
    } catch (_) {
      // Fallback to sample ADRs if backend returns 404 or during offline dev
      return AdrRecord.sampleRecords();
    }
  }

  Future<AdrRecord> createAdr(String projectId, AdrRecord record) async {
    final response = await _apiClient.post(
      ApiEndpoints.projectAdrs(projectId),
      data: record.toJson(),
    );
    if (response.data is Map) {
      return AdrRecord.fromJson(Map<String, dynamic>.from(response.data as Map));
    }
    return record;
  }

  Future<void> attachConstraint(
    String projectId,
    String adrId,
    AdrConstraint constraint,
  ) async {
    await _apiClient.post(
      ApiEndpoints.projectAdrConstraints(projectId, adrId),
      data: constraint.toJson(),
    );
  }

  Future<void> supersedeAdr(
    String projectId,
    String adrId,
    String supersededById,
  ) async {
    await _apiClient.post(
      ApiEndpoints.projectAdrSupersede(projectId, adrId),
      data: {'superseded_by_id': supersededById},
    );
  }

  Future<void> grantException(
    String projectId,
    String adrId,
    AdrException exception,
  ) async {
    await _apiClient.post(
      ApiEndpoints.projectAdrExceptions(projectId, adrId),
      data: exception.toJson(),
    );
  }
}
