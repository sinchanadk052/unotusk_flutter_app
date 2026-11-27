import 'package:flutter/foundation.dart';

enum ConstraintType {
  forbiddenDependency,
  requiredMediator,
  layerBoundary,
  packageEncapsulation;

  String get displayName {
    switch (this) {
      case ConstraintType.forbiddenDependency:
        return 'FORBIDDEN_DEPENDENCY';
      case ConstraintType.requiredMediator:
        return 'REQUIRED_MEDIATOR';
      case ConstraintType.layerBoundary:
        return 'LAYER_BOUNDARY';
      case ConstraintType.packageEncapsulation:
        return 'PACKAGE_ENCAPSULATION';
    }
  }

  static ConstraintType fromString(String value) {
    switch (value.toUpperCase()) {
      case 'FORBIDDEN_DEPENDENCY':
        return ConstraintType.forbiddenDependency;
      case 'REQUIRED_MEDIATOR':
        return ConstraintType.requiredMediator;
      case 'LAYER_BOUNDARY':
        return ConstraintType.layerBoundary;
      case 'PACKAGE_ENCAPSULATION':
        return ConstraintType.packageEncapsulation;
      default:
        return ConstraintType.forbiddenDependency;
    }
  }
}

enum AdrStatus {
  draft,
  approved,
  superseded,
  rejected;

  String get displayName => name.toUpperCase();

  static AdrStatus fromString(String value) {
    switch (value.toUpperCase()) {
      case 'APPROVED':
      case 'ACTIVE':
        return AdrStatus.approved;
      case 'SUPERSEDED':
        return AdrStatus.superseded;
      case 'REJECTED':
      case 'ARCHIVED':
        return AdrStatus.rejected;
      default:
        return AdrStatus.draft;
    }
  }
}

enum EnforcementMode {
  enforced,
  advisory;

  String get displayName => name.toUpperCase();

  static EnforcementMode fromString(String value) {
    return value.toUpperCase() == 'ENFORCED'
        ? EnforcementMode.enforced
        : EnforcementMode.advisory;
  }
}

class AdrConstraint {
  final String id;
  final ConstraintType type;
  final String name;
  final String sourcePattern;
  final String targetPattern;
  final String? mediatorPattern;
  final EnforcementMode enforcementMode;
  final String rationale;

  const AdrConstraint({
    required this.id,
    required this.type,
    required this.name,
    required this.sourcePattern,
    required this.targetPattern,
    this.mediatorPattern,
    this.enforcementMode = EnforcementMode.enforced,
    required this.rationale,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.displayName,
        'name': name,
        'source_pattern': sourcePattern,
        'target_pattern': targetPattern,
        if (mediatorPattern != null) 'mediator_pattern': mediatorPattern,
        'enforcement_mode': enforcementMode.displayName,
        'rationale': rationale,
      };

  factory AdrConstraint.fromJson(Map<String, dynamic> json) {
    return AdrConstraint(
      id: json['id'] as String? ?? UniqueKey().toString(),
      type: ConstraintType.fromString(json['type'] as String? ?? ''),
      name: json['name'] as String? ?? '',
      sourcePattern: json['source_pattern'] as String? ?? '',
      targetPattern: json['target_pattern'] as String? ?? '',
      mediatorPattern: json['mediator_pattern'] as String?,
      enforcementMode:
          EnforcementMode.fromString(json['enforcement_mode'] as String? ?? ''),
      rationale: json['rationale'] as String? ?? '',
    );
  }
}

class AdrException {
  final String id;
  final String constraintId;
  final String waivedPath;
  final String rationale;
  final String? approvedBy;
  final DateTime? expiresAt;

  const AdrException({
    required this.id,
    required this.constraintId,
    required this.waivedPath,
    required this.rationale,
    this.approvedBy,
    this.expiresAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'constraint_id': constraintId,
        'waived_path': waivedPath,
        'rationale': rationale,
        if (approvedBy != null) 'approved_by': approvedBy,
        if (expiresAt != null) 'expires_at': expiresAt!.toIso8601String(),
      };

  factory AdrException.fromJson(Map<String, dynamic> json) {
    return AdrException(
      id: json['id'] as String? ?? '',
      constraintId: json['constraint_id'] as String? ?? '',
      waivedPath: json['waived_path'] as String? ?? '',
      rationale: json['rationale'] as String? ?? '',
      approvedBy: json['approved_by'] as String?,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
    );
  }
}

class AdrRecord {
  final String id;
  final String projectId;
  final String title;
  final String contextRationale;
  final String decision;
  final String consequences;
  final AdrStatus status;
  final String author;
  final String? authorEmail;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<AdrConstraint> constraints;
  final String? supersedingAdrId;
  final List<AdrException> exceptions;

  const AdrRecord({
    required this.id,
    required this.projectId,
    required this.title,
    required this.contextRationale,
    required this.decision,
    required this.consequences,
    required this.status,
    required this.author,
    this.authorEmail,
    required this.createdAt,
    required this.updatedAt,
    this.constraints = const [],
    this.supersedingAdrId,
    this.exceptions = const [],
  });

  AdrRecord copyWith({
    String? title,
    String? contextRationale,
    String? decision,
    String? consequences,
    AdrStatus? status,
    List<AdrConstraint>? constraints,
    String? supersedingAdrId,
    List<AdrException>? exceptions,
    DateTime? updatedAt,
  }) {
    return AdrRecord(
      id: id,
      projectId: projectId,
      title: title ?? this.title,
      contextRationale: contextRationale ?? this.contextRationale,
      decision: decision ?? this.decision,
      consequences: consequences ?? this.consequences,
      status: status ?? this.status,
      author: author,
      authorEmail: authorEmail,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      constraints: constraints ?? this.constraints,
      supersedingAdrId: supersedingAdrId ?? this.supersedingAdrId,
      exceptions: exceptions ?? this.exceptions,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'project_id': projectId,
        'title': title,
        'context_rationale': contextRationale,
        'decision': decision,
        'consequences': consequences,
        'status': status.displayName,
        'author': author,
        'author_email': authorEmail,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'constraints': constraints.map((c) => c.toJson()).toList(),
        if (supersedingAdrId != null) 'superseding_adr_id': supersedingAdrId,
        'exceptions': exceptions.map((e) => e.toJson()).toList(),
      };

  factory AdrRecord.fromJson(Map<String, dynamic> json) {
    final rawConstraints = json['constraints'] as List<dynamic>? ?? [];
    final rawExceptions = json['exceptions'] as List<dynamic>? ?? [];

    return AdrRecord(
      id: json['id'] as String? ?? '',
      projectId: json['project_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      contextRationale: json['context_rationale'] as String? ?? '',
      decision: json['decision'] as String? ?? '',
      consequences: json['consequences'] as String? ?? '',
      status: AdrStatus.fromString(json['status'] as String? ?? 'DRAFT'),
      author: json['author'] as String? ?? 'System',
      authorEmail: json['author_email'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      constraints: rawConstraints
          .map((c) => AdrConstraint.fromJson(Map<String, dynamic>.from(c as Map)))
          .toList(),
      supersedingAdrId: json['superseding_adr_id'] as String?,
      exceptions: rawExceptions
          .map((e) => AdrException.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  static List<AdrRecord> sampleRecords({String? projectId}) {
    final pid = projectId ?? 'proj-default';
    return [
      AdrRecord(
        id: 'ADR-004',
        projectId: pid,
        title: 'ADR-004: Direct Database Access Restriction',
        contextRationale:
            'Direct database calls from presentation/controllers lead to SQL injection vulnerabilities and tight coupling.',
        decision:
            'All database mutations must go through dedicated domain repositories and mediator services.',
        consequences:
            'Improves testability and compliance auditing at the expense of a minimal boilerplate layer.',
        status: AdrStatus.approved,
        author: 'Sinchana',
        authorEmail: 'sinchana@unotusk.com',
        createdAt: DateTime.now().subtract(const Duration(days: 12)),
        updatedAt: DateTime.now().subtract(const Duration(days: 2)),
        constraints: const [
          AdrConstraint(
            id: 'c-004-1',
            type: ConstraintType.forbiddenDependency,
            name: 'No Direct DB Access from Web Controllers',
            sourcePattern: 'apps/api/src/controllers/**',
            targetPattern: 'packages/database/**',
            mediatorPattern: 'apps/api/src/services/**',
            enforcementMode: EnforcementMode.enforced,
            rationale:
                'Controller handlers must call domain service mediators instead of pool.execute().',
          ),
        ],
      ),
      AdrRecord(
        id: 'ADR-007',
        projectId: pid,
        title: 'ADR-007: Domain Purity and Clean Architecture Boundaries',
        contextRationale:
            'Domain entities are importing network libraries, causing transport coupling in business logic.',
        decision:
            'Domain layer entities must never import external transport packages such as requests or aiohttp.',
        consequences:
            'Ensures portable domain entities capable of running in edge or worker environments.',
        status: AdrStatus.approved,
        author: 'Sinchana',
        authorEmail: 'sinchana@unotusk.com',
        createdAt: DateTime.now().subtract(const Duration(days: 7)),
        updatedAt: DateTime.now().subtract(const Duration(days: 1)),
        constraints: const [
          AdrConstraint(
            id: 'c-007-1',
            type: ConstraintType.layerBoundary,
            name: 'Domain Package Isolation',
            sourcePattern: 'apps/api/src/domain/**',
            targetPattern: 'packages/http/**',
            enforcementMode: EnforcementMode.enforced,
            rationale:
                'Inject HTTP gateway interfaces rather than direct network dependencies.',
          ),
        ],
      ),
      AdrRecord(
        id: 'ADR-001',
        projectId: pid,
        title: 'ADR-001: Legacy Monolithic ORM Pattern',
        contextRationale:
            'Early prototype implementation utilized direct active record models.',
        decision:
            'Deprecate direct active record models in favor of repository mediators.',
        consequences: 'Superseded by ADR-004.',
        status: AdrStatus.superseded,
        author: 'ArchTeam',
        createdAt: DateTime.now().subtract(const Duration(days: 90)),
        updatedAt: DateTime.now().subtract(const Duration(days: 12)),
        supersedingAdrId: 'ADR-004',
      ),
    ];
  }
}
