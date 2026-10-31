import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'theme/asterism_tokens.dart';
import 'ui/layout/workspace_selection_scope.dart';
import 'ui/shell_scaffold.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const AsterismApp(
      enableIpcServer: true,
      usePersistentStorage: true,
      autoScanRuntimes: true,
    ),
  );
}

/// Apelido para conformidade arquitetural com [AsterismApp].
typedef AsterismDesktopApp = AsterismApp;

/// Aplicativo desktop raiz do Asterism 2.0 com suporte a injeção e auto-inicialização de runtime.
class AsterismApp extends StatefulWidget {
  final GraphRepository? repository;
  final IpcServer? ipcServer;
  final IpcCommandDispatcher? dispatcher;
  final AcpAgentController? acpController;
  final WorkspaceManager? workspaceManager;
  final AcpCliConfigStore? configStore;
  final AcpCredentialsStore? credentialsStore;
  final ThemeMode initialThemeMode;
  final bool enableIpcServer;
  final bool usePersistentStorage;
  final bool autoScanRuntimes;

  const AsterismApp({
    super.key,
    this.repository,
    this.ipcServer,
    this.dispatcher,
    this.acpController,
    this.workspaceManager,
    this.configStore,
    this.credentialsStore,
    this.initialThemeMode = ThemeMode.dark,
    this.enableIpcServer = false,
    this.usePersistentStorage = false,
    this.autoScanRuntimes = false,
  });

  @override
  State<AsterismApp> createState() => _AsterismAppState();
}

class _AsterismAppState extends State<AsterismApp> {
  SqliteEngine? _ownedEngine;
  GraphRepository? _ownedRepository;
  GraphRepository? _repository;
  IpcServer? _ipcServer;
  IpcCommandDispatcher? _dispatcher;
  AcpAgentController? _acpController;
  AcpAgentController? _ownedAcpController;
  WorkspaceManager? _workspaceManager;
  WorkspaceManager? _ownedWorkspaceManager;
  late ThemeMode _themeMode;
  final WorkspaceSelectionController _selectionController =
      WorkspaceSelectionController();

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
    _initRuntimeSynchronously();
    if (widget.autoScanRuntimes) {
      unawaited(_autoScanAndConfigureRuntimes());
    }
  }

  void _initRuntimeSynchronously() {
    _repository = widget.repository;
    _ipcServer = widget.ipcServer;
    _dispatcher = widget.dispatcher;
    _acpController = widget.acpController;
    _workspaceManager = widget.workspaceManager;

    if (_workspaceManager == null && widget.usePersistentStorage) {
      _ownedWorkspaceManager = WorkspaceManager();
      _workspaceManager = _ownedWorkspaceManager;
    }

    final currentSession = _workspaceManager?.currentSession;
    if (_repository == null && currentSession != null) {
      _repository = currentSession.repository;
      _dispatcher ??= currentSession.dispatcher;
    }

    if (_repository == null && _dispatcher == null && _acpController == null) {
      final engine = _createDefaultEngine();
      _ownedEngine = engine;
      final repo = SqliteGraphRepository(engine);
      _ownedRepository = repo;
      final eventSourcing =
          EventSourcingManager(engine: engine, repository: repo);
      final visualInspector = VisualInspectorService();
      final dispatcher = IpcCommandDispatcher(
        repository: repo,
        eventSourcing: eventSourcing,
        visualInspector: visualInspector,
      );

      _repository = repo;
      _dispatcher = dispatcher;
      final store = widget.configStore ?? AcpCliConfigStore();
      final initialConfig = widget.usePersistentStorage
          ? store.loadSync()
          : const AcpCliConfig.builtin();
      final controller = AcpAgentController(
        dispatcher: dispatcher,
        config: initialConfig,
        credentialsStore: widget.credentialsStore,
      );
      _ownedAcpController = controller;
      _acpController = controller;

      if (widget.enableIpcServer && _ipcServer == null) {
        unawaited(_startBackgroundIpcServer(repo, eventSourcing));
      }
      return;
    }

    if (_dispatcher == null && _repository is SqliteGraphRepository) {
      final sqliteRepo = _repository as SqliteGraphRepository;
      final eventSourcing = EventSourcingManager(
        engine: sqliteRepo.engine,
        repository: sqliteRepo,
      );
      _dispatcher = IpcCommandDispatcher(
        repository: sqliteRepo,
        eventSourcing: eventSourcing,
      );
    }

    if (_acpController == null && _dispatcher != null) {
      final controller = AcpAgentController(
        dispatcher: _dispatcher!,
        credentialsStore: widget.credentialsStore,
      );
      _ownedAcpController = controller;
      _acpController = controller;
    }
  }

  Future<void> _autoScanAndConfigureRuntimes() async {
    final controller = _acpController;
    if (controller == null) return;
    try {
      final scan = await controller.scanRuntimes();
      if (!mounted) return;
      final store = widget.configStore ?? AcpCliConfigStore();
      if (!store.hasSavedConfig) {
        final best = scan.selectBestDefaultConfig(
          existingConfig: controller.config,
        );
        controller.updateConfig(best);
      }
    } catch (_) {}
  }

  void _handleWorkspaceSessionChanged(ActiveWorkspaceSession session) {
    final previousOwnedRepo = _ownedRepository;
    final previousOwnedEngine = _ownedEngine;
    final previousOwnedController = _ownedAcpController;
    final preservedConfig =
        _acpController?.config ?? const AcpCliConfig.builtin();

    _ownedRepository = null;
    _ownedEngine = null;

    final nextController = AcpAgentController(
      dispatcher: session.dispatcher,
      config: preservedConfig,
      credentialsStore: widget.credentialsStore,
    );
    _ownedAcpController = nextController;

    setState(() {
      _repository = session.repository;
      _dispatcher = session.dispatcher;
      _acpController = nextController;
    });

    previousOwnedController?.dispose();
    previousOwnedRepo?.close();
    previousOwnedEngine?.close();

    if (widget.enableIpcServer) {
      final oldServer = _ipcServer;
      _ipcServer = null;
      if (oldServer != null) {
        unawaited(oldServer.close());
      }
      unawaited(
        _startBackgroundIpcServer(session.repository, session.eventSourcing),
      );
    }
  }

  void _handleThemeModeChanged(ThemeMode nextMode) {
    if (_themeMode == nextMode) return;
    setState(() {
      _themeMode = nextMode;
    });
  }

  SqliteEngine _createDefaultEngine() {
    if (widget.usePersistentStorage) {
      try {
        final dirPath = AsterismPaths.resolveConfigDir();
        final dir = Directory(dirPath);
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        return SqliteEngine.openFile(
          '${dir.path}${Platform.pathSeparator}workspace.db',
        );
      } catch (_) {
        return SqliteEngine.inMemory();
      }
    }
    return SqliteEngine.inMemory();
  }

  Future<void> _startBackgroundIpcServer(
    GraphRepository repo,
    EventSourcingManager eventSourcing,
  ) async {
    try {
      final server = await IpcServer.bind(
        repository: repo,
        eventSourcing: eventSourcing,
      );
      if (mounted) {
        _ipcServer = server;
      } else {
        await server.close();
      }
    } catch (_) {
      // Em ambientes restritos ou portas ocupadas, prossegue com runtime in-process
    }
  }

  @override
  void dispose() {
    if (_ownedAcpController != null) {
      _ownedAcpController?.dispose();
    } else {
      _acpController?.dispose();
    }
    _ipcServer?.close();
    if (_ownedWorkspaceManager != null) {
      unawaited(_ownedWorkspaceManager!.dispose());
    }
    if (_ownedRepository != null) {
      _ownedRepository?.close();
    } else if (_workspaceManager?.currentSession == null) {
      _repository?.close();
    }
    _ownedEngine?.close();
    _selectionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outerSelection = WorkspaceSelectionScope.maybeOf(context);

    return MaterialApp(
      title: 'Asterism',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: AsterismTokens.buildTheme(Brightness.light),
      darkTheme: AsterismTokens.buildTheme(Brightness.dark),
      home: WorkspaceSelectionScope(
        notifier: outerSelection ?? _selectionController,
        child: ShellScaffold(
          repository: _repository,
          dispatcher: _dispatcher,
          acpController: _acpController,
          workspaceManager: _workspaceManager,
          configStore: widget.configStore,
          credentialsStore: widget.credentialsStore,
          currentThemeMode: _themeMode,
          onThemeModeChanged: _handleThemeModeChanged,
          onWorkspaceSessionChanged: _handleWorkspaceSessionChanged,
        ),
      ),
    );
  }
}
