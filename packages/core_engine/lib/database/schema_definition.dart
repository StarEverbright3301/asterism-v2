import 'dart:convert';
import 'package:meta/meta.dart';

/// Tipos de campos suportados pelo motor de Schemas do Asterism.
enum FieldType {
  string('string'),
  text('text'),
  number('number'),
  boolean('boolean'),
  enumType('enum'),
  svgPath('svg_path'),
  imageUri('image_uri'),
  nodeRef('node_ref'),
  timePoint('time_point');

  final String value;
  const FieldType(this.value);

  static FieldType fromString(String typeStr) {
    for (final t in FieldType.values) {
      if (t.value == typeStr) return t;
    }
    throw ArgumentError.value(
        typeStr, 'typeStr', 'Tipo de campo desconhecido.');
  }
}

/// Definição de um campo individual em um Schema.
@immutable
class FieldDefinition {
  final String name;
  final FieldType type;
  final bool required;
  final dynamic defaultValue;
  final List<String>? enumOptions;

  const FieldDefinition({
    required this.name,
    required this.type,
    this.required = false,
    this.defaultValue,
    this.enumOptions,
  });

  /// Valida se o valor fornecido está em conformidade com as regras deste campo.
  bool validate(dynamic value) {
    if (value == null) {
      return !required;
    }

    switch (type) {
      case FieldType.string:
      case FieldType.text:
      case FieldType.svgPath:
      case FieldType.imageUri:
      case FieldType.nodeRef:
        return value is String;

      case FieldType.number:
        return value is num;

      case FieldType.boolean:
        return value is bool;

      case FieldType.enumType:
        if (value is! String) return false;
        if (enumOptions == null || enumOptions!.isEmpty) return true;
        return enumOptions!.contains(value);

      case FieldType.timePoint:
        return value is int || value is String || value is DateTime;
    }
  }

  FieldDefinition copyWith({
    String? name,
    FieldType? type,
    bool? required,
    dynamic defaultValue,
    List<String>? enumOptions,
  }) {
    return FieldDefinition(
      name: name ?? this.name,
      type: type ?? this.type,
      required: required ?? this.required,
      defaultValue: defaultValue ?? this.defaultValue,
      enumOptions: enumOptions ?? this.enumOptions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'type': type.value,
      'required': required,
      if (defaultValue != null) 'default_value': defaultValue,
      if (enumOptions != null) 'enum_options': enumOptions,
    };
  }

  factory FieldDefinition.fromJson(Map<String, dynamic> json) {
    return FieldDefinition(
      name: json['name'] as String,
      type: FieldType.fromString(json['type'] as String),
      required: json['required'] as bool? ?? false,
      defaultValue: json['default_value'],
      enumOptions: (json['enum_options'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FieldDefinition &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          type == other.type &&
          required == other.required &&
          defaultValue == other.defaultValue;

  @override
  int get hashCode => Object.hash(name, type, required, defaultValue);
}

/// Exceção lançada quando os dados de um nó violam o contrato do Schema.
class SchemaValidationException implements Exception {
  final String message;
  const SchemaValidationException(this.message);

  @override
  String toString() => 'SchemaValidationException: $message';
}

/// Definição de Schema estruturado para tipagem dinâmica de Nodes.
@immutable
class SchemaDefinition {
  final String id;
  final String label;
  final Map<String, FieldDefinition> fields;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SchemaDefinition({
    required this.id,
    required this.label,
    this.fields = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  /// Valida se os dados fornecidos satisfazem todas as restrições dos campos definidos.
  bool validateData(Map<String, dynamic> data) {
    try {
      assertValidData(data);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Valida se os dados fornecidos satisfazem o schema, lançando [SchemaValidationException] em caso de erro.
  void assertValidData(Map<String, dynamic> data) {
    // 1. Verifica campos obrigatórios ausentes
    for (final field in fields.values) {
      if (field.required) {
        if (!data.containsKey(field.name) || data[field.name] == null) {
          throw SchemaValidationException(
            'Campo obrigatório ausente: "${field.name}" no schema "$label" ($id).',
          );
        }
      }
    }

    // 2. Valida os campos presentes
    for (final entry in data.entries) {
      final field = fields[entry.key];
      if (field != null) {
        if (!field.validate(entry.value)) {
          throw SchemaValidationException(
            'Valor inválido para o campo "${entry.key}" do tipo "${field.type.value}": ${entry.value}.',
          );
        }
      }
    }
  }

  SchemaDefinition copyWith({
    String? id,
    String? label,
    Map<String, FieldDefinition>? fields,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SchemaDefinition(
      id: id ?? this.id,
      label: label ?? this.label,
      fields: fields ?? this.fields,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'fields': fields.map((key, value) => MapEntry(key, value.toJson())),
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory SchemaDefinition.fromJson(Map<String, dynamic> json) {
    final fieldsRaw = json['fields'];
    Map<String, FieldDefinition> parsedFields = {};

    if (fieldsRaw is Map<String, dynamic>) {
      parsedFields = fieldsRaw.map(
        (k, v) =>
            MapEntry(k, FieldDefinition.fromJson(v as Map<String, dynamic>)),
      );
    } else if (fieldsRaw is String && fieldsRaw.isNotEmpty) {
      final decoded = jsonDecode(fieldsRaw) as Map<String, dynamic>;
      parsedFields = decoded.map(
        (k, v) =>
            MapEntry(k, FieldDefinition.fromJson(v as Map<String, dynamic>)),
      );
    }

    return SchemaDefinition(
      id: json['id'] as String,
      label: json['label'] as String,
      fields: parsedFields,
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updated_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SchemaDefinition &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          label == other.label &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(id, label, createdAt, updatedAt);
}
