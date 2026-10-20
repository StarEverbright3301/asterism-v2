import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'ui/shell_scaffold.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AsterismApp());
}

/// Apelido para conformidade arquitetural com [AsterismApp].
typedef AsterismDesktopApp = AsterismApp;

/// Aplicativo desktop raiz do Asterism 2.0 com suporte a injeção de runtime.
class AsterismApp extends StatefulWidget {
  final GraphRepository? repository;
  final IpcServer? ipcServer;
  final IpcCommandDispatcher? dispatcher;
  final AcpAgentController? acpController;

  const AsterismApp({
    super.key,
    this.repository,
    this.ipcServer,
    this.dispatcher,
    this.acpController,
  });

  @override
  State<AsterismApp> createState() => _AsterismAppState();
}

class _AsterismAppState extends State<AsterismApp> {
  GraphRepository? _repository;
  IpcServer? _ipcServer;
  IpcCommandDispatcher? _dispatcher;
  AcpAgentController? _acpController;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository;
    _ipcServer = widget.ipcServer;
    _dispatcher = widget.dispatcher;
    _acpController = widget.acpController;
  }

  @override
  void dispose() {
    _acpController?.dispose();
    _ipcServer?.close();
    _repository?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
      home: ShellScaffold(
        repository: _repository,
        dispatcher: _dispatcher,
        acpController: _acpController,
      ),
    );
  }
}
