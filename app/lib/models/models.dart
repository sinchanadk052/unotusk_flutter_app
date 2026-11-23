import 'package:flutter/material.dart';

class UserModel {
  final String name;
  final String org;
  final String email;
  final String role;
  final String? id;

  const UserModel({
    required this.name,
    required this.org,
    this.email = 'lead@acme.com',
    this.role = 'Admin / Pilot Lead',
    this.id,
  });

  bool get isManager {
    final lowerRole = role.toLowerCase();
    final lowerEmail = email.toLowerCase();
    return lowerRole.contains('manager') ||
        lowerRole.contains('admin') ||
        lowerRole.contains('lead') ||
        lowerRole.contains('owner') ||
        lowerEmail.contains('manager') ||
        lowerEmail.contains('lead') ||
        lowerEmail.contains('admin');
  }

  bool get isEmployee => !isManager;
}

class NotificationItem {
  final String id;
  final String type; // success, info, warning, error
  final String title;
  final String body;
  final String time;
  bool read;

  NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.time,
    required this.read,
  });
}

class ProjectItem {
  final String id;
  final String name;
  final String upsStatus; // active, offline, READY, CREATED
  final String ingestionStatus; // live, stale, ingesting, ready
  final String lastIngestion;
  final double fpr;
  final int days;
  final String? organizationId;
  final String? slug;
  final String? description;
  final int? port;
  final String? role;
  final String? repositoryName;
  final String? defaultBranch;

  const ProjectItem({
    required this.id,
    required this.name,
    required this.upsStatus,
    required this.ingestionStatus,
    required this.lastIngestion,
    required this.fpr,
    required this.days,
    this.organizationId,
    this.slug,
    this.description,
    this.port,
    this.role,
    this.repositoryName,
    this.defaultBranch,
  });

  ProjectItem copyWith({
    String? id,
    String? name,
    String? upsStatus,
    String? ingestionStatus,
    String? lastIngestion,
    double? fpr,
    int? days,
    String? organizationId,
    String? slug,
    String? description,
    int? port,
    String? role,
    String? repositoryName,
    String? defaultBranch,
  }) {
    return ProjectItem(
      id: id ?? this.id,
      name: name ?? this.name,
      upsStatus: upsStatus ?? this.upsStatus,
      ingestionStatus: ingestionStatus ?? this.ingestionStatus,
      lastIngestion: lastIngestion ?? this.lastIngestion,
      fpr: fpr ?? this.fpr,
      days: days ?? this.days,
      organizationId: organizationId ?? this.organizationId,
      slug: slug ?? this.slug,
      description: description ?? this.description,
      port: port ?? this.port,
      role: role ?? this.role,
      repositoryName: repositoryName ?? this.repositoryName,
      defaultBranch: defaultBranch ?? this.defaultBranch,
    );
  }
}

class ActivityItem {
  final String id;
  final String icon;
  final String text;
  final String time;
  final Color color;

  const ActivityItem({
    required this.id,
    required this.icon,
    required this.text,
    required this.time,
    required this.color,
  });
}

class RecentChat {
  final dynamic id;
  String title;
  final String ago;
  final String time;
  final int messageCount;
  bool isPinned;
  bool isArchived;
  String? projectId;

  RecentChat({
    required this.id,
    required this.title,
    required this.ago,
    required this.time,
    this.messageCount = 0,
    this.isPinned = false,
    this.isArchived = false,
    this.projectId,
  });

  String get idString => id.toString();
}

class ArchivedChat {
  final dynamic id;
  final String title;
  final String date;
  final int messages;

  const ArchivedChat({
    required this.id,
    required this.title,
    required this.date,
    required this.messages,
  });

  String get idString => id.toString();
}

class EvidenceItem {
  final String type;
  final String file;
  final String? lines;
  final double relevance;
  final String? snippet;
  final String? symbol;
  final String? commitSha;
  final String? commitMessage;
  final int? startLine;
  final int? endLine;
  final String? relationshipPath;
  final String? relationshipType;
  final int? relationshipHop;
  final String? connectedFrom;
  final String? retrievalReason;
  final List<String>? alternativePaths;
  final String? repositoryId;
  final String? snapshotId;
  final String? fileId;
  final String? symbolId;
  final String? fingerprint;
  final String? chunkType;
  final String? committedAt;
  final bool? isCurrent;
  final bool? isSuperseded;
  final bool? isDeleted;
  final String? supersededBySha;
  final String? supersededByDate;
  final String? renamedFrom;
  final String? renamedTo;
  final String? sourceType;
  final String? sourceReferenceType;
  final String? sourceReferenceId;
  final String? category;
  final String? title;
  final dynamic provenance;
  final Map<String, dynamic>? rawJson;

  const EvidenceItem({
    required this.type,
    required this.file,
    this.lines,
    required this.relevance,
    this.snippet,
    this.symbol,
    this.commitSha,
    this.commitMessage,
    this.startLine,
    this.endLine,
    this.relationshipPath,
    this.relationshipType,
    this.relationshipHop,
    this.connectedFrom,
    this.retrievalReason,
    this.alternativePaths,
    this.repositoryId,
    this.snapshotId,
    this.fileId,
    this.symbolId,
    this.fingerprint,
    this.chunkType,
    this.committedAt,
    this.isCurrent,
    this.isSuperseded,
    this.isDeleted,
    this.supersededBySha,
    this.supersededByDate,
    this.renamedFrom,
    this.renamedTo,
    this.sourceType,
    this.sourceReferenceType,
    this.sourceReferenceId,
    this.category,
    this.title,
    this.provenance,
    this.rawJson,
  });

  factory EvidenceItem.fromJson(Map<String, dynamic> json) {
    // Resolve lines or start/end lines
    int? sLine = (json['start_line'] as num?)?.toInt() ?? (json['startLine'] as num?)?.toInt();
    int? eLine = (json['end_line'] as num?)?.toInt() ?? (json['endLine'] as num?)?.toInt();
    String? lineStr = json['lines']?.toString();
    if (lineStr != null && lineStr.isNotEmpty && (sLine == null || eLine == null)) {
      final parts = lineStr.split('-');
      if (parts.isNotEmpty) {
        sLine ??= int.tryParse(parts[0].trim());
        if (parts.length > 1) {
          eLine ??= int.tryParse(parts[1].trim());
        } else {
          eLine ??= sLine;
        }
      }
    } else if (lineStr == null && (sLine != null || eLine != null)) {
      lineStr = sLine != null && eLine != null ? '$sLine-$eLine' : (sLine?.toString() ?? eLine?.toString());
    }

    return EvidenceItem(
      type: json['type']?.toString() ?? 'symbol',
      file: json['file']?.toString() ?? (json['file_path']?.toString() ?? ''),
      lines: lineStr,
      relevance: (json['relevance'] as num?)?.toDouble() ?? 1.0,
      snippet: json['snippet']?.toString() ?? (json['content']?.toString()),
      symbol: json['symbol']?.toString() ?? (json['name']?.toString()),
      commitSha: json['commit_sha']?.toString() ?? json['commitSha']?.toString(),
      commitMessage: json['commit_message']?.toString() ?? json['commitMessage']?.toString(),
      startLine: sLine,
      endLine: eLine,
      relationshipPath: json['relationship_path']?.toString() ?? json['relationshipPath']?.toString(),
      relationshipType: json['relationship_type']?.toString() ?? json['relationshipType']?.toString(),
      relationshipHop: (json['relationship_hop'] as num?)?.toInt() ?? (json['relationshipHop'] as num?)?.toInt(),
      connectedFrom: json['connected_from']?.toString() ?? json['connectedFrom']?.toString(),
      retrievalReason: json['retrieval_reason']?.toString() ?? json['retrievalReason']?.toString(),
      alternativePaths: (json['alternative_paths'] as List?)?.map((e) => e.toString()).toList() ??
          (json['alternativePaths'] as List?)?.map((e) => e.toString()).toList(),
      repositoryId: json['repository_id']?.toString() ?? json['repositoryId']?.toString(),
      snapshotId: json['snapshot_id']?.toString() ?? json['snapshotId']?.toString(),
      fileId: json['file_id']?.toString() ?? json['fileId']?.toString(),
      symbolId: json['symbol_id']?.toString() ?? json['symbolId']?.toString(),
      fingerprint: json['fingerprint']?.toString(),
      chunkType: json['chunk_type']?.toString() ?? json['chunkType']?.toString(),
      committedAt: json['committed_at']?.toString() ?? json['committedAt']?.toString(),
      isCurrent: json['is_current'] as bool? ?? json['isCurrent'] as bool?,
      isSuperseded: json['is_superseded'] as bool? ?? json['isSuperseded'] as bool?,
      isDeleted: json['is_deleted'] as bool? ?? json['isDeleted'] as bool?,
      supersededBySha: json['superseded_by_sha']?.toString() ?? json['supersededBySha']?.toString(),
      supersededByDate: json['superseded_by_date']?.toString() ?? json['supersededByDate']?.toString(),
      renamedFrom: json['renamed_from']?.toString() ?? json['renamedFrom']?.toString(),
      renamedTo: json['renamed_to']?.toString() ?? json['renamedTo']?.toString(),
      sourceType: json['source_type']?.toString() ?? json['sourceType']?.toString(),
      sourceReferenceType: json['source_reference_type']?.toString() ?? json['sourceReferenceType']?.toString(),
      sourceReferenceId: json['source_reference_id']?.toString() ?? json['sourceReferenceId']?.toString(),
      category: json['category']?.toString(),
      title: json['title']?.toString(),
      provenance: json['provenance'],
      rawJson: json,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'file': file,
      if (lines != null) 'lines': lines,
      'relevance': relevance,
      if (snippet != null) 'snippet': snippet,
      if (symbol != null) 'symbol': symbol,
      if (commitSha != null) 'commit_sha': commitSha,
      if (commitMessage != null) 'commit_message': commitMessage,
      if (startLine != null) 'start_line': startLine,
      if (endLine != null) 'end_line': endLine,
      if (relationshipPath != null) 'relationship_path': relationshipPath,
      if (relationshipType != null) 'relationship_type': relationshipType,
      if (relationshipHop != null) 'relationship_hop': relationshipHop,
      if (connectedFrom != null) 'connected_from': connectedFrom,
      if (retrievalReason != null) 'retrieval_reason': retrievalReason,
      if (alternativePaths != null) 'alternative_paths': alternativePaths,
      if (repositoryId != null) 'repository_id': repositoryId,
      if (snapshotId != null) 'snapshot_id': snapshotId,
      if (fileId != null) 'file_id': fileId,
      if (symbolId != null) 'symbol_id': symbolId,
      if (fingerprint != null) 'fingerprint': fingerprint,
      if (chunkType != null) 'chunk_type': chunkType,
      if (committedAt != null) 'committed_at': committedAt,
      if (isCurrent != null) 'is_current': isCurrent,
      if (isSuperseded != null) 'is_superseded': isSuperseded,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (supersededBySha != null) 'superseded_by_sha': supersededBySha,
      if (supersededByDate != null) 'superseded_by_date': supersededByDate,
      if (renamedFrom != null) 'renamed_from': renamedFrom,
      if (renamedTo != null) 'renamed_to': renamedTo,
      if (sourceType != null) 'source_type': sourceType,
      if (sourceReferenceType != null) 'source_reference_type': sourceReferenceType,
      if (sourceReferenceId != null) 'source_reference_id': sourceReferenceId,
      if (category != null) 'category': category,
      if (title != null) 'title': title,
      if (provenance != null) 'provenance': provenance,
    };
  }
}

class SpecHistoryItem {
  final String id;
  final String query;
  final String timestamp;
  final String ago;
  final String isoDate;
  final String queryType; // cold, warm, hot, COUPLING, etc.
  final String confidence; // confirmed, uncertain, insufficient, HIGH, etc.
  final double score;
  final double? fprDelta;
  final bool hasBDD;
  final String? category;
  final String? description;
  final String? whyItMatters;
  final String? recommendation;
  final String? severity;
  final List<EvidenceItem> evidence;

  const SpecHistoryItem({
    required this.id,
    required this.query,
    required this.timestamp,
    required this.ago,
    required this.isoDate,
    required this.queryType,
    required this.confidence,
    required this.score,
    this.fprDelta,
    required this.hasBDD,
    this.category,
    this.description,
    this.whyItMatters,
    this.recommendation,
    this.severity,
    this.evidence = const [],
  });
}

class ResponseSegment {
  final String text;
  final String? tag; // CONFIRMED, INFERRED
  final String? note;

  const ResponseSegment({
    required this.text,
    this.tag,
    this.note,
  });
}

class ScoreComponent {
  final String label;
  final double score;

  const ScoreComponent({required this.label, required this.score});
}

class ReasoningModel {
  final double compositeScore;
  final List<ScoreComponent> components;
  final List<String> routingPath;
  final List<String> ontologyEdges;
  final List<String> citations;
  final List<EvidenceItem> evidence;
  final Map<String, dynamic>? debugSignals;
  final double? durationSeconds;
  final String? reasoningText;

  const ReasoningModel({
    required this.compositeScore,
    required this.components,
    required this.routingPath,
    required this.ontologyEdges,
    required this.citations,
    this.evidence = const [],
    this.debugSignals,
    this.durationSeconds,
    this.reasoningText,
  });
}

class TestCase {
  final int id;
  final String desc;

  const TestCase({required this.id, required this.desc});
}

class RiskItem {
  final String tag;
  final String text;

  const RiskItem({required this.tag, required this.text});
}

class BddSpec {
  final String given;
  final String when;
  final String then;
  final String kpi;
  final String kpiTag;
  final String? kpiNote;
  final List<TestCase> testCases;
  final List<RiskItem> risks;

  const BddSpec({
    required this.given,
    required this.when,
    required this.then,
    required this.kpi,
    required this.kpiTag,
    this.kpiNote,
    required this.testCases,
    required this.risks,
  });
}

class QueryResponseData {
  final List<ResponseSegment> segments;
  final String meta;
  final String queryType;
  final String confidence;
  final ReasoningModel? reasoning;
  final BddSpec? bdd;
  final String? conversationId;

  const QueryResponseData({
    required this.segments,
    required this.meta,
    required this.queryType,
    required this.confidence,
    this.reasoning,
    this.bdd,
    this.conversationId,
  });
}

enum MessageKind { query, generating, response }

class ChatMessage {
  final String id;
  final MessageKind kind;
  final String? text;
  final String? phase; // ingesting, scoring, deepScoring
  final QueryResponseData? data;

  const ChatMessage({
    required this.id,
    required this.kind,
    this.text,
    this.phase,
    this.data,
  });

  ChatMessage copyWith({
    String? id,
    MessageKind? kind,
    String? text,
    String? phase,
    QueryResponseData? data,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      text: text ?? this.text,
      phase: phase ?? this.phase,
      data: data ?? this.data,
    );
  }
}

class OntologyNode {
  final int id;
  final double cx;
  final double cy;
  final String label;
  final String type; // Service, Decision, Commit, Ticket, Thread, Person, Symbol, File, Dependency
  final String? subtitle;

  const OntologyNode({
    required this.id,
    required this.cx,
    required this.cy,
    required this.label,
    required this.type,
    this.subtitle,
  });
}

class HeroCardItem {
  final String title;
  final String tag;
  final IconData icon;

  const HeroCardItem({
    required this.title,
    required this.tag,
    required this.icon,
  });
}
