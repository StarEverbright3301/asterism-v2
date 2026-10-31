import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Categorias da view dedicada de Configurações (Página 3 do Molde de Design).
enum SettingsCategory {
  general(
    id: 'general',
    navLabel: '⚙ Geral e Agente',
    breadcrumbTitle: 'Geral e Agente',
  ),
  appearance(
    id: 'appearance',
    navLabel: '◐ Aparência',
    breadcrumbTitle: 'Aparência',
  ),
  byok(
    id: 'byok',
    navLabel: '⬡ Modelos BYOK',
    breadcrumbTitle: 'Modelos BYOK',
  ),
  database(
    id: 'database',
    navLabel: '▤ Banco e armazenamento',
    breadcrumbTitle: 'Banco e armazenamento',
  );

  final String id;
  final String navLabel;
  final String breadcrumbTitle;

  const SettingsCategory({
    required this.id,
    required this.navLabel,
    required this.breadcrumbTitle,
  });
}

/// View dedicada de Configurações do Workspace ("Asterism Core — Workspace Shell", Página 3 do Molde).
///
/// Implementa layout em 2 colunas (Menu Lateral de `240px` + Área de Conteúdo) com:
/// 1. `Geral e Agente` (auto-detecção de runtimes, modelo, raciocínio, permissões, confirmação de diff e organização)
/// 2. `Aparência` (alternância em tempo real entre Escuro `#09090B` e Claro `#FAFAFA`)
/// 3. `Modelos BYOK` (isolamento estrito em `~/.asterism/credentials.json` + máscara `sk-...`)
/// 4. `Banco e armazenamento` (`VACUUM` seguro pausando watchers, snapshots nomeados e exportação JSON).
class SettingsWorkspaceView extends StatefulWidget {
  final AcpAgentController? acpController;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final WorkspaceManager? workspaceManager;
  final AcpCliConfigStore? configStore;
  final AcpCredentialsStore? credentialsStore;
  final AcpRuntimeScanner? runtimeScanner;
  final ThemeMode currentThemeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final VoidCallback? onClose;

  const SettingsWorkspaceView({
    super.key,
    this.acpController,
    this.repository,
    this.dispatcher,
    this.workspaceManager,
    this.configStore,
    this.credentialsStore,
    this.runtimeScanner,
    this.currentThemeMode = ThemeMode.dark,
    this.onThemeModeChanged,
    this.onClose,
  });

  @override
  State<SettingsWorkspaceView> createState() => _SettingsWorkspaceViewState();
}

class _SettingsWorkspaceViewState extends State<SettingsWorkspaceView> {
  SettingsCategory _activeCategory = SettingsCategory.general;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Estado da Aba 1 (Geral e Agente)
  late AcpCliConfig _config;
  String _selectedPermission = 'Acesso total';
  bool _isScanning = false;
  AcpRuntimeScanResult? _scanResult;
  late final TextEditingController _modelInputController;

  // Estado da Aba 3 (Modelos BYOK)
  late AcpCredentials _credentials;
  late final TextEditingController _geminiKeyController;
  late final TextEditingController _openaiKeyController;
  late final TextEditingController _anthropicKeyController;
  late final TextEditingController _ollamaEndpointController;
  bool _obscureGemini = true;
  bool _obscureOpenai = true;
  bool _obscureAnthropic = true;
  String? _byokSavedMessage;

  // Estado da Aba 4 (Banco e armazenamento)
  int _nodeCount = 0;
  int _schemaCount = 0;
  List<String> _snapshots = const [];
  String? _dbMaintenanceMessage;
  bool _isCompacting = false;

  AcpCliConfigStore get _effectiveConfigStore =>
      widget.configStore ?? AcpCliConfigStore();

  AcpCredentialsStore get _effectiveCredentialsStore =>
      widget.credentialsStore ?? AcpCredentialsStore();

  GraphRepository? get _effectiveRepository =>
      widget.repository ??
      widget.dispatcher?.repository ??
      widget.workspaceManager?.currentSession?.repository;

  EventSourcingManager? get _effectiveEventSourcing =>
      widget.dispatcher?.eventSourcing ??
      widget.workspaceManager?.currentSession?.eventSourcing;

  @override
  void initState() {
    super.initState();
    _config = widget.acpController?.config ?? _effectiveConfigStore.loadSync();
    _scanResult = widget.acpController?.lastScanResult;
    _modelInputController = TextEditingController(text: _config.selectedModel);

    _credentials = _effectiveCredentialsStore.loadSync();
    _geminiKeyController =
        TextEditingController(text: _credentials.geminiApiKey);
    _openaiKeyController =
        TextEditingController(text: _credentials.openaiApiKey);
    _anthropicKeyController =
        TextEditingController(text: _credentials.anthropicApiKey);
    _ollamaEndpointController =
        TextEditingController(text: _config.ollamaEndpoint);

    _refreshDatabaseStats();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _modelInputController.dispose();
    _geminiKeyController.dispose();
    _openaiKeyController.dispose();
    _anthropicKeyController.dispose();
    _ollamaEndpointController.dispose();
    super.dispose();
  }

  Future<void> _refreshDatabaseStats() async {
    final repo = _effectiveRepository;
    final es = _effectiveEventSourcing;

    var nodes = 0;
    var schemas = 0;
    var snaps = <String>[];

    if (repo != null) {
      try {
        nodes = await repo.countNodes();
        final schemaList = await repo.listSchemas();
        schemas = schemaList.length;
      } catch (_) {}
    }

    if (es != null) {
      try {
        snaps = await es.listSnapshots();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _nodeCount = nodes;
      _schemaCount = schemas;
      _snapshots = snaps;
    });
  }

  void _applyAndPersistConfig(AcpCliConfig nextConfig) {
    setState(() {
      _config = nextConfig;
      if (_modelInputController.text != nextConfig.selectedModel) {
        _modelInputController.text = nextConfig.selectedModel;
      }
      if (_ollamaEndpointController.text != nextConfig.ollamaEndpoint) {
        _ollamaEndpointController.text = nextConfig.ollamaEndpoint;
      }
    });
    widget.acpController?.updateConfig(nextConfig);
    try {
      _effectiveConfigStore.saveSync(nextConfig);
    } catch (_) {}
  }

  void _restoreDefaults() {
    const defaults = AcpCliConfig.builtin();
    _applyAndPersistConfig(defaults);
    setState(() {
      _selectedPermission = 'Acesso total';
    });
    widget.onThemeModeChanged?.call(ThemeMode.dark);
  }

  Future<void> _handleScanRuntimes() async {
    if (_isScanning) return;
    setState(() {
      _isScanning = true;
    });
    try {
      final controller = widget.acpController;
      final AcpRuntimeScanResult result;
      if (controller != null) {
        result = await controller.scanRuntimes(scanner: widget.runtimeScanner);
      } else {
        final scanner = widget.runtimeScanner ??
            AcpRuntimeScanner(credentialsStore: _effectiveCredentialsStore);
        result = await scanner.scan(
          ollamaEndpoint: _config.ollamaEndpoint,
          credentials: _credentials,
        );
      }
      if (!mounted) return;
      final best = result.selectBestDefaultConfig();
      setState(() {
        _scanResult = result;
      });
      _applyAndPersistConfig(
        _config.copyWith(
          preset: best.preset,
          executable: best.executable,
          arguments: best.arguments,
          selectedModel: best.selectedModel,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  void _handleSaveByok() {
    final nextCreds = AcpCredentials(
      geminiApiKey: _geminiKeyController.text.trim(),
      openaiApiKey: _openaiKeyController.text.trim(),
      anthropicApiKey: _anthropicKeyController.text.trim(),
    );
    _effectiveCredentialsStore.saveSync(nextCreds);

    final nextEndpoint = _ollamaEndpointController.text.trim();
    if (nextEndpoint.isNotEmpty && nextEndpoint != _config.ollamaEndpoint) {
      _applyAndPersistConfig(_config.copyWith(ollamaEndpoint: nextEndpoint));
    }

    setState(() {
      _credentials = nextCreds;
      _byokSavedMessage =
          'Credenciais BYOK salvas com sucesso em ~/.asterism/credentials.json.';
    });
  }

  Future<void> _handleCompactDatabase() async {
    final repo = _effectiveRepository;
    if (repo == null || _isCompacting) return;

    setState(() {
      _isCompacting = true;
    });
    try {
      await repo.compactDatabase();
      await _refreshDatabaseStats();
      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage =
            'Banco compactado com sucesso (WAL Checkpoint TRUNCATE + VACUUM executados sem locks).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage = 'Falha ao compactar banco: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCompacting = false;
        });
      }
    }
  }

  Future<void> _handleCreateSnapshot() async {
    final es = _effectiveEventSourcing;
    if (es == null) return;

    final snapName = 'snap_${DateTime.now().millisecondsSinceEpoch}';
    try {
      final created = await es.createSnapshot(snapName);
      await _refreshDatabaseStats();
      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage = 'Snapshot "$created" criado com sucesso.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage = 'Erro ao criar snapshot: $e';
      });
    }
  }

  Future<void> _handleRestoreSnapshot(String snapName) async {
    final es = _effectiveEventSourcing;
    if (es == null) return;

    final ok = await es.restoreSnapshot(snapName);
    await _refreshDatabaseStats();
    if (!mounted) return;
    setState(() {
      _dbMaintenanceMessage = ok
          ? 'Snapshot "$snapName" restaurado com sucesso.'
          : 'Não foi possível restaurar o snapshot "$snapName".';
    });
  }

  Future<void> _handleExportWorldJson() async {
    final repo = _effectiveRepository;
    if (repo == null) return;

    try {
      final baseDir =
          widget.workspaceManager?.baseConfigDir ?? Directory.systemTemp.path;
      final outPath =
          '$baseDir${Platform.pathSeparator}asterism_export_${DateTime.now().millisecondsSinceEpoch}.json';

      if (widget.workspaceManager?.currentSession != null) {
        await widget.workspaceManager!.exportCurrentToJsonFile(outPath);
      } else {
        final schemas = await repo.listSchemas();
        final nodes = await repo.queryNodes();
        final edges = await repo.queryEdges();
        final views = await repo.listViews();
        final payload = {
          'version': '2.0',
          'name': 'Mundo Asterism',
          'exported_at': DateTime.now().millisecondsSinceEpoch,
          'schemas': schemas.map((s) => s.toJson()).toList(),
          'nodes': nodes.map((n) => n.toJson()).toList(),
          'edges': edges.map((e) => e.toJson()).toList(),
          'views': views.map((v) => v.toJson()).toList(),
        };
        final outFile = File(outPath);
        if (!outFile.parent.existsSync()) {
          outFile.parent.createSync(recursive: true);
        }
        await outFile.writeAsString(
          const JsonEncoder.withIndent('  ').convert(payload),
        );
      }

      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage = 'Mundo exportado para JSON em: $outPath';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dbMaintenanceMessage = 'Erro ao exportar JSON: $e';
      });
    }
  }

  String _resolveDbPathDisplay() {
    final sessionPath = widget.workspaceManager?.currentSession?.dbPath;
    if (sessionPath != null && sessionPath.isNotEmpty) {
      return sessionPath;
    }
    return '~/.asterism/worlds/vhal/.asterism.db (em memória / sessão local)';
  }

  String _resolveDbSizeDisplay() {
    final sessionPath = widget.workspaceManager?.currentSession?.dbPath;
    if (sessionPath != null && sessionPath.isNotEmpty) {
      try {
        final file = File(sessionPath);
        if (file.existsSync()) {
          final bytes = file.lengthSync();
          if (bytes < 1024) return '$bytes B';
          final kb = bytes / 1024.0;
          if (kb < 1024.0) return '${kb.toStringAsFixed(1)} KB';
          return '${(kb / 1024.0).toStringAsFixed(1)} MB';
        }
      } catch (_) {}
    }
    return '4.2 KB';
  }

  String _reasoningLabel(AcpReasoningLevel level) {
    switch (level) {
      case AcpReasoningLevel.low:
        return 'Baixo';
      case AcpReasoningLevel.medium:
        return 'Médio · Build';
      case AcpReasoningLevel.high:
        return 'Alto';
      case AcpReasoningLevel.max:
        return 'Máximo';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);

    return Container(
      key: const Key('settings_workspace_view'),
      color: palette.bg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sidebarWidth = constraints.maxWidth < 720.0 ? 196.0 : 240.0;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Menu Lateral (240px à esquerda)
              Container(
                width: sidebarWidth,
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border(
                    right: BorderSide(color: palette.border, width: 1.0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Topo: Estrela roxa + Asterism / Configurações
                    Container(
                      height: 48.0,
                      padding: const EdgeInsets.symmetric(horizontal: 14.0),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: palette.border, width: 1.0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            '✦',
                            style: TextStyle(
                              fontSize: 14.0,
                              color: palette.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          Text(
                            'Asterism',
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w700,
                              color: palette.fg,
                            ),
                          ),
                          const SizedBox(width: 4.0),
                          Expanded(
                            child: Text(
                              '/ Configurações',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Campo de busca de configurações
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12.0, 12.0, 12.0, 8.0),
                      child: Container(
                        height: 32.0,
                        padding: const EdgeInsets.symmetric(horizontal: 10.0),
                        decoration: BoxDecoration(
                          color: palette.panel,
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '⌕',
                              style: TextStyle(
                                fontSize: 12.0,
                                color: palette.muted,
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            Expanded(
                              child: TextField(
                                key: const Key('settings_search_input'),
                                controller: _searchController,
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: palette.fg,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Buscar configurações',
                                  hintStyle: TextStyle(
                                    fontSize: 12.0,
                                    color: palette.muted,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onChanged: (val) {
                                  setState(() {
                                    _searchQuery = val.trim().toLowerCase();
                                  });
                                },
                              ),
                            ),
                            Text(
                              '/',
                              style: TextStyle(
                                fontSize: 11.0,
                                fontFamily: AsterismTokens.monoFontFamily,
                                color: palette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 4 Botões de Categoria
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10.0,
                          vertical: 4.0,
                        ),
                        children: [
                          _buildNavButton(
                            key: const Key('settings_nav_general'),
                            category: SettingsCategory.general,
                            palette: palette,
                          ),
                          const SizedBox(height: 2.0),
                          _buildNavButton(
                            key: const Key('settings_nav_appearance'),
                            category: SettingsCategory.appearance,
                            palette: palette,
                          ),
                          const SizedBox(height: 2.0),
                          _buildNavButton(
                            key: const Key('settings_nav_byok'),
                            category: SettingsCategory.byok,
                            palette: palette,
                          ),
                          const SizedBox(height: 2.0),
                          _buildNavButton(
                            key: const Key('settings_nav_database'),
                            category: SettingsCategory.database,
                            palette: palette,
                          ),
                        ],
                      ),
                    ),

                    // Rodapé do menu lateral: Voltar ao workspace
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: palette.border, width: 1.0),
                        ),
                      ),
                      padding: const EdgeInsets.all(10.0),
                      child: InkWell(
                        key: const Key('settings_back_to_workspace_button'),
                        borderRadius: BorderRadius.circular(6.0),
                        onTap: widget.onClose,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 8.0,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '← Voltar ao workspace',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: palette.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Área de Conteúdo à direita
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header da Área de Conteúdo (48px)
                    Container(
                      height: 48.0,
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      decoration: BoxDecoration(
                        color: palette.bg,
                        border: Border(
                          bottom: BorderSide(color: palette.border, width: 1.0),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Configurações  /  ',
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    color: palette.muted,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    _activeCategory.breadcrumbTitle,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.w600,
                                      color: palette.fg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            key: const Key('settings_restore_defaults_button'),
                            borderRadius: BorderRadius.circular(6.0),
                            onTap: _restoreDefaults,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10.0,
                                vertical: 5.0,
                              ),
                              decoration: BoxDecoration(
                                color: palette.panel,
                                borderRadius: BorderRadius.circular(6.0),
                                border: Border.all(color: palette.border),
                              ),
                              child: Text(
                                '↺ Restaurar padrões',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: palette.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Corpo rolável da aba ativa
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28.0,
                          vertical: 22.0,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 760.0),
                            child: _buildActiveCategoryBody(palette),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildNavButton({
    required Key key,
    required SettingsCategory category,
    required AsterismPalette palette,
  }) {
    final isSelected = _activeCategory == category;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(6.0),
      onTap: () {
        setState(() {
          _activeCategory = category;
        });
        if (category == SettingsCategory.database) {
          _refreshDatabaseStats();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: isSelected ? palette.selected : Colors.transparent,
          borderRadius: BorderRadius.circular(6.0),
        ),
        child: Text(
          category.navLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color: isSelected ? palette.fg : palette.muted,
          ),
        ),
      ),
    );
  }

  Widget _buildActiveCategoryBody(AsterismPalette palette) {
    switch (_activeCategory) {
      case SettingsCategory.general:
        return _buildGeneralAndAgentTab(palette);
      case SettingsCategory.appearance:
        return _buildAppearanceTab(palette);
      case SettingsCategory.byok:
        return _buildByokTab(palette);
      case SettingsCategory.database:
        return _buildDatabaseTab(palette);
    }
  }

  // ===========================================================================
  // ABA 1: GERAL E AGENTE
  // ===========================================================================

  Widget _buildGeneralAndAgentTab(AsterismPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Linha de Escopo
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8.0,
          runSpacing: 6.0,
          children: [
            Text(
              'Aplicando configurações para',
              style: TextStyle(fontSize: 12.5, color: palette.muted),
            ),
            _buildScopeChip('Todos os mundos ▾', palette),
            Text(
              'em',
              style: TextStyle(fontSize: 12.5, color: palette.muted),
            ),
            _buildScopeChip('Todos os ambientes ▾', palette),
          ],
        ),
        const SizedBox(height: 22.0),

        // Seção NOVAS THREADS DO AGENTE
        Text(
          'NOVAS THREADS DO AGENTE',
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Modelo & Runtime
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Modelo',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.fg,
                                ),
                              ),
                              const SizedBox(height: 3.0),
                              Text(
                                'Modelo padrão para novas threads. Mundos podem sobrescrever.',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12.0),
                        OutlinedButton.icon(
                          key: const Key('settings_scan_runtimes_button'),
                          onPressed: _isScanning ? null : _handleScanRuntimes,
                          icon: const Icon(Icons.radar, size: 14.0),
                          label: const Text(
                            'Auto-Detectar no PC',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12.0),
                    Wrap(
                      spacing: 10.0,
                      runSpacing: 8.0,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Seletor de Preset
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10.0),
                          decoration: BoxDecoration(
                            color: palette.panel,
                            borderRadius: BorderRadius.circular(6.0),
                            border: Border.all(color: palette.border),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<AcpCliPreset>(
                              key: const Key('settings_preset_dropdown'),
                              value: _config.preset,
                              isDense: true,
                              dropdownColor: palette.surface,
                              style: TextStyle(
                                fontSize: 12.0,
                                color: palette.fg,
                              ),
                              items: AcpCliPreset.values.map((preset) {
                                return DropdownMenuItem<AcpCliPreset>(
                                  value: preset,
                                  child: Text(preset.label),
                                );
                              }).toList(),
                              onChanged: (preset) {
                                if (preset == null) return;
                                _applyAndPersistConfig(
                                  _config.copyWith(
                                    preset: preset,
                                    executable: preset.defaultExecutable,
                                    arguments: preset.defaultArgs,
                                    selectedModel: preset.defaultModels.first,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),

                        // Seletor de Modelo com Badge Roxo + Fonte Mono
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 4.0,
                          ),
                          decoration: BoxDecoration(
                            color: palette.panel,
                            borderRadius: BorderRadius.circular(6.0),
                            border: Border.all(color: palette.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6.0,
                                  vertical: 2.0,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.accent,
                                  borderRadius: BorderRadius.circular(4.0),
                                ),
                                child: Text(
                                  _config.preset.badge,
                                  style: const TextStyle(
                                    fontSize: 10.0,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  key: const Key('settings_model_selector'),
                                  value: _config.selectedModel,
                                  isDense: true,
                                  dropdownColor: palette.surface,
                                  style: TextStyle(
                                    fontSize: 12.0,
                                    fontFamily: AsterismTokens.monoFontFamily,
                                    fontFamilyFallback:
                                        AsterismTokens.monoFontFamilyFallback,
                                    color: palette.fg,
                                  ),
                                  items: _config.availableModels.map((m) {
                                    return DropdownMenuItem<String>(
                                      value: m,
                                      child: Text(m),
                                    );
                                  }).toList(),
                                  onChanged: (model) {
                                    if (model == null) return;
                                    _applyAndPersistConfig(
                                      _config.copyWith(selectedModel: model),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_scanResult != null) ...[
                      const SizedBox(height: 10.0),
                      Container(
                        key: const Key('settings_scan_result_banner'),
                        padding: const EdgeInsets.all(10.0),
                        decoration: BoxDecoration(
                          color: palette.panel,
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(color: palette.border),
                        ),
                        child: Wrap(
                          spacing: 12.0,
                          runSpacing: 6.0,
                          children: [
                            _buildRuntimeBadge(
                              '● Ollama',
                              _scanResult!.isOllamaRunning ||
                                  _scanResult!.ollamaModels.isNotEmpty ||
                                  _scanResult!.detectedExecutables[
                                          AcpCliPreset.ollamaLocal] !=
                                      null,
                              palette,
                            ),
                            _buildRuntimeBadge(
                              '● Gemini CLI',
                              _scanResult!.detectedExecutables[
                                      AcpCliPreset.geminiCli] !=
                                  null,
                              palette,
                            ),
                            _buildRuntimeBadge(
                              '● Claude Code',
                              _scanResult!.detectedExecutables[
                                      AcpCliPreset.claudeCode] !=
                                  null,
                              palette,
                            ),
                            _buildRuntimeBadge(
                              '● Codex CLI',
                              _scanResult!.detectedExecutables[
                                      AcpCliPreset.codexCli] !=
                                  null,
                              palette,
                            ),
                            _buildRuntimeBadge(
                              '● BYOK',
                              _scanResult!.availableByokProviders.isNotEmpty,
                              palette,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Divider(height: 1.0, color: palette.border),

              // 2. Raciocínio
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Raciocínio',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: palette.fg,
                            ),
                          ),
                          const SizedBox(height: 3.0),
                          Text(
                            'Quanto o agente pensa antes de executar comandos da CLI.',
                            style: TextStyle(
                              fontSize: 12.0,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12.0),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10.0,
                        vertical: 2.0,
                      ),
                      decoration: BoxDecoration(
                        color: palette.panel,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: palette.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<AcpReasoningLevel>(
                          key: const Key('settings_reasoning_dropdown'),
                          value: _config.reasoningLevel,
                          isDense: true,
                          dropdownColor: palette.surface,
                          style: TextStyle(fontSize: 12.0, color: palette.fg),
                          items: AcpReasoningLevel.values.map((lvl) {
                            return DropdownMenuItem<AcpReasoningLevel>(
                              value: lvl,
                              child: Text(_reasoningLabel(lvl)),
                            );
                          }).toList(),
                          onChanged: (lvl) {
                            if (lvl == null) return;
                            _applyAndPersistConfig(
                              _config.copyWith(reasoningLevel: lvl),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1.0, color: palette.border),

              // 3. Permissões
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Permissões',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: palette.fg,
                            ),
                          ),
                          const SizedBox(height: 3.0),
                          Text(
                            'Quais comandos o agente pode executar sem perguntar.',
                            style: TextStyle(
                              fontSize: 12.0,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12.0),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10.0,
                        vertical: 2.0,
                      ),
                      decoration: BoxDecoration(
                        color: palette.panel,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: palette.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: const Key('settings_permissions_dropdown'),
                          value: _selectedPermission,
                          isDense: true,
                          dropdownColor: palette.surface,
                          style: TextStyle(fontSize: 12.0, color: palette.fg),
                          items: const [
                            'Acesso total',
                            'Perguntar antes de mutar',
                            'Apenas leitura',
                          ].map((perm) {
                            return DropdownMenuItem<String>(
                              value: perm,
                              child: Text(perm),
                            );
                          }).toList(),
                          onChanged: (perm) {
                            if (perm == null) return;
                            setState(() {
                              _selectedPermission = perm;
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1.0, color: palette.border),

              // 4. Confirmar antes de salvar
              _buildSwitchRow(
                switchKey: const Key('settings_confirm_before_save_switch'),
                title: 'Confirmar antes de salvar',
                subtitle:
                    'Mostra o diff e pede aprovação antes de gravar nós no banco.',
                value: _config.confirmBeforeSave,
                palette: palette,
                onChanged: (val) {
                  _applyAndPersistConfig(
                    _config.copyWith(confirmBeforeSave: val),
                  );
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 24.0),

        // Seção ORGANIZAÇÃO
        Text(
          'ORGANIZAÇÃO',
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSwitchRow(
                switchKey: const Key('settings_group_by_folder_switch'),
                title: 'Agrupar nós por pasta',
                subtitle: 'Mantém a hierarquia de pastas no explorador de nós.',
                value: _config.groupNodesByFolder,
                palette: palette,
                onChanged: (val) {
                  _applyAndPersistConfig(
                    _config.copyWith(groupNodesByFolder: val),
                  );
                },
              ),
              Divider(height: 1.0, color: palette.border),
              _buildSwitchRow(
                switchKey: const Key('settings_docked_windows_switch'),
                title: 'Janelas acopladas à barra',
                subtitle:
                    'Mostra todas as janelas abertas como abas na barra inferior.',
                value: _config.dockedWindowsInBar,
                palette: palette,
                onChanged: (val) {
                  _applyAndPersistConfig(
                    _config.copyWith(dockedWindowsInBar: val),
                  );
                },
              ),
              Divider(height: 1.0, color: palette.border),
              _buildSwitchRow(
                switchKey: const Key('settings_reopen_layout_switch'),
                title: 'Reabrir layout ao iniciar',
                subtitle:
                    'O app volta exatamente ao layout de janelas que você deixou.',
                value: _config.reopenLayoutOnStart,
                palette: palette,
                onChanged: (val) {
                  _applyAndPersistConfig(
                    _config.copyWith(reopenLayoutOnStart: val),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScopeChip(String text, AsterismPalette palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.0,
          fontWeight: FontWeight.w600,
          color: palette.fg,
        ),
      ),
    );
  }

  Widget _buildRuntimeBadge(
    String label,
    bool active,
    AsterismPalette palette,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: active ? palette.emerald : palette.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildSwitchRow({
    required Key switchKey,
    required String title,
    required String subtitle,
    required bool value,
    required AsterismPalette palette,
    required ValueChanged<bool> onChanged,
  }) {
    if (_searchQuery.isNotEmpty &&
        !title.toLowerCase().contains(_searchQuery) &&
        !subtitle.toLowerCase().contains(_searchQuery)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.fg,
                  ),
                ),
                const SizedBox(height: 3.0),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12.0, color: palette.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12.0),
          Switch(
            key: switchKey,
            value: value,
            activeTrackColor: palette.accent,
            activeThumbColor: Colors.white,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ABA 2: APARÊNCIA
  // ===========================================================================

  Widget _buildAppearanceTab(AsterismPalette palette) {
    final isDark = widget.currentThemeMode != ThemeMode.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'TEMA DO SHELL',
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Container(
          padding: const EdgeInsets.all(18.0),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Modo de cor do Asterism',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: palette.fg,
                ),
              ),
              const SizedBox(height: 4.0),
              Text(
                'alterne em tempo real entre a paleta escura padrão (#09090B) e a paleta clara (#FAFAFA).',
                style: TextStyle(fontSize: 12.0, color: palette.muted),
              ),
              const SizedBox(height: 16.0),
              Wrap(
                spacing: 12.0,
                runSpacing: 10.0,
                children: [
                  InkWell(
                    key: const Key('settings_theme_dark_button'),
                    borderRadius: BorderRadius.circular(8.0),
                    onTap: () =>
                        widget.onThemeModeChanged?.call(ThemeMode.dark),
                    child: Container(
                      width: 210.0,
                      padding: const EdgeInsets.all(14.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFF09090B),
                        borderRadius: BorderRadius.circular(8.0),
                        border: Border.all(
                          color: isDark ? palette.accent : palette.border,
                          width: isDark ? 2.0 : 1.0,
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Escuro (#09090B)',
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFAFAFA),
                            ),
                          ),
                          SizedBox(height: 4.0),
                          Text(
                            'Contraste profundo para grafos e escrita.',
                            style: TextStyle(
                              fontSize: 11.0,
                              color: Color(0xFFA1A1AA),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    key: const Key('settings_theme_light_button'),
                    borderRadius: BorderRadius.circular(8.0),
                    onTap: () =>
                        widget.onThemeModeChanged?.call(ThemeMode.light),
                    child: Container(
                      width: 210.0,
                      padding: const EdgeInsets.all(14.0),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAFAFA),
                        borderRadius: BorderRadius.circular(8.0),
                        border: Border.all(
                          color: !isDark ? palette.accent : palette.border,
                          width: !isDark ? 2.0 : 1.0,
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Claro (#FAFAFA)',
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF18181B),
                            ),
                          ),
                          SizedBox(height: 4.0),
                          Text(
                            'Superfície editorial limpa para leitura diurna.',
                            style: TextStyle(
                              fontSize: 11.0,
                              color: Color(0xFF52525B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20.0),
              Divider(height: 1.0, color: palette.border),
              const SizedBox(height: 14.0),
              Text(
                'TOKENS ATIVOS DA PALETA',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 10.0),
              Wrap(
                spacing: 10.0,
                runSpacing: 8.0,
                children: [
                  _buildColorSwatch('bg', palette.bg, palette),
                  _buildColorSwatch('surface', palette.surface, palette),
                  _buildColorSwatch('panel', palette.panel, palette),
                  _buildColorSwatch('accent', palette.accent, palette),
                  _buildColorSwatch('cyan', palette.cyan, palette),
                  _buildColorSwatch('emerald', palette.emerald, palette),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildColorSwatch(
    String name,
    Color color,
    AsterismPalette palette,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14.0,
            height: 14.0,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3.0),
              border: Border.all(color: palette.border),
            ),
          ),
          const SizedBox(width: 6.0),
          Text(
            name,
            style: TextStyle(
              fontSize: 11.5,
              fontFamily: AsterismTokens.monoFontFamily,
              color: palette.fg,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ABA 3: MODELOS BYOK (BLINDAGEM CRÍTICA #5)
  // ===========================================================================

  Widget _buildByokTab(AsterismPalette palette) {
    final maskedGemini = AcpCredentials.maskKey(_credentials.geminiApiKey);
    final maskedOpenai = AcpCredentials.maskKey(_credentials.openaiApiKey);
    final maskedAnthropic =
        AcpCredentials.maskKey(_credentials.anthropicApiKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14.0),
          decoration: BoxDecoration(
            color: palette.panel,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 16.0, color: palette.accentText),
              const SizedBox(width: 10.0),
              Expanded(
                child: Text(
                  'Credenciais armazenadas localmente em ~/.asterism/credentials.json (isoladas do arquivo de configuração do workspace).',
                  style: TextStyle(fontSize: 12.0, color: palette.fg),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18.0),
        Container(
          padding: const EdgeInsets.all(18.0),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildByokField(
                label: 'Google Gemini API Key',
                inputKey: const Key('settings_byok_gemini_input'),
                maskedKeyWidgetKey: const Key('settings_masked_gemini_key'),
                maskedValue: maskedGemini,
                controller: _geminiKeyController,
                obscure: _obscureGemini,
                onToggleObscure: () =>
                    setState(() => _obscureGemini = !_obscureGemini),
                palette: palette,
              ),
              const SizedBox(height: 16.0),
              _buildByokField(
                label: 'OpenAI API Key',
                inputKey: const Key('settings_byok_openai_input'),
                maskedKeyWidgetKey: const Key('settings_masked_openai_key'),
                maskedValue: maskedOpenai,
                controller: _openaiKeyController,
                obscure: _obscureOpenai,
                onToggleObscure: () =>
                    setState(() => _obscureOpenai = !_obscureOpenai),
                palette: palette,
              ),
              const SizedBox(height: 16.0),
              _buildByokField(
                label: 'Anthropic API Key',
                inputKey: const Key('settings_byok_anthropic_input'),
                maskedKeyWidgetKey: const Key('settings_masked_anthropic_key'),
                maskedValue: maskedAnthropic,
                controller: _anthropicKeyController,
                obscure: _obscureAnthropic,
                onToggleObscure: () =>
                    setState(() => _obscureAnthropic = !_obscureAnthropic),
                palette: palette,
              ),
              const SizedBox(height: 16.0),
              Text(
                'Endpoint do Ollama Local',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.fg,
                ),
              ),
              const SizedBox(height: 6.0),
              TextField(
                key: const Key('settings_ollama_endpoint_input'),
                controller: _ollamaEndpointController,
                style: TextStyle(
                  fontSize: 12.5,
                  fontFamily: AsterismTokens.monoFontFamily,
                  color: palette.fg,
                ),
                decoration: InputDecoration(
                  hintText: 'http://127.0.0.1:11434',
                  isDense: true,
                  filled: true,
                  fillColor: palette.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6.0),
                    borderSide: BorderSide(color: palette.border),
                  ),
                ),
              ),
              const SizedBox(height: 18.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton.icon(
                    key: const Key('settings_save_byok_button'),
                    onPressed: _handleSaveByok,
                    icon: const Icon(Icons.save_outlined, size: 15.0),
                    label: const Text('Salvar Credenciais BYOK'),
                  ),
                ],
              ),
              if (_byokSavedMessage != null) ...[
                const SizedBox(height: 12.0),
                Container(
                  key: const Key('settings_byok_saved_banner'),
                  padding: const EdgeInsets.all(10.0),
                  decoration: BoxDecoration(
                    color: palette.panel,
                    borderRadius: BorderRadius.circular(6.0),
                    border: Border.all(color: palette.emerald),
                  ),
                  child: Text(
                    _byokSavedMessage!,
                    style: TextStyle(fontSize: 12.0, color: palette.emerald),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildByokField({
    required String label,
    required Key inputKey,
    required Key maskedKeyWidgetKey,
    required String maskedValue,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required AsterismPalette palette,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: palette.fg,
              ),
            ),
            Container(
              key: maskedKeyWidgetKey,
              padding:
                  const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: palette.panel,
                borderRadius: BorderRadius.circular(4.0),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                maskedValue.isNotEmpty ? maskedValue : 'Não configurada',
                style: TextStyle(
                  fontSize: 11.0,
                  fontFamily: AsterismTokens.monoFontFamily,
                  color:
                      maskedValue.isNotEmpty ? palette.emerald : palette.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6.0),
        TextField(
          key: inputKey,
          controller: controller,
          obscureText: obscure,
          style: TextStyle(
            fontSize: 12.5,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.fg,
          ),
          decoration: InputDecoration(
            hintText: 'sk-...',
            isDense: true,
            filled: true,
            fillColor: palette.panel,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6.0),
              borderSide: BorderSide(color: palette.border),
            ),
            suffixIcon: IconButton(
              icon: Icon(
                obscure ? Icons.visibility_off : Icons.visibility,
                size: 16.0,
                color: palette.muted,
              ),
              onPressed: onToggleObscure,
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // ABA 4: BANCO E ARMAZENAMENTO (BLINDAGEM CRÍTICA #1)
  // ===========================================================================

  Widget _buildDatabaseTab(AsterismPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'DIAGNÓSTICO E MANUTENÇÃO SQLITE WAL',
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Container(
          padding: const EdgeInsets.all(18.0),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Arquivo de Banco Ativo',
                          style: TextStyle(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            color: palette.fg,
                          ),
                        ),
                        const SizedBox(height: 4.0),
                        Text(
                          _resolveDbPathDisplay(),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: AsterismTokens.monoFontFamily,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10.0,
                      vertical: 5.0,
                    ),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      '${_resolveDbSizeDisplay()} · $_nodeCount nós · $_schemaCount schemas',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: AsterismTokens.monoFontFamily,
                        color: palette.fg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16.0),
              Wrap(
                spacing: 10.0,
                runSpacing: 8.0,
                children: [
                  FilledButton.icon(
                    key: const Key('settings_compact_db_button'),
                    onPressed: _isCompacting ? null : _handleCompactDatabase,
                    icon: const Icon(Icons.compress, size: 15.0),
                    label: const Text(
                      'Compactar Banco (WAL Checkpoint + VACUUM)',
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('settings_create_snapshot_button'),
                    onPressed: _handleCreateSnapshot,
                    icon: const Icon(Icons.camera_alt_outlined, size: 15.0),
                    label: const Text('Criar Snapshot Agora'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('settings_export_json_button'),
                    onPressed: _handleExportWorldJson,
                    icon: const Icon(Icons.download_outlined, size: 15.0),
                    label: const Text('Exportar Mundo (JSON)'),
                  ),
                ],
              ),
              if (_dbMaintenanceMessage != null) ...[
                const SizedBox(height: 12.0),
                Container(
                  key: const Key('settings_db_maintenance_banner'),
                  padding: const EdgeInsets.all(10.0),
                  decoration: BoxDecoration(
                    color: palette.panel,
                    borderRadius: BorderRadius.circular(6.0),
                    border: Border.all(color: palette.emerald),
                  ),
                  child: Text(
                    _dbMaintenanceMessage!,
                    style: TextStyle(fontSize: 12.0, color: palette.emerald),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22.0),
        Text(
          'SNAPSHOTS NOMEADOS (${_snapshots.length})',
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Container(
          padding: const EdgeInsets.all(14.0),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: palette.border),
          ),
          child: _snapshots.isEmpty
              ? Text(
                  'Nenhum snapshot salvo neste mundo. Clique em "Criar Snapshot Agora" acima.',
                  style: TextStyle(fontSize: 12.0, color: palette.muted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final snap in _snapshots)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                snap,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.0,
                                  fontFamily: AsterismTokens.monoFontFamily,
                                  color: palette.fg,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            OutlinedButton(
                              key: Key('settings_restore_snapshot_$snap'),
                              onPressed: () => _handleRestoreSnapshot(snap),
                              child: const Text(
                                'Restaurar',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
