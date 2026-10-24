import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

/// Presets suportados de ferramentas ACP CLI externas e motor ontológico nativo.
enum AcpCliPreset {
  geminiCli(
    label: 'Gemini CLI',
    defaultExecutable: 'gemini',
    defaultArgs: ['-p'],
    defaultModels: ['gemini-2.5-pro', 'gemini-2.5-flash'],
  ),
  claudeCode(
    label: 'Claude Code',
    defaultExecutable: 'claude',
    defaultArgs: ['-p'],
    defaultModels: ['claude-3-7-sonnet', 'claude-opus-4'],
  ),
  codexCli(
    label: 'Codex CLI',
    defaultExecutable: 'codex',
    defaultArgs: ['--quiet'],
    defaultModels: ['o3-mini', 'gpt-4.1'],
  ),
  customCli(
    label: 'Custom ACP CLI',
    defaultExecutable: 'custom-acp',
    defaultArgs: [],
    defaultModels: ['default'],
  ),
  builtinOntological(
    label: 'Motor Ontológico Local',
    defaultExecutable: 'builtin',
    defaultArgs: [],
    defaultModels: ['ontological-v2', 'ontological-fast'],
  );

  final String label;
  final String defaultExecutable;
  final List<String> defaultArgs;
  final List<String> defaultModels;

  const AcpCliPreset({
    required this.label,
    required this.defaultExecutable,
    required this.defaultArgs,
    required this.defaultModels,
  });
}

/// Nível de profundidade de raciocínio solicitado ao modelo ACP.
enum AcpReasoningLevel {
  low('Low'),
  medium('Medium'),
  high('High'),
  max('Max');

  final String label;
  const AcpReasoningLevel(this.label);
}

/// Configuração imutável de execução do transporte ACP CLI.
@immutable
class AcpCliConfig {
  final AcpCliPreset preset;
  final String executable;
  final List<String> arguments;
  final String selectedModel;
  final AcpReasoningLevel reasoningLevel;
  final bool passPromptViaStdin;
  final String? asterismCliPath;
  final String? workingDirectory;

  const AcpCliConfig({
    this.preset = AcpCliPreset.builtinOntological,
    this.executable = 'builtin',
    this.arguments = const [],
    this.selectedModel = 'ontological-v2',
    this.reasoningLevel = AcpReasoningLevel.high,
    this.passPromptViaStdin = false,
    this.asterismCliPath,
    this.workingDirectory,
  });

  /// Configuração padrão utilizando o Motor Ontológico Local.
  const AcpCliConfig.builtin()
      : preset = AcpCliPreset.builtinOntological,
        executable = 'builtin',
        arguments = const [],
        selectedModel = 'ontological-v2',
        reasoningLevel = AcpReasoningLevel.high,
        passPromptViaStdin = false,
        asterismCliPath = null,
        workingDirectory = null;

  /// Constrói a configuração padrão para um determinado [preset].
  factory AcpCliConfig.forPreset(
    AcpCliPreset preset, {
    AcpReasoningLevel reasoningLevel = AcpReasoningLevel.high,
    String? asterismCliPath,
    String? workingDirectory,
  }) {
    return AcpCliConfig(
      preset: preset,
      executable: preset.defaultExecutable,
      arguments: List<String>.unmodifiable(preset.defaultArgs),
      selectedModel: preset.defaultModels.first,
      reasoningLevel: reasoningLevel,
      passPromptViaStdin: false,
      asterismCliPath: asterismCliPath,
      workingDirectory: workingDirectory,
    );
  }

  /// Lista de modelos disponíveis para o preset atual, incluindo [selectedModel] caso seja customizado.
  List<String> get availableModels {
    final models = <String>[...preset.defaultModels];
    if (selectedModel.isNotEmpty && !models.contains(selectedModel)) {
      models.insert(0, selectedModel);
    }
    return List<String>.unmodifiable(models);
  }

  AcpCliConfig copyWith({
    AcpCliPreset? preset,
    String? executable,
    List<String>? arguments,
    String? selectedModel,
    AcpReasoningLevel? reasoningLevel,
    bool? passPromptViaStdin,
    String? asterismCliPath,
    String? workingDirectory,
  }) {
    return AcpCliConfig(
      preset: preset ?? this.preset,
      executable: executable ?? this.executable,
      arguments: arguments != null
          ? List<String>.unmodifiable(arguments)
          : this.arguments,
      selectedModel: selectedModel ?? this.selectedModel,
      reasoningLevel: reasoningLevel ?? this.reasoningLevel,
      passPromptViaStdin: passPromptViaStdin ?? this.passPromptViaStdin,
      asterismCliPath: asterismCliPath ?? this.asterismCliPath,
      workingDirectory: workingDirectory ?? this.workingDirectory,
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': preset.name,
        'executable': executable,
        'arguments': arguments,
        'selected_model': selectedModel,
        'reasoning_level': reasoningLevel.name,
        'pass_prompt_via_stdin': passPromptViaStdin,
        if (asterismCliPath != null) 'asterism_cli_path': asterismCliPath,
        if (workingDirectory != null) 'working_directory': workingDirectory,
      };

  factory AcpCliConfig.fromJson(Map<String, dynamic> json) {
    final preset = AcpCliPreset.values.firstWhere(
      (p) => p.name == json['preset'],
      orElse: () => AcpCliPreset.builtinOntological,
    );
    final reasoning = AcpReasoningLevel.values.firstWhere(
      (r) => r.name == json['reasoning_level'],
      orElse: () => AcpReasoningLevel.high,
    );
    final rawArgs = json['arguments'];
    final args = rawArgs is List
        ? List<String>.unmodifiable(rawArgs.map((e) => e.toString()))
        : List<String>.unmodifiable(preset.defaultArgs);

    return AcpCliConfig(
      preset: preset,
      executable: (json['executable'] as String?) ?? preset.defaultExecutable,
      arguments: args,
      selectedModel:
          (json['selected_model'] as String?) ?? preset.defaultModels.first,
      reasoningLevel: reasoning,
      passPromptViaStdin: (json['pass_prompt_via_stdin'] as bool?) ?? false,
      asterismCliPath: json['asterism_cli_path'] as String?,
      workingDirectory: json['working_directory'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AcpCliConfig) return false;
    if (preset != other.preset ||
        executable != other.executable ||
        selectedModel != other.selectedModel ||
        reasoningLevel != other.reasoningLevel ||
        passPromptViaStdin != other.passPromptViaStdin ||
        asterismCliPath != other.asterismCliPath ||
        workingDirectory != other.workingDirectory ||
        arguments.length != other.arguments.length) {
      return false;
    }
    for (int i = 0; i < arguments.length; i++) {
      if (arguments[i] != other.arguments[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        preset,
        executable,
        Object.hashAll(arguments),
        selectedModel,
        reasoningLevel,
        passPromptViaStdin,
        asterismCliPath,
        workingDirectory,
      );
}

/// Definição de uma skill de barra (`/`) disponível no console do agente.
@immutable
class AcpSkillDefinition {
  final String command;
  final String title;
  final String description;
  final String promptTemplate;

  const AcpSkillDefinition({
    required this.command,
    required this.title,
    required this.description,
    required this.promptTemplate,
  });

  /// Catálogo padrão de skills ontológicas do Asterism 2.0.
  static const List<AcpSkillDefinition> defaultSkills = [
    AcpSkillDefinition(
      command: '/ontological-build',
      title: 'Decompor nos 4 Átomos',
      description: 'Decompor ideia nos 4 Átomos (Schemas, Nodes, Edges, Views)',
      promptTemplate: '/ontological-build Estruture um espaço completo para: ',
    ),
    AcpSkillDefinition(
      command: '/inspect-vision',
      title: 'Inspecionar Tela',
      description: 'Capturar e auditar tela (inspect screenshot --annotate)',
      promptTemplate: '/inspect-vision',
    ),
    AcpSkillDefinition(
      command: '/mount-html',
      title: 'Montar HTML Sandbox',
      description: 'Montar widget interativo em html_sandbox',
      promptTemplate: '/mount-html ',
    ),
    AcpSkillDefinition(
      command: '/spatial-map',
      title: 'Criar Mapa Espacial 2D',
      description: 'Criar mapa fractal 2D com pinos (SpatialCanvas)',
      promptTemplate: '/spatial-map ',
    ),
    AcpSkillDefinition(
      command: '/graph-lineage',
      title: 'Grafo de Linhagem SVG',
      description: 'Construir grafo de linhagem com glifos SVG (GraphCanvas)',
      promptTemplate: '/graph-lineage ',
    ),
    AcpSkillDefinition(
      command: '/timeline',
      title: 'Linha do Tempo em Raias',
      description: 'Construir linha do tempo em raias (AxisTrack)',
      promptTemplate: '/timeline ',
    ),
    AcpSkillDefinition(
      command: '/snapshot',
      title: 'Criar Snapshot',
      description: 'Criar snapshot nomeado do estado (state snapshot)',
      promptTemplate: '/snapshot ',
    ),
    AcpSkillDefinition(
      command: '/undo',
      title: 'Desfazer Mutação',
      description: 'Desfazer última mutação (state undo)',
      promptTemplate: '/undo',
    ),
  ];
}

/// Armazenamento síncrono/assíncrono de [AcpCliConfig] e verificação de binários no PATH.
class AcpCliConfigStore {
  final String configFilePath;

  AcpCliConfigStore({String? configFilePath})
      : configFilePath = configFilePath ?? _defaultConfigFilePath();

  static String _defaultConfigFilePath() {
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    return '$home${Platform.pathSeparator}.asterism${Platform.pathSeparator}acp_config.json';
  }

  /// Salva a configuração em disco de forma síncrona.
  void saveSync(AcpCliConfig config) {
    final file = File(configFilePath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(config.toJson()),
    );
  }

  /// Salva a configuração em disco.
  Future<void> save(AcpCliConfig config) async {
    saveSync(config);
  }

  /// Carrega a configuração do disco de forma síncrona, retornando [AcpCliConfig.builtin] se ausente.
  AcpCliConfig loadSync() {
    final file = File(configFilePath);
    if (!file.existsSync()) {
      return const AcpCliConfig.builtin();
    }
    try {
      final raw = file.readAsStringSync();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AcpCliConfig.fromJson(decoded);
      }
    } catch (_) {
      // Fallback seguro caso o JSON esteja corrompido
    }
    return const AcpCliConfig.builtin();
  }

  /// Carrega a configuração do disco.
  Future<AcpCliConfig> load() async {
    return loadSync();
  }

  /// Verifica de forma 100% síncrona se [executable] está disponível no sistema ou no `PATH`.
  static bool checkExecutableAvailable(
    String executable, {
    Map<String, String>? environment,
  }) {
    final trimmed = executable.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed == 'builtin') return true;

    final directFile = File(trimmed);
    if (directFile.existsSync()) return true;

    final env = environment ?? Platform.environment;
    final pathRaw = env['PATH'] ?? env['Path'] ?? env['path'] ?? '';
    if (pathRaw.isEmpty) return false;

    final separator = Platform.isWindows ? ';' : ':';
    final directories = pathRaw
        .split(separator)
        .map((d) => d.trim())
        .where((d) => d.isNotEmpty);

    final candidates = <String>[trimmed];
    if (Platform.isWindows) {
      final lower = trimmed.toLowerCase();
      if (!lower.endsWith('.exe') &&
          !lower.endsWith('.cmd') &&
          !lower.endsWith('.bat') &&
          !lower.endsWith('.ps1')) {
        candidates.addAll([
          '$trimmed.exe',
          '$trimmed.cmd',
          '$trimmed.bat',
          '$trimmed.ps1',
        ]);
      }
    }

    for (final dir in directories) {
      for (final candidate in candidates) {
        final fullPath = '$dir${Platform.pathSeparator}$candidate';
        if (File(fullPath).existsSync()) {
          return true;
        }
      }
    }

    return false;
  }
}
