/// DTO de transporte padronizado para respostas e eventos IPC do Asterism.
class CommandEnvelope {
  final bool ok;
  final String? eventId;
  final String? command;
  final List<String> affectedIds;
  final Map<String, dynamic> data;
  final List<String> uiWarnings;
  final String? error;

  const CommandEnvelope({
    required this.ok,
    this.eventId,
    this.command,
    this.affectedIds = const [],
    this.data = const {},
    this.uiWarnings = const [],
    this.error,
  });

  /// Construtor de conveniência para respostas bem-sucedidas.
  factory CommandEnvelope.success({
    String? eventId,
    String? command,
    List<String> affectedIds = const [],
    Map<String, dynamic> data = const {},
    List<String> uiWarnings = const [],
  }) {
    return CommandEnvelope(
      ok: true,
      eventId: eventId,
      command: command,
      affectedIds: affectedIds,
      data: data,
      uiWarnings: uiWarnings,
      error: null,
    );
  }

  /// Construtor de conveniência para respostas de erro.
  factory CommandEnvelope.failure(
    String error, {
    String? eventId,
    String? command,
    List<String> affectedIds = const [],
    Map<String, dynamic> data = const {},
    List<String> uiWarnings = const [],
  }) {
    return CommandEnvelope(
      ok: false,
      eventId: eventId,
      command: command,
      affectedIds: affectedIds,
      data: data,
      uiWarnings: uiWarnings,
      error: error,
    );
  }

  /// Converte o envelope para um Map serializável em JSON com chaves snake_case.
  Map<String, dynamic> toJson() {
    return {
      'ok': ok,
      'event_id': eventId,
      'command': command,
      'affected_ids': affectedIds,
      'data': data,
      'ui_warnings': uiWarnings,
      'error': error,
    };
  }

  /// Reconstrói um envelope a partir de um Map deserializado de JSON.
  factory CommandEnvelope.fromJson(Map<String, dynamic> json) {
    return CommandEnvelope(
      ok: json['ok'] as bool? ?? false,
      eventId: json['event_id'] as String?,
      command: json['command'] as String?,
      affectedIds: (json['affected_ids'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
      data: (json['data'] as Map<dynamic, dynamic>?)?.map(
            (key, value) => MapEntry(key.toString(), value),
          ) ??
          const {},
      uiWarnings: (json['ui_warnings'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
      error: json['error'] as String?,
    );
  }
}
