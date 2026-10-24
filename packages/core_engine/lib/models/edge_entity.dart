import 'dart:convert';
import 'package:meta/meta.dart';

/// Representação imutável de uma Aresta direcionada no grafo relacional do Asterism.
@immutable
class EdgeEntity {
  final String id;
  final String sourceId;
  final String targetId;
  final String relation;
  final Map<String, dynamic> meta;
  final DateTime createdAt;

  const EdgeEntity({
    required this.id,
    required this.sourceId,
    required this.targetId,
    required this.relation,
    this.meta = const {},
    required this.createdAt,
  });

  /// Coordenada X espacial da aresta ou nó filho no layout visual (se definida nos metadados).
  double? get x => (meta['x'] as num?)?.toDouble();

  /// Coordenada Y espacial da aresta ou nó filho no layout visual (se definida nos metadados).
  double? get y => (meta['y'] as num?)?.toDouble();

  /// Ordem sequencial da conexão em relações ordenadas (listas, passos, pipelines).
  int? get order => (meta['order'] as num?)?.toInt();

  /// Identificador do nó para navegação hierárquica (drill-down).
  String? get drillDownNode =>
      (meta['drillDownNode'] ?? meta['drill_down_node']) as String?;

  EdgeEntity copyWith({
    String? id,
    String? sourceId,
    String? targetId,
    String? relation,
    Map<String, dynamic>? meta,
    DateTime? createdAt,
  }) {
    return EdgeEntity(
      id: id ?? this.id,
      sourceId: sourceId ?? this.sourceId,
      targetId: targetId ?? this.targetId,
      relation: relation ?? this.relation,
      meta: meta ?? this.meta,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'source_id': sourceId,
      'target_id': targetId,
      'relation': relation,
      'meta': meta,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory EdgeEntity.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> parsedMeta = {};
    final rawMeta = json['meta'] ?? json['meta_json'];
    if (rawMeta is Map<String, dynamic>) {
      parsedMeta = rawMeta;
    } else if (rawMeta is String && rawMeta.isNotEmpty) {
      final decoded = jsonDecode(rawMeta);
      if (decoded is Map<String, dynamic>) {
        parsedMeta = decoded;
      }
    }

    return EdgeEntity(
      id: json['id'] as String,
      sourceId: json['source_id'] as String,
      targetId: json['target_id'] as String,
      relation: json['relation'] as String,
      meta: Map.unmodifiable(parsedMeta),
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['created_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EdgeEntity &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          sourceId == other.sourceId &&
          targetId == other.targetId &&
          relation == other.relation &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, sourceId, targetId, relation, createdAt);
}
