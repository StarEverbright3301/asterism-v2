import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import 'acp_cli_config.dart';
import 'acp_credentials_store.dart';

/// Assinatura de função para busca HTTP de tags do Ollama (permite injeção em testes).
typedef OllamaHttpGetTags = Future<String?> Function(String endpoint);

/// Assinatura de função para execução de `ollama list` via processo (permite injeção em testes).
typedef OllamaListProcessRunner = Future<ProcessResult> Function(
  String executablePath,
  List<String> args,
);

/// Informações sobre um runtime ACP detectado localmente no PC.
@immutable
class DetectedRuntime {
  final AcpCliPreset preset;
  final bool isAvailable;
  final String? executablePath;
  final List<String> models;
  final String statusDetail;

  const DetectedRuntime({
    required this.preset,
    required this.isAvailable,
    this.executablePath,
    this.models = const [],
    this.statusDetail = '',
  });
}

/// Resultado consolidado do escaneamento de runtimes ACP instalados na máquina.
@immutable
class AcpRuntimeScanResult {
  final bool isOllamaRunning;
  final List<String> ollamaModels;
  final Map<AcpCliPreset, String?> detectedExecutables;
  final List<String> availableByokProviders;

  const AcpRuntimeScanResult({
    this.isOllamaRunning = false,
    this.ollamaModels = const [],
    this.detectedExecutables = const {},
    this.availableByokProviders = const [],
  });

  /// Lista ordenada de presets efetivamente disponíveis neste ambiente.
  List<AcpCliPreset> get availablePresets {
    final presets = <AcpCliPreset>[];
    if (isOllamaRunning ||
        ollamaModels.isNotEmpty ||
        detectedExecutables[AcpCliPreset.ollamaLocal] != null) {
      presets.add(AcpCliPreset.ollamaLocal);
    }
    for (final cliPreset in const [
      AcpCliPreset.geminiCli,
      AcpCliPreset.claudeCode,
      AcpCliPreset.codexCli,
      AcpCliPreset.customCli,
    ]) {
      if (detectedExecutables[cliPreset] != null) {
        presets.add(cliPreset);
      }
    }
    if (availableByokProviders.isNotEmpty) {
      presets.add(AcpCliPreset.byokApi);
    }
    if (!presets.contains(AcpCliPreset.builtinOntological)) {
      presets.add(AcpCliPreset.builtinOntological);
    }
    return List<AcpCliPreset>.unmodifiable(presets);
  }

  /// Seleciona automaticamente a melhor configuração padrão caso [existingConfig]
  /// não tenha sido customizado manualmente (ou seja o primeiro boot).
  AcpCliConfig selectBestDefaultConfig({AcpCliConfig? existingConfig}) {
    if (existingConfig != null &&
        existingConfig != const AcpCliConfig.builtin()) {
      return existingConfig;
    }

    // 1º Ollama Local com o primeiro modelo real instalado
    if (ollamaModels.isNotEmpty) {
      return AcpCliConfig.forPreset(AcpCliPreset.ollamaLocal).copyWith(
        selectedModel: ollamaModels.first,
        executable: detectedExecutables[AcpCliPreset.ollamaLocal] ?? 'ollama',
      );
    }

    // 2º Primeira CLI instalada (geminiCli, claudeCode, codexCli)
    for (final cliPreset in const [
      AcpCliPreset.geminiCli,
      AcpCliPreset.claudeCode,
      AcpCliPreset.codexCli,
    ]) {
      final exePath = detectedExecutables[cliPreset];
      if (exePath != null && exePath.isNotEmpty) {
        return AcpCliConfig.forPreset(cliPreset);
      }
    }

    // 3º Modelos BYOK (API) se houver chave configurada
    if (availableByokProviders.isNotEmpty) {
      final firstProvider = availableByokProviders.first;
      String defaultModel = 'gemini-2.5-flash';
      if (firstProvider == 'openai') {
        defaultModel = 'gpt-4o-mini';
      } else if (firstProvider == 'anthropic') {
        defaultModel = 'claude-3-7-sonnet';
      }
      return AcpCliConfig.forPreset(AcpCliPreset.byokApi).copyWith(
        selectedModel: defaultModel,
      );
    }

    // 4º Fallback nativo: Motor Ontológico Local
    return const AcpCliConfig.builtin();
  }
}

/// Scanner assíncrono e determinístico de runtimes ACP instalados no computador.
class AcpRuntimeScanner {
  final OllamaHttpGetTags? httpGetTags;
  final OllamaListProcessRunner? processRunner;
  final AcpCredentialsStore? credentialsStore;

  const AcpRuntimeScanner({
    this.httpGetTags,
    this.processRunner,
    this.credentialsStore,
  });

  /// Escaneia o ambiente local em busca de Ollama ativo (`/api/tags` ou `ollama list`),
  /// binários de CLI no `PATH` (`ollama`, `gemini`, `claude`, `codex`) sem abrir janelas CMD,
  /// e chaves BYOK configuradas.
  Future<AcpRuntimeScanResult> scan({
    Map<String, String>? environment,
    String ollamaEndpoint = 'http://127.0.0.1:11434',
    AcpCredentials? credentials,
  }) async {
    final detectedExecutables = <AcpCliPreset, String?>{};

    for (final preset in const [
      AcpCliPreset.ollamaLocal,
      AcpCliPreset.geminiCli,
      AcpCliPreset.claudeCode,
      AcpCliPreset.codexCli,
    ]) {
      detectedExecutables[preset] = AcpCliConfigStore.resolveExecutablePath(
        preset.defaultExecutable,
        environment: environment,
      );
    }

    bool isOllamaRunning = false;
    final ollamaModels = <String>[];

    // 1. Consulta HTTP GET $ollamaEndpoint/api/tags (timeout 600ms)
    try {
      final rawTags = httpGetTags != null
          ? await httpGetTags!(ollamaEndpoint)
          : await _defaultHttpGetTags(ollamaEndpoint);
      if (rawTags != null && rawTags.trim().isNotEmpty) {
        isOllamaRunning = true;
        final decoded = jsonDecode(rawTags);
        if (decoded is Map<String, dynamic>) {
          final modelsList = decoded['models'];
          if (modelsList is List) {
            for (final item in modelsList) {
              if (item is Map) {
                final name = (item['name'] ?? item['model'])?.toString().trim();
                if (name != null &&
                    name.isNotEmpty &&
                    !ollamaModels.contains(name)) {
                  ollamaModels.add(name);
                }
              }
            }
          }
        }
      }
    } catch (_) {
      // Daemon do Ollama offline ou inacessível via HTTP
    }

    // 2. Fallback via `ollama list` caso o binário exista mas o HTTP não tenha retornado modelos
    final ollamaExe = detectedExecutables[AcpCliPreset.ollamaLocal];
    if (ollamaModels.isEmpty && ollamaExe != null) {
      try {
        final ProcessResult result;
        if (processRunner != null) {
          result = await processRunner!(ollamaExe, const ['list']);
        } else {
          result = await Process.run(
            ollamaExe,
            const ['list'],
            runInShell: false,
          ).timeout(const Duration(milliseconds: 1200));
        }
        if (result.exitCode == 0) {
          final lines = result.stdout.toString().split('\n');
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.isEmpty) continue;
            if (i == 0 && line.toUpperCase().startsWith('NAME')) continue;
            final firstCol = line.split(RegExp(r'\s+')).first.trim();
            if (firstCol.isNotEmpty && !ollamaModels.contains(firstCol)) {
              ollamaModels.add(firstCol);
            }
          }
        }
      } catch (_) {
        // Ignora falhas de subprocesso
      }
    }

    // 3. Verifica chaves BYOK
    final store =
        credentialsStore ?? AcpCredentialsStore(environment: environment);
    final availableByok = store.listAvailableProviders(
      environment: environment,
      loadedCredentials: credentials,
    );

    return AcpRuntimeScanResult(
      isOllamaRunning: isOllamaRunning,
      ollamaModels: List<String>.unmodifiable(ollamaModels),
      detectedExecutables: Map<AcpCliPreset, String?>.unmodifiable(
        detectedExecutables,
      ),
      availableByokProviders: availableByok,
    );
  }

  static Future<String?> _defaultHttpGetTags(String ollamaEndpoint) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 600);
    try {
      final base = ollamaEndpoint.endsWith('/')
          ? ollamaEndpoint.substring(0, ollamaEndpoint.length - 1)
          : ollamaEndpoint;
      final uri = Uri.parse('$base/api/tags');
      final request =
          await client.getUrl(uri).timeout(const Duration(milliseconds: 600));
      final response =
          await request.close().timeout(const Duration(milliseconds: 600));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(milliseconds: 600));
      }
    } finally {
      client.close(force: true);
    }
    return null;
  }
}
