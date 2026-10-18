import 'package:meta/meta.dart';

/// Informações de tempo de execução do servidor IPC embutido do Asterism.
@immutable
class RuntimeInfo {
  final int port;
  final String token;
  final int pid;
  final int startedAt;

  const RuntimeInfo({
    required this.port,
    required this.token,
    required this.pid,
    required this.startedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'port': port,
      'token': token,
      'pid': pid,
      'started_at': startedAt,
    };
  }

  factory RuntimeInfo.fromJson(Map<String, dynamic> json) {
    return RuntimeInfo(
      port: (json['port'] as num).toInt(),
      token: json['token'] as String,
      pid: (json['pid'] as num).toInt(),
      startedAt: ((json['started_at'] ?? json['startedAt']) as num).toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuntimeInfo &&
          runtimeType == other.runtimeType &&
          port == other.port &&
          token == other.token &&
          pid == other.pid &&
          startedAt == other.startedAt;

  @override
  int get hashCode => Object.hash(port, token, pid, startedAt);

  @override
  String toString() =>
      'RuntimeInfo(port: $port, token: $token, pid: $pid, startedAt: $startedAt)';
}
