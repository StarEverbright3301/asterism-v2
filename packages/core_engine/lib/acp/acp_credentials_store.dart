import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import 'acp_cli_config.dart';

/// Credenciais BYOK isoladas em `~/.asterism/credentials.json`.
///
/// Nenhuma chave de API deve ser persistida em `acp_config.json`.
@immutable
class AcpCredentials {
  final String geminiApiKey;
  final String openaiApiKey;
  final String anthropicApiKey;

  const AcpCredentials({
    this.geminiApiKey = '',
    this.openaiApiKey = '',
    this.anthropicApiKey = '',
  });

  bool get hasAnyKey =>
      geminiApiKey.trim().isNotEmpty ||
      openaiApiKey.trim().isNotEmpty ||
      anthropicApiKey.trim().isNotEmpty;

  AcpCredentials copyWith({
    String? geminiApiKey,
    String? openaiApiKey,
    String? anthropicApiKey,
  }) {
    return AcpCredentials(
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      openaiApiKey: openaiApiKey ?? this.openaiApiKey,
      anthropicApiKey: anthropicApiKey ?? this.anthropicApiKey,
    );
  }

  Map<String, dynamic> toJson() => {
        'gemini_api_key': geminiApiKey.trim(),
        'openai_api_key': openaiApiKey.trim(),
        'anthropic_api_key': anthropicApiKey.trim(),
      };

  factory AcpCredentials.fromJson(Map<String, dynamic> json) {
    return AcpCredentials(
      geminiApiKey: (json['gemini_api_key'] as String?)?.trim() ?? '',
      openaiApiKey: (json['openai_api_key'] as String?)?.trim() ?? '',
      anthropicApiKey: (json['anthropic_api_key'] as String?)?.trim() ?? '',
    );
  }

  /// Mascara uma chave de API para exibição segura na UI.
  ///
  /// Ex.: `'sk-proj-1234567890abcdef'` -> `'sk-...cdef'`.
  /// Se vazia retorna `''`, se curta (< 10 chars) retorna `'••••••••'`.
  static String maskKey(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.length < 10) return '••••••••';
    final prefix = trimmed.substring(0, 3);
    final suffix = trimmed.substring(trimmed.length - 4);
    return '$prefix...$suffix';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AcpCredentials) return false;
    return geminiApiKey == other.geminiApiKey &&
        openaiApiKey == other.openaiApiKey &&
        anthropicApiKey == other.anthropicApiKey;
  }

  @override
  int get hashCode => Object.hash(
        geminiApiKey,
        openaiApiKey,
        anthropicApiKey,
      );
}

/// Armazenamento isolado de credenciais BYOK em `~/.asterism/credentials.json`.
class AcpCredentialsStore {
  final String credentialsFilePath;

  AcpCredentialsStore({
    String? credentialsFilePath,
    Map<String, String>? environment,
  }) : credentialsFilePath =
            credentialsFilePath ?? _defaultCredentialsFilePath(environment);

  static String _defaultCredentialsFilePath(
      [Map<String, String>? environment]) {
    final configDir = AsterismPaths.resolveConfigDir(environment: environment);
    return '$configDir${Platform.pathSeparator}credentials.json';
  }

  /// Salva as credenciais de forma síncrona em `credentials.json`.
  void saveSync(AcpCredentials creds) {
    final file = File(credentialsFilePath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(creds.toJson()),
    );
  }

  /// Salva as credenciais em `credentials.json`.
  Future<void> save(AcpCredentials creds) async {
    saveSync(creds);
  }

  /// Carrega as credenciais do disco de forma síncrona.
  AcpCredentials loadSync() {
    final file = File(credentialsFilePath);
    if (!file.existsSync()) {
      return const AcpCredentials();
    }
    try {
      final raw = file.readAsStringSync();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AcpCredentials.fromJson(decoded);
      }
    } catch (_) {
      // Fallback seguro
    }
    return const AcpCredentials();
  }

  /// Carrega as credenciais do disco.
  Future<AcpCredentials> load() async {
    return loadSync();
  }

  /// Resolve a chave efetiva para [provider] (`'gemini'`, `'openai'` ou `'anthropic'`),
  /// buscando primeiro em `credentials.json` e fazendo fallback para variáveis de ambiente.
  String resolveEffectiveKey(
    String provider, {
    Map<String, String>? environment,
    AcpCredentials? loadedCredentials,
  }) {
    final creds = loadedCredentials ?? loadSync();
    final env = environment ?? Platform.environment;
    final norm = provider.trim().toLowerCase();

    if (norm.contains('gemini') || norm.contains('google')) {
      if (creds.geminiApiKey.trim().isNotEmpty) {
        return creds.geminiApiKey.trim();
      }
      return (env['GEMINI_API_KEY'] ?? '').trim();
    }

    if (norm.contains('openai') ||
        norm.contains('gpt') ||
        norm.startsWith('o1') ||
        norm.startsWith('o3')) {
      if (creds.openaiApiKey.trim().isNotEmpty) {
        return creds.openaiApiKey.trim();
      }
      return (env['OPENAI_API_KEY'] ?? '').trim();
    }

    if (norm.contains('anthropic') || norm.contains('claude')) {
      if (creds.anthropicApiKey.trim().isNotEmpty) {
        return creds.anthropicApiKey.trim();
      }
      return (env['ANTHROPIC_API_KEY'] ?? '').trim();
    }

    return '';
  }

  /// Retorna a lista de provedores BYOK (`'gemini'`, `'openai'`, `'anthropic'`) com chave ativa.
  List<String> listAvailableProviders({
    Map<String, String>? environment,
    AcpCredentials? loadedCredentials,
  }) {
    final creds = loadedCredentials ?? loadSync();
    final providers = <String>[];
    for (final p in const ['gemini', 'openai', 'anthropic']) {
      if (resolveEffectiveKey(
        p,
        environment: environment,
        loadedCredentials: creds,
      ).isNotEmpty) {
        providers.add(p);
      }
    }
    return List<String>.unmodifiable(providers);
  }
}
