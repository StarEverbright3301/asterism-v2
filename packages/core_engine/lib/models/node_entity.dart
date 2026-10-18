import 'dart:convert';
import 'package:meta/meta.dart';

/// Representação imutável de um Nó no grafo relacional do Asterism.
@immutable
class NodeEntity {
  final String id;
  final String? schemaId;
  final String label;
  final List<String> tags;
  final Map<String, dynamic> data;
  final String contentMd;
  final DateTime createdAt;
  final DateTime updatedAt;

  const NodeEntity({
    required this.id,
    this.schemaId,
    required this.label,
    this.tags = const [],
    this.data = const {},
    this.contentMd = '',
    required this.createdAt,
    required this.updatedAt,
  });

  NodeEntity copyWith({
    String? id,
    String? schemaId,
    bool clearSchemaId = false,
    String? label,
    List<String>? tags,
    Map<String, dynamic>? data,
    String? contentMd,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return NodeEntity(
      id: id ?? this.id,
      schemaId: clearSchemaId ? null : (schemaId ?? this.schemaId),
      label: label ?? this.label,
      tags: tags ?? this.tags,
      data: data ?? this.data,
      contentMd: contentMd ?? this.contentMd,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'schema_id': schemaId,
      'label': label,
      'tags': tags,
      'data': data,
      'content_md': contentMd,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory NodeEntity.fromJson(Map<String, dynamic> json) {
    List<String> parsedTags = [];
    final rawTags = json['tags'] ?? json['tags_json'];
    if (rawTags is List) {
      parsedTags = rawTags.map((e) => e.toString()).toList();
    } else if (rawTags is String && rawTags.isNotEmpty) {
      final decoded = jsonDecode(rawTags);
      if (decoded is List) {
        parsedTags = decoded.map((e) => e.toString()).toList();
      }
    }

    Map<String, dynamic> parsedData = {};
    final rawData = json['data'] ?? json['data_json'];
    if (rawData is Map<String, dynamic>) {
      parsedData = rawData;
    } else if (rawData is String && rawData.isNotEmpty) {
      final decoded = jsonDecode(rawData);
      if (decoded is Map<String, dynamic>) {
        parsedData = decoded;
      }
    }

    return NodeEntity(
      id: json['id'] as String,
      schemaId: json['schema_id'] as String?,
      label: json['label'] as String,
      tags: List.unmodifiable(parsedTags),
      data: Map.unmodifiable(parsedData),
      contentMd: json['content_md'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updated_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NodeEntity &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          schemaId == other.schemaId &&
          label == other.label &&
          contentMd == other.contentMd &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, schemaId, label, contentMd, createdAt, updatedAt);
}
