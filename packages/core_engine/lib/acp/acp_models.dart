import 'package:cli_protocol/cli_protocol.dart';
import 'package:meta/meta.dart';

/// Papel do autor de uma mensagem no protocolo ACP.
enum AcpMessageRole {
  user,
  assistant,
  system,
}

/// Registro de execução de ferramenta (chamada IPC ou CLI) realizada pelo agente.
@immutable
class AcpToolCallRecord {
  final CommandRequest request;
  final CommandEnvelope envelope;
  final bool isAutoVision;

  const AcpToolCallRecord({
    required this.request,
    required this.envelope,
    this.isAutoVision = false,
  });

  Map<String, dynamic> toJson() => {
        'request': request.toJson(),
        'envelope': envelope.toJson(),
        'is_auto_vision': isAutoVision,
      };

  factory AcpToolCallRecord.fromJson(Map<String, dynamic> json) {
    return AcpToolCallRecord(
      request: CommandRequest.fromJson(
        json['request'] as Map<String, dynamic>,
      ),
      envelope: CommandEnvelope.fromJson(
        json['envelope'] as Map<String, dynamic>,
      ),
      isAutoVision: (json['is_auto_vision'] ?? false) as bool,
    );
  }
}

/// Mensagem transmitida entre o usuário e o Agente Asterism via protocolo ACP.
@immutable
class AcpMessage {
  final String id;
  final AcpMessageRole role;
  final String content;
  final DateTime timestamp;
  final List<AcpToolCallRecord> toolCalls;
  final String? screenshotPath;
  final List<String> uiWarnings;

  const AcpMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.toolCalls = const [],
    this.screenshotPath,
    this.uiWarnings = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.name,
        'content': content,
        'timestamp': timestamp.toIso8601String(),
        'tool_calls': toolCalls.map((t) => t.toJson()).toList(),
        if (screenshotPath != null) 'screenshot_path': screenshotPath,
        'ui_warnings': uiWarnings,
      };

  factory AcpMessage.fromJson(Map<String, dynamic> json) {
    final rawCalls = json['tool_calls'];
    final List<AcpToolCallRecord> toolCallsList = rawCalls is List
        ? rawCalls
            .whereType<Map<String, dynamic>>()
            .map(AcpToolCallRecord.fromJson)
            .toList()
        : const [];

    final rawWarnings = json['ui_warnings'];
    final List<String> warningsList = rawWarnings is List
        ? rawWarnings.map((w) => w.toString()).toList()
        : const [];

    return AcpMessage(
      id: (json['id'] ?? '') as String,
      role: AcpMessageRole.values.firstWhere(
        (r) => r.name == json['role'],
        orElse: () => AcpMessageRole.assistant,
      ),
      content: (json['content'] ?? '') as String,
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now(),
      toolCalls: toolCallsList,
      screenshotPath: json['screenshot_path'] as String?,
      uiWarnings: warningsList,
    );
  }
}

/// Resposta produzida pelo transporte de raciocínio ontológico (LLM ou mock).
@immutable
class AcpTurnResponse {
  final String replyText;
  final List<CommandRequest> commands;

  const AcpTurnResponse({
    required this.replyText,
    this.commands = const [],
  });
}
