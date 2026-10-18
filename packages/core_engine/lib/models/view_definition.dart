import 'package:meta/meta.dart';

/// Definição imutável de uma View (layout visual de janelas e nós) no Asterism.
@immutable
class ViewDefinition {
  final String id;
  final String name;
  final String layoutTreeJson;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ViewDefinition({
    required this.id,
    required this.name,
    required this.layoutTreeJson,
    this.isActive = false,
    required this.createdAt,
    required this.updatedAt,
  });

  ViewDefinition copyWith({
    String? id,
    String? name,
    String? layoutTreeJson,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ViewDefinition(
      id: id ?? this.id,
      name: name ?? this.name,
      layoutTreeJson: layoutTreeJson ?? this.layoutTreeJson,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'layout_tree_json': layoutTreeJson,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory ViewDefinition.fromJson(Map<String, dynamic> json) {
    final rawActive = json['is_active'];
    final bool parsedIsActive = (rawActive is int && rawActive == 1) ||
        (rawActive is bool && rawActive);

    return ViewDefinition(
      id: json['id'] as String,
      name: json['name'] as String,
      layoutTreeJson: json['layout_tree_json'] as String,
      isActive: parsedIsActive,
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updated_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ViewDefinition &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          layoutTreeJson == other.layoutTreeJson &&
          isActive == other.isActive &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, layoutTreeJson, isActive, createdAt, updatedAt);
}
