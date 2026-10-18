import 'package:flutter/material.dart';

import 'ui/shell_scaffold.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AsterismApp());
}

/// Aplicativo desktop raiz do Asterism 2.0.
class AsterismApp extends StatelessWidget {
  const AsterismApp({super.key});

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
      home: const ShellScaffold(),
    );
  }
}
