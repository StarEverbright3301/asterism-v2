import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Tela inicial "Welcome Hub" (Página 2 do Molde de Design: "Bem-vindo de volta").
///
/// Apresenta as 3 ações rápidas de criação/abertura/importação de workspace,
/// a lista reativa de mundos recentes (`RECENTES`) e a grade 2x2 de
/// `STARTER PRESETS` com criação real de `.asterism.db` e hot-swap imediato.
class WelcomeHubView extends StatefulWidget {
  final WorkspaceManager? workspaceManager;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final ValueChanged<ActiveWorkspaceSession>? onSessionActivated;

  const WelcomeHubView({
    super.key,
    this.workspaceManager,
    this.repository,
    this.dispatcher,
    this.onSessionActivated,
  });

  @override
  State<WelcomeHubView> createState() => _WelcomeHubViewState();
}

class _WelcomeHubViewState extends State<WelcomeHubView> {
  WorkspaceManager? _lazyFallbackManager;
  StreamSubscription<ActiveWorkspaceSession?>? _sessionSub;
  List<RecentWorkspaceEntry> _recentEntries = const [];
  bool _isBusy = false;
  String? _errorMessage;

  WorkspaceManager? get _activeManager =>
      widget.workspaceManager ?? _lazyFallbackManager;

  WorkspaceManager _ensureManager() {
    if (widget.workspaceManager != null) {
      return widget.workspaceManager!;
    }
    _lazyFallbackManager ??= WorkspaceManager(
      baseConfigDir:
          '${Directory.systemTemp.path}${Platform.pathSeparator}asterism_fallback_hub',
    );
    return _lazyFallbackManager!;
  }

  @override
  void initState() {
    super.initState();
    _bindManager(widget.workspaceManager);
  }

  @override
  void didUpdateWidget(covariant WelcomeHubView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceManager != widget.workspaceManager) {
      _sessionSub?.cancel();
      _bindManager(widget.workspaceManager);
    }
  }

  void _bindManager(WorkspaceManager? manager) {
    if (manager == null) {
      _recentEntries = const [];
      return;
    }
    _refreshRecents(manager);
    _sessionSub = manager.onSessionChanged.listen((_) {
      if (!mounted) return;
      setState(() {
        _refreshRecents(manager);
      });
    });
  }

  void _refreshRecents(WorkspaceManager manager) {
    _recentEntries = manager.listRecentWorkspaces();
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _lazyFallbackManager?.dispose();
    super.dispose();
  }

  Future<void> _runWorkspaceAction(
    Future<ActiveWorkspaceSession> Function(WorkspaceManager manager) action,
  ) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      final manager = _ensureManager();
      final session = await action(manager);
      if (!mounted) return;
      setState(() {
        _refreshRecents(manager);
      });
      widget.onSessionActivated?.call(session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _handleNewBlankWorldTap() async {
    final confirmedName = await showDialog<String>(
      context: context,
      builder: (_) => const _NewBlankWorldDialog(),
    );

    if (confirmedName == null) return;
    await _runWorkspaceAction(
      (manager) => manager.createBlankWorld(confirmedName),
    );
  }

  Future<void> _handleOpenLocalWorkspaceTap() async {
    final manager = _activeManager;
    final discoveredDbs = <String>[];
    if (manager != null) {
      final worldsDir = Directory(manager.worldsRootDir);
      if (worldsDir.existsSync()) {
        try {
          for (final entity
              in worldsDir.listSync(recursive: true, followLinks: false)) {
            if (entity is File && entity.path.endsWith('.db')) {
              discoveredDbs.add(entity.path);
            }
          }
        } catch (_) {}
      }
    }

    final selectedPath = await showDialog<String>(
      context: context,
      builder: (_) => _OpenLocalWorkspaceDialog(discoveredDbs: discoveredDbs),
    );

    if (selectedPath == null || selectedPath.isEmpty) return;
    await _runWorkspaceAction(
      (mgr) => mgr.openWorkspace(selectedPath),
    );
  }

  Future<void> _handleImportJsonTap() async {
    final selectedJsonPath = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportJsonDialog(),
    );

    if (selectedJsonPath == null || selectedJsonPath.isEmpty) return;
    await _runWorkspaceAction(
      (mgr) => mgr.importFromJsonFile(selectedJsonPath),
    );
  }

  void _openFolderInExplorer(String dbPath) {
    try {
      final parentDir = File(dbPath).parent.path;
      if (Platform.isWindows) {
        Process.run('explorer.exe', [parentDir], runInShell: false);
      } else if (Platform.isMacOS) {
        Process.run('open', [parentDir], runInShell: false);
      } else if (Platform.isLinux) {
        Process.run('xdg-open', [parentDir], runInShell: false);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);

    return Container(
      key: const Key('welcome_hub_view'),
      color: palette.bg,
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        key: const Key('welcome_hub_scroll_view'),
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920.0),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 520.0;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeader(palette),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 10.0),
                      Container(
                        key: const Key('welcome_error_banner'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12.0,
                          vertical: 8.0,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(
                            color: Colors.redAccent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            fontSize: 12.0,
                            color: palette.fg,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16.0),
                    _buildQuickActionsRow(palette),
                    const SizedBox(height: 20.0),
                    if (isCompact) ...[
                      _buildRecentsColumn(palette),
                      const SizedBox(height: 20.0),
                      _buildStarterPresetsColumn(palette),
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 13,
                            child: _buildRecentsColumn(palette),
                          ),
                          const SizedBox(width: 20.0),
                          Expanded(
                            flex: 10,
                            child: _buildStarterPresetsColumn(palette),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AsterismPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Bem-vindo de volta',
          style: TextStyle(
            fontSize: 26.0,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: palette.fg,
          ),
        ),
        const SizedBox(height: 4.0),
        Text(
          'Abra um mundo recente, comece do zero ou importe um workspace existente.',
          style: TextStyle(
            fontSize: 14.0,
            color: palette.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionsRow(AsterismPalette palette) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _QuickActionCard(
            cardKey: const Key('welcome_new_blank_world_button'),
            iconGlyph: '＋',
            title: 'Novo mundo em branco',
            subtitle: 'O agente monta o schema com você',
            backgroundColor: palette.accent,
            borderColor: palette.accent,
            iconBgColor: Colors.white.withValues(alpha: 0.18),
            iconColor: Colors.white,
            titleColor: Colors.white,
            subtitleColor: Colors.white.withValues(alpha: 0.85),
            onTap: _handleNewBlankWorldTap,
          ),
        ),
        const SizedBox(width: 12.0),
        Expanded(
          child: _QuickActionCard(
            cardKey: const Key('welcome_open_local_workspace_button'),
            iconGlyph: '▤',
            title: 'Abrir workspace local',
            subtitle: 'Escolher uma pasta com .asterism.db',
            backgroundColor: palette.surface,
            borderColor: palette.border,
            iconBgColor: palette.selected,
            iconColor: palette.fg,
            titleColor: palette.fg,
            subtitleColor: palette.muted,
            onTap: _handleOpenLocalWorkspaceTap,
          ),
        ),
        const SizedBox(width: 12.0),
        Expanded(
          child: _QuickActionCard(
            cardKey: const Key('welcome_import_json_button'),
            iconGlyph: '⇩',
            title: 'Clonar ou importar JSON',
            subtitle: 'Traz um mundo exportado de outro lugar',
            backgroundColor: palette.surface,
            borderColor: palette.border,
            iconBgColor: palette.selected,
            iconColor: palette.fg,
            titleColor: palette.fg,
            subtitleColor: palette.muted,
            onTap: _handleImportJsonTap,
          ),
        ),
      ],
    );
  }

  Widget _buildRecentsColumn(AsterismPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'RECENTES',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: palette.muted,
                ),
              ),
            ),
            Flexible(
              child: Text(
                'Último acesso ▾',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.0,
                  color: palette.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8.0),
        if (_recentEntries.isEmpty)
          Container(
            key: const Key('welcome_recents_empty_state'),
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              'Nenhum mundo recente encontrado. Escolha um Starter Preset ao lado ou crie um mundo em branco.',
              style: TextStyle(
                fontSize: 12.0,
                color: palette.muted,
              ),
            ),
          )
        else
          Column(
            mainAxisSize: MainAxisSize.min,
            children: _recentEntries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Material(
                  color: palette.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.0),
                    side: BorderSide(color: palette.border),
                  ),
                  child: InkWell(
                    key: Key('welcome_recent_item_${entry.name}'),
                    borderRadius: BorderRadius.circular(8.0),
                    onTap: () => _runWorkspaceAction(
                      (mgr) => mgr.openWorkspace(
                        entry.dbPath,
                        name: entry.name,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 10.0,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28.0,
                            height: 28.0,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: palette.selected,
                              borderRadius: BorderRadius.circular(6.0),
                            ),
                            child: Text(
                              '◆',
                              style: TextStyle(
                                fontSize: 13.0,
                                color: palette.accentText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10.0),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  entry.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w500,
                                    color: palette.fg,
                                  ),
                                ),
                                const SizedBox(height: 2.0),
                                Text(
                                  entry.dbPath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.0,
                                    fontFamily: AsterismTokens.monoFontFamily,
                                    fontFamilyFallback:
                                        AsterismTokens.monoFontFamilyFallback,
                                    color: palette.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          Text(
                            '${entry.nodeCount} nós',
                            style: TextStyle(
                              fontSize: 11.0,
                              fontFamily: AsterismTokens.monoFontFamily,
                              fontFamilyFallback:
                                  AsterismTokens.monoFontFamilyFallback,
                              color: palette.muted,
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          Text(
                            entry.relativeTimeLabel,
                            style: TextStyle(
                              fontSize: 11.0,
                              color: palette.muted,
                            ),
                          ),
                          const SizedBox(width: 4.0),
                          IconButton(
                            key:
                                Key('welcome_recent_open_folder_${entry.name}'),
                            onPressed: () =>
                                _openFolderInExplorer(entry.dbPath),
                            tooltip: 'Abrir pasta no Explorer',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24.0,
                              minHeight: 24.0,
                            ),
                            icon: Text(
                              '⧉',
                              style: TextStyle(
                                fontSize: 13.0,
                                color: palette.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildStarterPresetsColumn(AsterismPalette palette) {
    const presets = StarterPresetType.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'STARTER PRESETS',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PresetCard(
                preset: presets[0],
                palette: palette,
                onTap: () => _runWorkspaceAction(
                  (mgr) => mgr.createFromPreset(presets[0]),
                ),
              ),
            ),
            const SizedBox(width: 10.0),
            Expanded(
              child: _PresetCard(
                preset: presets[1],
                palette: palette,
                onTap: () => _runWorkspaceAction(
                  (mgr) => mgr.createFromPreset(presets[1]),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10.0),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PresetCard(
                preset: presets[2],
                palette: palette,
                onTap: () => _runWorkspaceAction(
                  (mgr) => mgr.createFromPreset(presets[2]),
                ),
              ),
            ),
            const SizedBox(width: 10.0),
            Expanded(
              child: _PresetCard(
                preset: presets[3],
                palette: palette,
                onTap: () => _runWorkspaceAction(
                  (mgr) => mgr.createFromPreset(presets[3]),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final Key cardKey;
  final String iconGlyph;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconBgColor;
  final Color iconColor;
  final Color titleColor;
  final Color subtitleColor;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.cardKey,
    required this.iconGlyph,
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconBgColor,
    required this.iconColor,
    required this.titleColor,
    required this.subtitleColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      child: InkWell(
        key: cardKey,
        borderRadius: BorderRadius.circular(10.0),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 26.0,
                height: 26.0,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(6.0),
                ),
                child: Text(
                  iconGlyph,
                  style: TextStyle(
                    fontSize: 14.0,
                    fontWeight: FontWeight.w600,
                    color: iconColor,
                  ),
                ),
              ),
              const SizedBox(height: 8.0),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2.0),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.0,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  final StarterPresetType preset;
  final AsterismPalette palette;
  final VoidCallback onTap;

  const _PresetCard({
    required this.preset,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8.0),
        side: BorderSide(color: palette.border, width: 1.0),
      ),
      child: InkWell(
        key: Key('welcome_preset_${preset.id}'),
        borderRadius: BorderRadius.circular(8.0),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                preset.iconGlyph,
                style: TextStyle(
                  fontSize: 15.0,
                  color: palette.accentText,
                ),
              ),
              const SizedBox(height: 4.0),
              Text(
                preset.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: palette.fg,
                ),
              ),
              const SizedBox(height: 2.0),
              Text(
                preset.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.0,
                  color: palette.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewBlankWorldDialog extends StatefulWidget {
  const _NewBlankWorldDialog();

  @override
  State<_NewBlankWorldDialog> createState() => _NewBlankWorldDialogState();
}

class _NewBlankWorldDialogState extends State<_NewBlankWorldDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Novo Mundo');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    return AlertDialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      title: Text(
        'Novo mundo em branco',
        style: TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.w600,
          color: palette.fg,
        ),
      ),
      content: SizedBox(
        width: 360.0,
        child: TextField(
          key: const Key('welcome_world_name_input'),
          controller: _nameController,
          autofocus: true,
          style: TextStyle(fontSize: 13.0, color: palette.fg),
          decoration: InputDecoration(
            labelText: 'Nome do mundo',
            hintText: 'Ex: Crônicas de Aethel',
            isDense: true,
            border: const OutlineInputBorder(),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: palette.border),
            ),
          ),
          onSubmitted: (val) => Navigator.of(context).pop(val),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: palette.muted)),
        ),
        FilledButton(
          key: const Key('welcome_confirm_create_button'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(_nameController.text),
          child: const Text('Criar'),
        ),
      ],
    );
  }
}

class _OpenLocalWorkspaceDialog extends StatefulWidget {
  final List<String> discoveredDbs;

  const _OpenLocalWorkspaceDialog({required this.discoveredDbs});

  @override
  State<_OpenLocalWorkspaceDialog> createState() =>
      _OpenLocalWorkspaceDialogState();
}

class _OpenLocalWorkspaceDialogState extends State<_OpenLocalWorkspaceDialog> {
  late final TextEditingController _pathController;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController(
      text: widget.discoveredDbs.isNotEmpty ? widget.discoveredDbs.first : '',
    );
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    return AlertDialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      title: Text(
        'Abrir workspace local',
        style: TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.w600,
          color: palette.fg,
        ),
      ),
      content: SizedBox(
        width: 420.0,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('welcome_open_db_path_input'),
              controller: _pathController,
              style: TextStyle(
                fontSize: 12.0,
                fontFamily: AsterismTokens.monoFontFamily,
                color: palette.fg,
              ),
              decoration: InputDecoration(
                labelText: 'Caminho do arquivo .asterism.db',
                hintText: '/caminho/para/.asterism.db',
                isDense: true,
                border: const OutlineInputBorder(),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: palette.border),
                ),
              ),
            ),
            if (widget.discoveredDbs.isNotEmpty) ...[
              const SizedBox(height: 12.0),
              Text(
                'Mundos encontrados em worlds/:',
                style: TextStyle(
                  fontSize: 11.0,
                  color: palette.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6.0),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 140.0),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.discoveredDbs.length,
                  itemBuilder: (_, idx) {
                    final dbPath = widget.discoveredDbs[idx];
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _pathController.text = dbPath;
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4.0,
                          horizontal: 6.0,
                        ),
                        child: Text(
                          dbPath,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.0,
                            fontFamily: AsterismTokens.monoFontFamily,
                            color: palette.accentText,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: palette.muted)),
        ),
        FilledButton(
          key: const Key('welcome_confirm_open_db_button'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            foregroundColor: Colors.white,
          ),
          onPressed: () =>
              Navigator.of(context).pop(_pathController.text.trim()),
          child: const Text('Abrir'),
        ),
      ],
    );
  }
}

class _ImportJsonDialog extends StatefulWidget {
  const _ImportJsonDialog();

  @override
  State<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends State<_ImportJsonDialog> {
  late final TextEditingController _pathController;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController();
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    return AlertDialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      title: Text(
        'Clonar ou importar JSON',
        style: TextStyle(
          fontSize: 16.0,
          fontWeight: FontWeight.w600,
          color: palette.fg,
        ),
      ),
      content: SizedBox(
        width: 400.0,
        child: TextField(
          key: const Key('welcome_import_json_path_input'),
          controller: _pathController,
          style: TextStyle(
            fontSize: 12.0,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.fg,
          ),
          decoration: InputDecoration(
            labelText: 'Caminho do arquivo .json ou .asterism.db',
            hintText: '/caminho/para/mundo_exportado.json',
            isDense: true,
            border: const OutlineInputBorder(),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: palette.border),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancelar', style: TextStyle(color: palette.muted)),
        ),
        FilledButton(
          key: const Key('welcome_confirm_import_json_button'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            foregroundColor: Colors.white,
          ),
          onPressed: () =>
              Navigator.of(context).pop(_pathController.text.trim()),
          child: const Text('Importar'),
        ),
      ],
    );
  }
}
