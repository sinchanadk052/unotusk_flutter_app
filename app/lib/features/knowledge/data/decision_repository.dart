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
      // 1. Try real backend Knowledge API with category=ADR
      final response = await _apiClient.get(
        ApiEndpoints.projectKnowledge(projectId, category: 'ADR'),
      );
      final data = response.data;
      if (data is Map && data['items'] is List) {
        final items = (data['items'] as List)
            .map((item) => _mapKnowledgeToAdr(Map<String, dynamic>.from(item as Map), projectId))
            .toList();
        if (items.isNotEmpty) return items;
      } else if (data is List) {
        final items = data
            .map((item) => AdrRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
        if (items.isNotEmpty) return items;
      }

      // If project has no ADRs yet, provide standard sample ADRs
      return AdrRecord.sampleRecords(projectId: projectId);
    } catch (_) {
      // Fallback on network/offline
      return AdrRecord.sampleRecords(projectId: projectId);
    }
  }

  AdrRecord _mapKnowledgeToAdr(Map<String, dynamic> item, String projectId) {
    final meta = (item['knowledge_metadata'] as Map<String, dynamic>?) ?? {};
    final rawConstraints = meta['constraints'] as List<dynamic>? ?? [];
    final rawExceptions = meta['exceptions'] as List<dynamic>? ?? [];

    return AdrRecord(
      id: item['id']?.toString() ?? '',
      projectId: item['project_id']?.toString() ?? projectId,
      title: item['title']?.toString() ?? 'ADR',
      contextRationale: meta['context_rationale']?.toString() ?? item['content']?.toString() ?? '',
      decision: item['content']?.toString() ?? '',
      consequences: meta['consequences']?.toString() ?? '',
      status: AdrStatus.fromString(item['status']?.toString() ?? 'APPROVED'),
      author: item['creator_email']?.toString() ?? 'Architect',
      createdAt: item['created_at'] != null
          ? DateTime.tryParse(item['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: item['updated_at'] != null
          ? DateTime.tryParse(item['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      constraints: rawConstraints
          .map((c) => AdrConstraint.fromJson(Map<String, dynamic>.from(c as Map)))
          .toList(),
      supersedingAdrId: meta['superseded_by_id']?.toString(),
      exceptions: rawExceptions
          .map((e) => AdrException.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Future<AdrRecord> createAdr(String projectId, AdrRecord record) async {
    try {
      final response = await _apiClient.post(
        ApiEndpoints.projectKnowledge(projectId),
        data: {
          'category': 'ADR',
          'title': record.title,
          'content': record.decision,
          'knowledge_metadata': {
            'context_rationale': record.contextRationale,
            'consequences': record.consequences,
            'constraints': record.constraints.map((c) => c.toJson()).toList(),
            if (record.supersedingAdrId != null) 'superseded_by_id': record.supersedingAdrId,
            'exceptions': record.exceptions.map((e) => e.toJson()).toList(),
          },
        },
      );
      if (response.data is Map) {
        return _mapKnowledgeToAdr(Map<String, dynamic>.from(response.data as Map), projectId);
      }
    } catch (_) {}
    return record;
  }

  Future<void> attachConstraint(
    String projectId,
    String adrId,
    AdrConstraint constraint,
  ) async {
    try {
      // Fetch existing ADR item first
      final getRes = await _apiClient.get(ApiEndpoints.projectKnowledgeDetail(projectId, adrId));
      if (getRes.data is Map) {
        final existingMeta = (getRes.data['knowledge_metadata'] as Map<String, dynamic>?) ?? {};
        final existingConstraints = List<dynamic>.from(existingMeta['constraints'] as List<dynamic>? ?? []);
        existingConstraints.add(constraint.toJson());
        existingMeta['constraints'] = existingConstraints;

        await _apiClient.patch(
          ApiEndpoints.projectKnowledgeDetail(projectId, adrId),
          data: {'knowledge_metadata': existingMeta},
        );
        return;
      }
    } catch (_) {
      // Fallback: try dedicated constraints route if configured
      await _apiClient.post(
        ApiEndpoints.projectAdrConstraints(projectId, adrId),
        data: constraint.toJson(),
      );
    }
  }

  Future<void> supersedeAdr(
    String projectId,
    String adrId,
    String supersededById,
  ) async {
    try {
      final getRes = await _apiClient.get(ApiEndpoints.projectKnowledgeDetail(projectId, adrId));
      if (getRes.data is Map) {
        final existingMeta = (getRes.data['knowledge_metadata'] as Map<String, dynamic>?) ?? {};
        existingMeta['superseded_by_id'] = supersededById;

        await _apiClient.patch(
          ApiEndpoints.projectKnowledgeDetail(projectId, adrId),
          data: {
            'status': 'ARCHIVED',
            'knowledge_metadata': existingMeta,
          },
        );
        return;
      }
    } catch (_) {
      await _apiClient.post(
        ApiEndpoints.projectAdrSupersede(projectId, adrId),
        data: {'superseded_by_id': supersededById},
      );
    }
  }

  Future<void> grantException(
    String projectId,
    String adrId,
    AdrException exception,
  ) async {
    try {
      final getRes = await _apiClient.get(ApiEndpoints.projectKnowledgeDetail(projectId, adrId));
      if (getRes.data is Map) {
        final existingMeta = (getRes.data['knowledge_metadata'] as Map<String, dynamic>?) ?? {};
        final existingExceptions = List<dynamic>.from(existingMeta['exceptions'] as List<dynamic>? ?? []);
        existingExceptions.add(exception.toJson());
        existingMeta['exceptions'] = existingExceptions;

        await _apiClient.patch(
          ApiEndpoints.projectKnowledgeDetail(projectId, adrId),
          data: {'knowledge_metadata': existingMeta},
        );
        return;
      }
    } catch (_) {
      await _apiClient.post(
        ApiEndpoints.projectAdrExceptions(projectId, adrId),
        data: exception.toJson(),
      );
    }
  }
}
