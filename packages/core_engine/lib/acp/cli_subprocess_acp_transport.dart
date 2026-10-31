import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'acp_agent_controller.dart';
import 'acp_cli_config.dart';
import 'acp_models.dart';
import 'system_prompt.dart';

/// Assinatura de função para execução de subprocesso ACP CLI (permite injeção em testes).
typedef AcpProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> args, {
  Map<String, String>? environment,
  String? workingDirectory,
});

/// Transporte ACP que invoca ferramentas CLI externas (Gemini CLI, Claude Code, Codex CLI ou Custom)
/// passando o System Prompt Ontológico, modelo, nível de raciocínio e contexto da sessão.
class CliSubprocessAcpTransport implements AcpTransport {
  final AcpCliConfig config;
  final OntologicalAcpTransport fallbackTransport;
  final AcpProcessRunner? processRunner;

  CliSubprocessAcpTransport({
    required this.config,
    OntologicalAcpTransport? fallbackTransport,
    this.processRunner,
  }) : fallbackTransport = fallbackTransport ?? OntologicalAcpTransport();

  /// Determina se o executável resolvido requer `runInShell: true`.
  ///
  /// No Windows, executáveis `.exe` diretos devem rodar com `runInShell: false`
  /// para evitar o flash de janela do `cmd.exe`. Apenas scripts `.cmd` e `.bat`
  /// requerem `runInShell: true`.
  static bool shouldRunInShell(String resolvedExecutable) {
    if (!Platform.isWindows) return false;
    final lower = resolvedExecutable.trim().toLowerCase();
    return lower.endsWith('.cmd') || lower.endsWith('.bat');
  }

  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    if (config.preset == AcpCliPreset.builtinOntological ||
        config.executable.trim() == 'builtin') {
      return fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
    }

    final composedPrompt = _buildEnrichedPrompt(
      userPrompt: userPrompt,
      history: history,
      systemPrompt: systemPrompt,
    );

    final effectiveArgs = <String>[
      ...config.arguments,
      composedPrompt,
    ];

    final env = <String, String>{
      'ASTERISM_ACP_MODEL': config.selectedModel,
      'ASTERISM_ACP_REASONING_LEVEL': config.reasoningLevel.name,
      'ASTERISM_CLI_PATH': config.asterismCliPath ?? 'asterism-cli',
      'ASTERISM_PASS_STDIN': config.passPromptViaStdin.toString(),
    };

    try {
      final ProcessResult result;
      if (processRunner != null) {
        result = await processRunner!(
          config.executable,
          effectiveArgs,
          environment: env,
          workingDirectory: config.workingDirectory,
        );
      } else {
        final resolvedExe =
            AcpCliConfigStore.resolveExecutablePath(config.executable) ??
                config.executable;
        final useShell = shouldRunInShell(resolvedExe);

        if (config.passPromptViaStdin) {
          final process = await Process.start(
            resolvedExe,
            config.arguments,
            environment: env,
            workingDirectory: config.workingDirectory,
            runInShell: useShell,
          );
          process.stdin.writeln(composedPrompt);
          await process.stdin.close();
          final stdoutStr = await process.stdout.transform(utf8.decoder).join();
          final stderrStr = await process.stderr.transform(utf8.decoder).join();
          final exitCode = await process.exitCode;
          result = ProcessResult(process.pid, exitCode, stdoutStr, stderrStr);
        } else {
          result = await Process.run(
            resolvedExe,
            effectiveArgs,
            environment: env,
            workingDirectory: config.workingDirectory,
            runInShell: useShell,
          );
        }
      }

      if (result.exitCode == 0) {
        final stdoutStr = result.stdout.toString().trim();
        final extractedCommands =
            OntologicalPromptParser.extractCommands(stdoutStr);
        final cleanedReply = _stripCommandBlocks(stdoutStr);

        return AcpTurnResponse(
          replyText: cleanedReply.isNotEmpty
              ? cleanedReply
              : (stdoutStr.isNotEmpty
                  ? stdoutStr
                  : 'Comandos ACP CLI executados com sucesso.'),
          commands: extractedCommands,
        );
      }

      final fallback = await fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
      return AcpTurnResponse(
        replyText:
            '[ACP CLI (${config.executable}) retornou código ${result.exitCode} — Fallback Local Ativado]\n${fallback.replyText}',
        commands: fallback.commands,
      );
    } catch (e) {
      final fallback = await fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
      return AcpTurnResponse(
        replyText:
            '[ACP CLI (${config.executable}) indisponível — Fallback Local Ativado]\n${fallback.replyText}',
        commands: fallback.commands,
      );
    }
  }

  String _buildEnrichedPrompt({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) {
    final buffer = StringBuffer();
    buffer.writeln(systemPrompt.trim());
    buffer.writeln();
    buffer.writeln('## Active ACP Session Configuration');
    buffer.writeln('- Preset: ${config.preset.label} (${config.preset.name})');
    buffer.writeln('- Selected Model: ${config.selectedModel}');
    buffer.writeln(
      '- Reasoning Level: ${config.reasoningLevel.name} (${config.reasoningLevel.label})',
    );
    buffer.writeln(
      '- asterism-cli Binary: ${config.asterismCliPath ?? 'asterism-cli'}',
    );

    if (history.length > 1) {
      buffer.writeln();
      buffer.writeln('## Recent Conversation Context');
      final recent =
          history.length > 6 ? history.sublist(history.length - 6) : history;
      for (final msg in recent) {
        if (msg.content == userPrompt && msg == recent.last) continue;
        buffer.writeln('[${msg.role.name.toUpperCase()}]: ${msg.content}');
      }
    }

    buffer.writeln();
    buffer.writeln('## User Instruction');
    buffer.writeln(userPrompt);
    return buffer.toString();
  }

  String _stripCommandBlocks(String raw) {
    final withoutCodeBlocks = raw
        .replaceAll(RegExp(r'```(?:json|bash|sh|cli)?\s*[\s\S]*?```'), '')
        .trim();
    return withoutCodeBlocks;
  }
}
