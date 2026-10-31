import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

/// Utilitário compartilhado de resolução de caminhos locais do Asterism 2.0.
class AsterismPaths {
  const AsterismPaths._();

  /// Resolve o diretório base de configuração (`<base>/.asterism`).
  ///
  /// No Windows (ou quando `USERPROFILE`/`APPDATA` estão presentes sem `HOME` explícito),
  /// prioriza `USERPROFILE`, depois `APPDATA`, depois `HOME` e por fim `Directory.systemTemp.path`.
  static String resolveConfigDir({
    Map<String, String>? environment,
    bool? isWindowsOverride,
  }) {
    final env = environment ?? Platform.environment;
    final isWin = isWindowsOverride ?? Platform.isWindows;

    String? base;
    if (isWin) {
      base = _nonEmpty(env['USERPROFILE']) ??
          _nonEmpty(env['APPDATA']) ??
          _nonEmpty(env['HOME']);
    } else {
      base = _nonEmpty(env['HOME']) ??
          _nonEmpty(env['USERPROFILE']) ??
          _nonEmpty(env['APPDATA']);
    }

    base ??= Directory.systemTemp.path;
    return '$base${Platform.pathSeparator}.asterism';
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Presets suportados de ferramentas ACP CLI externas, Ollama local, BYOK HTTP e motor ontológico nativo.
enum AcpCliPreset {
  ollamaLocal(
    label: 'Ollama Local',
    defaultExecutable: 'ollama',
    defaultArgs: [],
    defaultModels: ['llama3', 'qwen2.5-coder', 'deepseek-r1'],
    badge: 'OLLAMA',
  ),
  geminiCli(
    label: 'Gemini CLI',
    defaultExecutable: 'gemini',
    defaultArgs: ['-p'],
    defaultModels: ['gemini-2.5-pro', 'gemini-2.5-flash'],
    badge: 'GEMINI',
  ),
  claudeCode(
    label: 'Claude Code',
    defaultExecutable: 'claude',
    defaultArgs: ['-p'],
    defaultModels: ['claude-3-7-sonnet', 'claude-opus-4'],
    badge: 'CLAUDE',
  ),
  codexCli(
    label: 'Codex CLI',
    defaultExecutable: 'codex',
    defaultArgs: ['--quiet'],
    defaultModels: ['o3-mini', 'gpt-4.1'],
    badge: 'CODEX',
  ),
  customCli(
    label: 'Custom ACP CLI',
    defaultExecutable: 'custom-acp',
    defaultArgs: [],
    defaultModels: ['default'],
    badge: 'CLI',
  ),
  byokApi(
    label: 'Modelos BYOK (API)',
    defaultExecutable: 'byok-http',
    defaultArgs: [],
    defaultModels: ['gemini-2.5-flash', 'gpt-4o-mini', 'claude-3-7-sonnet'],
    badge: 'BYOK',
  ),
  builtinOntological(
    label: 'Motor Ontológico Local',
    defaultExecutable: 'builtin',
    defaultArgs: [],
    defaultModels: ['ontological-v2', 'ontological-fast'],
    badge: 'LOCAL',
  );

  final String label;
  final String defaultExecutable;
  final List<String> defaultArgs;
  final List<String> defaultModels;
  final String badge;

  const AcpCliPreset({
    required this.label,
    required this.defaultExecutable,
    required this.defaultArgs,
    required this.defaultModels,
    required this.badge,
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

/// Configuração imutável de execução do transporte ACP CLI e preferências de workspace.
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
  final String ollamaEndpoint;
  final bool confirmBeforeSave;
  final bool groupNodesByFolder;
  final bool dockedWindowsInBar;
  final bool reopenLayoutOnStart;

  const AcpCliConfig({
    this.preset = AcpCliPreset.builtinOntological,
    this.executable = 'builtin',
    this.arguments = const [],
    this.selectedModel = 'ontological-v2',
    this.reasoningLevel = AcpReasoningLevel.high,
    this.passPromptViaStdin = false,
    this.asterismCliPath,
    this.workingDirectory,
    this.ollamaEndpoint = 'http://127.0.0.1:11434',
    this.confirmBeforeSave = false,
    this.groupNodesByFolder = true,
    this.dockedWindowsInBar = true,
    this.reopenLayoutOnStart = true,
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
        workingDirectory = null,
        ollamaEndpoint = 'http://127.0.0.1:11434',
        confirmBeforeSave = false,
        groupNodesByFolder = true,
        dockedWindowsInBar = true,
        reopenLayoutOnStart = true;

  /// Constrói a configuração padrão para um determinado [preset].
  factory AcpCliConfig.forPreset(
    AcpCliPreset preset, {
    AcpReasoningLevel reasoningLevel = AcpReasoningLevel.high,
    String? asterismCliPath,
    String? workingDirectory,
    String ollamaEndpoint = 'http://127.0.0.1:11434',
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
      ollamaEndpoint: ollamaEndpoint,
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
    String? ollamaEndpoint,
    bool? confirmBeforeSave,
    bool? groupNodesByFolder,
    bool? dockedWindowsInBar,
    bool? reopenLayoutOnStart,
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
      ollamaEndpoint: ollamaEndpoint ?? this.ollamaEndpoint,
      confirmBeforeSave: confirmBeforeSave ?? this.confirmBeforeSave,
      groupNodesByFolder: groupNodesByFolder ?? this.groupNodesByFolder,
      dockedWindowsInBar: dockedWindowsInBar ?? this.dockedWindowsInBar,
      reopenLayoutOnStart: reopenLayoutOnStart ?? this.reopenLayoutOnStart,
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
        'ollama_endpoint': ollamaEndpoint,
        'confirm_before_save': confirmBeforeSave,
        'group_nodes_by_folder': groupNodesByFolder,
        'docked_windows_in_bar': dockedWindowsInBar,
        'reopen_layout_on_start': reopenLayoutOnStart,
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
      ollamaEndpoint:
          (json['ollama_endpoint'] as String?) ?? 'http://127.0.0.1:11434',
      confirmBeforeSave: (json['confirm_before_save'] as bool?) ?? false,
      groupNodesByFolder: (json['group_nodes_by_folder'] as bool?) ?? true,
      dockedWindowsInBar: (json['docked_windows_in_bar'] as bool?) ?? true,
      reopenLayoutOnStart: (json['reopen_layout_on_start'] as bool?) ?? true,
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
        ollamaEndpoint != other.ollamaEndpoint ||
        confirmBeforeSave != other.confirmBeforeSave ||
        groupNodesByFolder != other.groupNodesByFolder ||
        dockedWindowsInBar != other.dockedWindowsInBar ||
        reopenLayoutOnStart != other.reopenLayoutOnStart ||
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
        ollamaEndpoint,
        confirmBeforeSave,
        groupNodesByFolder,
        dockedWindowsInBar,
        reopenLayoutOnStart,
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

  AcpCliConfigStore({
    String? configFilePath,
    Map<String, String>? environment,
  }) : configFilePath = configFilePath ?? _defaultConfigFilePath(environment);

  static String _defaultConfigFilePath([Map<String, String>? environment]) {
    final configDir = AsterismPaths.resolveConfigDir(environment: environment);
    return '$configDir${Platform.pathSeparator}acp_config.json';
  }

  /// Verifica se existe um arquivo `acp_config.json` salvo no disco.
  bool get hasSavedConfig => File(configFilePath).existsSync();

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

  /// Resolve o caminho absoluto completo de [executable] no sistema ou no `PATH` de forma 100% síncrona
  /// (sem invocar `where.exe` nem `cmd.exe`), evitando flash de janelas no Windows.
  static String? resolveExecutablePath(
    String executable, {
    Map<String, String>? environment,
  }) {
    final trimmed = executable.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed == 'builtin' || trimmed == 'byok-http') return trimmed;

    final directFile = File(trimmed);
    if (directFile.existsSync()) return directFile.path;

    final env = environment ?? Platform.environment;
    final pathRaw = env['PATH'] ?? env['Path'] ?? env['path'] ?? '';
    if (pathRaw.isEmpty) return null;

    final separator = Platform.isWindows ? ';' : ':';
    final directories = pathRaw
        .split(separator)
        .map((d) => d.trim())
        .where((d) => d.isNotEmpty);

    final candidates = <String>[trimmed];
    if (Platform.isWindows) {
      final lower = trimmed.toLowerCase();
      final pathExtRaw =
          env['PATHEXT'] ?? env['PathExt'] ?? '.EXE;.CMD;.BAT;.PS1';
      final exts = pathExtRaw
          .split(';')
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.startsWith('.'))
          .toList();
      for (final defaultExt in const ['.exe', '.cmd', '.bat', '.ps1']) {
        if (!exts.contains(defaultExt)) {
          exts.add(defaultExt);
        }
      }
      final hasKnownExt = exts.any((ext) => lower.endsWith(ext));
      if (!hasKnownExt) {
        for (final ext in exts) {
          candidates.add('$trimmed$ext');
        }
      }
    }

    for (final dir in directories) {
      for (final candidate in candidates) {
        final fullPath = '$dir${Platform.pathSeparator}$candidate';
        final file = File(fullPath);
        if (file.existsSync()) {
          return file.path;
        }
      }
    }

    return null;
  }

  /// Verifica de forma 100% síncrona se [executable] está disponível no sistema ou no `PATH`.
  static bool checkExecutableAvailable(
    String executable, {
    Map<String, String>? environment,
  }) {
    return resolveExecutablePath(executable, environment: environment) != null;
  }
}
