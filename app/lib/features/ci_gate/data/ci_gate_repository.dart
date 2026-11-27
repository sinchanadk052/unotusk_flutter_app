import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../domain/ci_validation_run.dart';

final ciGateRepositoryProvider = Provider<CiGateRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return CiGateRepository(apiClient);
});

class CiGateRepository {
  final ApiClient _apiClient;

  CiGateRepository(this._apiClient);

  Future<List<CiValidationRun>> getValidationRuns(String projectId) async {
    try {
      final response =
          await _apiClient.get(ApiEndpoints.projectCiRuns(projectId));
      final data = response.data;
      if (data is List) {
        return data
            .map((item) =>
                CiValidationRun.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
      return [CiValidationRun.sampleRun(projectId: projectId)];
    } catch (_) {
      return [CiValidationRun.sampleRun(projectId: projectId)];
    }
  }

  Future<CiValidationRun> getValidationRunDetail(
    String projectId,
    String runId,
  ) async {
    try {
      final response =
          await _apiClient.get(ApiEndpoints.projectCiRunDetail(projectId, runId));
      if (response.data is Map) {
        return CiValidationRun.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      }
      return CiValidationRun.sampleRun(projectId: projectId);
    } catch (_) {
      return CiValidationRun.sampleRun(projectId: projectId);
    }
  }

  Future<CiValidationRun> triggerValidation(
    String projectId, {
    required String pullRequestId,
    required String headSha,
  }) async {
    try {
      final response = await _apiClient.post(
        ApiEndpoints.projectCiValidatePr(projectId),
        data: {
          'pull_request_id': pullRequestId,
          'head_sha': headSha,
        },
      );
      if (response.data is Map) {
        return CiValidationRun.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      }
      return CiValidationRun.sampleRun(projectId: projectId);
    } catch (_) {
      return CiValidationRun.sampleRun(projectId: projectId);
    }
  }
}
