import 'violation_detail.dart';

enum GateOutcome {
  pass,
  block,
  reviewRequired,
  noApplicableConstraints;

  String get displayName {
    switch (this) {
      case GateOutcome.pass:
        return 'PASS';
      case GateOutcome.block:
        return 'BLOCK';
      case GateOutcome.reviewRequired:
        return 'REVIEW_REQUIRED';
      case GateOutcome.noApplicableConstraints:
        return 'NO_APPLICABLE_CONSTRAINTS';
    }
  }

  static GateOutcome fromString(String value) {
    switch (value.toUpperCase()) {
      case 'PASS':
        return GateOutcome.pass;
      case 'BLOCK':
        return GateOutcome.block;
      case 'REVIEW_REQUIRED':
      case 'REVIEW':
        return GateOutcome.reviewRequired;
      case 'NO_APPLICABLE_CONSTRAINTS':
      default:
        return GateOutcome.noApplicableConstraints;
    }
  }
}

class CiValidationRun {
  final String id;
  final String projectId;
  final String pullRequestId;
  final String pullRequestTitle;
  final String baseBranch;
  final String baseSha;
  final String headBranch;
  final String headSha;
  final String author;
  final DateTime createdAt;
  final GateOutcome outcome;
  final List<ViolationDetail> violations;
  final int evaluatedRulesCount;

  const CiValidationRun({
    required this.id,
    required this.projectId,
    required this.pullRequestId,
    required this.pullRequestTitle,
    required this.baseBranch,
    required this.baseSha,
    required this.headBranch,
    required this.headSha,
    required this.author,
    required this.createdAt,
    required this.outcome,
    this.violations = const [],
    this.evaluatedRulesCount = 0,
  });

  int get newViolationsCount => violations
      .where((v) => v.classification == ViolationClassification.newViolation)
      .length;

  int get preExistingDebtCount => violations
      .where((v) => v.classification == ViolationClassification.preExistingDebt)
      .length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'project_id': projectId,
        'pull_request_id': pullRequestId,
        'pull_request_title': pullRequestTitle,
        'base_branch': baseBranch,
        'base_sha': baseSha,
        'head_branch': headBranch,
        'head_sha': headSha,
        'author': author,
        'created_at': createdAt.toIso8601String(),
        'outcome': outcome.displayName,
        'violations': violations.map((v) => v.toJson()).toList(),
        'evaluated_rules_count': evaluatedRulesCount,
      };

  factory CiValidationRun.fromJson(Map<String, dynamic> json) {
    final rawViolations = json['violations'] as List<dynamic>? ?? [];

    return CiValidationRun(
      id: json['id'] as String? ?? '',
      projectId: json['project_id'] as String? ?? '',
      pullRequestId: json['pull_request_id'] as String? ?? '',
      pullRequestTitle: json['pull_request_title'] as String? ?? 'PR Validation',
      baseBranch: json['base_branch'] as String? ?? 'main',
      baseSha: json['base_sha'] as String? ?? '',
      headBranch: json['head_branch'] as String? ?? '',
      headSha: json['head_sha'] as String? ?? '',
      author: json['author'] as String? ?? 'Developer',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      outcome: GateOutcome.fromString(json['outcome'] as String? ?? ''),
      violations: rawViolations
          .map((v) => ViolationDetail.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList(),
      evaluatedRulesCount: json['evaluated_rules_count'] as int? ?? 0,
    );
  }
}
