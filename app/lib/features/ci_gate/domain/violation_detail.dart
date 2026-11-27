enum ViolationClassification {
  newViolation,
  preExistingDebt;

  String get displayName {
    switch (this) {
      case ViolationClassification.newViolation:
        return 'NEW_VIOLATION';
      case ViolationClassification.preExistingDebt:
        return 'PRE_EXISTING_DEBT';
    }
  }

  static ViolationClassification fromString(String value) {
    return value.toUpperCase() == 'NEW_VIOLATION'
        ? ViolationClassification.newViolation
        : ViolationClassification.preExistingDebt;
  }
}

class ViolationDetail {
  final String id;
  final String adrId;
  final String adrTitle;
  final String rulePredicate;
  final String sourceFile;
  final int sourceLine;
  final String targetFile;
  final int? targetLine;
  final String edgeType;
  final String diffSnippet;
  final String remediationAdvice;
  final ViolationClassification classification;
  final String severity; // BLOCK or WARNING

  const ViolationDetail({
    required this.id,
    required this.adrId,
    required this.adrTitle,
    required this.rulePredicate,
    required this.sourceFile,
    required this.sourceLine,
    required this.targetFile,
    this.targetLine,
    required this.edgeType,
    required this.diffSnippet,
    required this.remediationAdvice,
    this.classification = ViolationClassification.newViolation,
    this.severity = 'BLOCK',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'adr_id': adrId,
        'adr_title': adrTitle,
        'rule_predicate': rulePredicate,
        'source_file': sourceFile,
        'source_line': sourceLine,
        'target_file': targetFile,
        if (targetLine != null) 'target_line': targetLine,
        'edge_type': edgeType,
        'diff_snippet': diffSnippet,
        'remediation_advice': remediationAdvice,
        'classification': classification.displayName,
        'severity': severity,
      };

  factory ViolationDetail.fromJson(Map<String, dynamic> json) {
    return ViolationDetail(
      id: json['id'] as String? ?? '',
      adrId: json['adr_id'] as String? ?? '',
      adrTitle: json['adr_title'] as String? ?? 'Architectural Decision Violation',
      rulePredicate: json['rule_predicate'] as String? ?? '',
      sourceFile: json['source_file'] as String? ?? '',
      sourceLine: json['source_line'] as int? ?? 1,
      targetFile: json['target_file'] as String? ?? '',
      targetLine: json['target_line'] as int?,
      edgeType: json['edge_type'] as String? ?? 'forbidden import',
      diffSnippet: json['diff_snippet'] as String? ?? '',
      remediationAdvice: json['remediation_advice'] as String? ?? '',
      classification: ViolationClassification.fromString(
        json['classification'] as String? ?? 'NEW_VIOLATION',
      ),
      severity: json['severity'] as String? ?? 'BLOCK',
    );
  }
}
