import 'dart:convert';
import 'package:meta/meta.dart';

/// DTO imutável que representa uma requisição IPC enviada pelo cliente CLI ao Core Engine.
@immutable
class CommandRequest {
  final String id;
  final String domain;
  final String action;
  final Map<String, dynamic> payload;
  final String? token;

  const CommandRequest({
    required this.id,
    required this.domain,
    required this.action,
    this.payload = const {},
    this.token,
  });

  /// Identificador de comando no formato `domain.action`.
  String get fullCommand => '$domain.$action';

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'domain': domain,
      'action': action,
      'payload': payload,
      if (token != null) 'token': token,
    };
  }

  factory CommandRequest.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> parsedPayload = const {};
    final rawPayload = json['payload'];
    if (rawPayload is Map) {
      parsedPayload = rawPayload.map((k, v) => MapEntry(k.toString(), v));
    } else if (rawPayload is String && rawPayload.trim().isNotEmpty) {
      final decoded = jsonDecode(rawPayload);
      if (decoded is Map) {
        parsedPayload = decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    }

    return CommandRequest(
      id: json['id'] as String,
      domain: json['domain'] as String,
      action: json['action'] as String,
      payload: parsedPayload,
      token: json['token'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommandRequest &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          domain == other.domain &&
          action == other.action &&
          token == other.token &&
          jsonEncode(payload) == jsonEncode(other.payload);

  @override
  int get hashCode => Object.hash(id, domain, action, token);

  @override
  String toString() =>
      'CommandRequest(id: $id, fullCommand: $fullCommand, token: $token, payload: $payload)';
}
