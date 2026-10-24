import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'ui/layout/workspace_selection_scope.dart';
import 'ui/shell_scaffold.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const AsterismApp(
      enableIpcServer: true,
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
  final bool enableIpcServer;
  final bool usePersistentStorage;

  const AsterismApp({
    super.key,
    this.repository,
    this.ipcServer,
    this.dispatcher,
    this.acpController,
    this.enableIpcServer = false,
    this.usePersistentStorage = false,
  });

  @override
  State<AsterismApp> createState() => _AsterismAppState();
}

class _AsterismAppState extends State<AsterismApp> {
  SqliteEngine? _ownedEngine;
  GraphRepository? _repository;
  IpcServer? _ipcServer;
  IpcCommandDispatcher? _dispatcher;
  AcpAgentController? _acpController;
  final WorkspaceSelectionController _selectionController =
      WorkspaceSelectionController();

  @override
  void initState() {
    super.initState();
    _initRuntimeSynchronously();
  }

  void _initRuntimeSynchronously() {
    _repository = widget.repository;
    _ipcServer = widget.ipcServer;
    _dispatcher = widget.dispatcher;
    _acpController = widget.acpController;

    if (_repository == null && _dispatcher == null && _acpController == null) {
      final engine = _createDefaultEngine();
      _ownedEngine = engine;
      final repo = SqliteGraphRepository(engine);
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
      _acpController = AcpAgentController(dispatcher: dispatcher);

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
      _acpController = AcpAgentController(dispatcher: _dispatcher!);
    }
  }

  SqliteEngine _createDefaultEngine() {
    if (widget.usePersistentStorage) {
      try {
        final home = Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.systemTemp.path;
        final dir = Directory('$home${Platform.pathSeparator}.asterism');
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
    _acpController?.dispose();
    _ipcServer?.close();
    _repository?.close();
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
      themeMode: ThemeMode.dark,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E5BFF),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F1115),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E5BFF),
          brightness: Brightness.dark,
          surface: const Color(0xFF14171D),
        ),
      ),
      home: WorkspaceSelectionScope(
        notifier: outerSelection ?? _selectionController,
        child: ShellScaffold(
          repository: _repository,
          dispatcher: _dispatcher,
          acpController: _acpController,
        ),
      ),
    );
  }
}
