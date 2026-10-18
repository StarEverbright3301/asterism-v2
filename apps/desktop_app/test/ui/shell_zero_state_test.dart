import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/ui/chat_drawer.dart';
import 'package:desktop_app/ui/shell_scaffold.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Shell Zero-State Suite', () {
    testWidgets(
        'WorkspaceCanvas renders empty container cleanly without crashing',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(),
          ),
        ),
      );

      expect(find.byType(WorkspaceCanvas), findsOneWidget);
    });

    testWidgets('WorkspaceCanvas renders custom child when provided',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(
              child: Text('Custom Lens Content'),
            ),
          ),
        ),
      );

      expect(find.text('Custom Lens Content'), findsOneWidget);
    });

    testWidgets('ChatDrawer reflects collapsed state when isOpen is false',
        (tester) async {
      var toggled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatDrawer(
              isOpen: false,
              onToggle: () => toggled = true,
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('chat_drawer_toggle')), findsOneWidget);
      final drawerSize = tester.getSize(find.byType(ChatDrawer));
      expect(drawerSize.width, equals(48.0));

      await tester.tap(find.byKey(const Key('chat_drawer_toggle')));
      await tester.pump();

      expect(toggled, isTrue);
    });

    testWidgets('ChatDrawer reflects expanded state when isOpen is true',
        (tester) async {
      var toggled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatDrawer(
              isOpen: true,
              onToggle: () => toggled = true,
              content: const Text('Agent Message Feed'),
            ),
          ),
        ),
      );

      final drawerSize = tester.getSize(find.byType(ChatDrawer));
      expect(drawerSize.width, equals(360.0));
      expect(find.text('Agent Message Feed'), findsOneWidget);
      expect(find.byKey(const Key('chat_drawer_toggle')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chat_drawer_toggle')));
      await tester.pump();

      expect(toggled, isTrue);
    });

    testWidgets(
        'ShellScaffold integrates WorkspaceCanvas and toggles ChatDrawer',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ShellScaffold(initialDrawerOpen: false),
        ),
      );

      expect(find.byType(WorkspaceCanvas), findsOneWidget);
      expect(find.byType(ChatDrawer), findsOneWidget);

      // Initially closed
      var drawerSize = tester.getSize(find.byType(ChatDrawer));
      expect(drawerSize.width, equals(48.0));

      // Click toggle button to open
      await tester.tap(find.byKey(const Key('chat_drawer_toggle')));
      await tester.pumpAndSettle();

      drawerSize = tester.getSize(find.byType(ChatDrawer));
      expect(drawerSize.width, equals(360.0));

      // Click toggle button to close
      await tester.tap(find.byKey(const Key('chat_drawer_toggle')));
      await tester.pumpAndSettle();

      drawerSize = tester.getSize(find.byType(ChatDrawer));
      expect(drawerSize.width, equals(48.0));
    });

    testWidgets(
        'ShellScaffold renders correctly under both light and dark themes',
        (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: brightness,
              useMaterial3: true,
            ),
            home: const ShellScaffold(),
          ),
        );

        expect(find.byType(ShellScaffold), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'AsterismApp initializes and disposes cleanly with injected runtime and repository',
        (tester) async {
      final engine = SqliteEngine.inMemory();
      final repository = SqliteGraphRepository(engine);
      final eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);
      final tempDir = Directory.systemTemp.createTempSync('app_ipc_test_');

      final server = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: 0,
        runtimeDirectory: tempDir,
      );

      await tester.pumpWidget(
        AsterismDesktopApp(
          repository: repository,
          ipcServer: server,
        ),
      );

      expect(find.byType(AsterismApp), findsOneWidget);
      expect(find.byType(ShellScaffold), findsOneWidget);

      // Trigger unmount to verify clean disposal
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);

      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
