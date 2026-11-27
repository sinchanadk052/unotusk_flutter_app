import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/core/network/api_client.dart';
import 'package:app/core/storage/storage_service.dart';
import 'package:app/features/knowledge/data/decision_repository.dart';
import 'package:app/features/knowledge/domain/adr_model.dart';

class MockApiClient extends ApiClient {
  MockApiClient(super.storage);

  dynamic mockResponseData;
  String? lastPath;
  dynamic lastData;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    lastPath = path;
    return Response<T>(
      data: mockResponseData as T,
      statusCode: 200,
      requestOptions: RequestOptions(path: path),
    );
  }

  @override
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    lastPath = path;
    lastData = data;
    return Response<T>(
      data: (mockResponseData ?? data) as T,
      statusCode: 200,
      requestOptions: RequestOptions(path: path),
    );
  }
}

void main() {
  late MockApiClient mockClient;
  late DecisionRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    mockClient = MockApiClient(storage);
    repo = DecisionRepository(mockClient);
  });

  group('DecisionRepository', () {
    test('getAdrs returns parsed ADR records from API', () async {
      mockClient.mockResponseData = [
        {
          'id': 'ADR-999',
          'title': 'ADR-999: Test Database Isolation',
          'status': 'APPROVED',
          'author': 'Sinchana',
          'created_at': '2026-11-27T10:00:00Z',
          'context': 'Isolation testing',
          'decision': 'All database writes require transactions',
          'consequences': 'Higher latency',
          'tags': ['database', 'security'],
          'constraints': [],
          'superseded_by_id': null,
          'exceptions': [],
        }
      ];

      final results = await repo.getAdrs('proj-123');
      expect(results.length, 1);
      expect(results.first.id, 'ADR-999');
      expect(results.first.status, AdrStatus.approved);
      expect(mockClient.lastPath, '/projects/proj-123/knowledge/adrs');
    });

    test('attachConstraint sends constraint JSON payload to correct endpoint',
        () async {
      const constraint = AdrConstraint(
        id: 'c-test-1',
        type: ConstraintType.forbiddenDependency,
        name: 'Prevent Architectural Leaks',
        enforcementMode: EnforcementMode.enforced,
        sourcePattern: 'apps/api/controllers/**',
        targetPattern: 'packages/db/**',
        rationale: 'Prevent architectural leaks',
      );

      await repo.attachConstraint('proj-123', 'ADR-004', constraint);

      expect(mockClient.lastPath,
          '/projects/proj-123/knowledge/adrs/ADR-004/constraints');
      expect(mockClient.lastData['id'], 'c-test-1');
      expect(mockClient.lastData['type'], 'FORBIDDEN_DEPENDENCY');
      expect(mockClient.lastData['enforcement_mode'], 'ENFORCED');
    });

    test('supersedeAdr sends superseded_by_id to supersede endpoint',
        () async {
      await repo.supersedeAdr('proj-123', 'ADR-001', 'ADR-008');

      expect(mockClient.lastPath,
          '/projects/proj-123/knowledge/adrs/ADR-001/supersede');
      expect(mockClient.lastData['superseded_by_id'], 'ADR-008');
    });

    test('grantException posts waiver payload to exceptions endpoint',
        () async {
      final exception = AdrException(
        id: 'w-test-1',
        constraintId: 'c-004-1',
        waivedPath: 'apps/api/temp/**',
        approvedBy: 'Sinchana',
        rationale: 'Temporary migration waiver',
        expiresAt: DateTime.parse('2026-12-31T23:59:59Z'),
      );

      await repo.grantException('proj-123', 'ADR-004', exception);

      expect(mockClient.lastPath,
          '/projects/proj-123/knowledge/adrs/ADR-004/exceptions');
      expect(mockClient.lastData['approved_by'], 'Sinchana');
    });
  });
}
