import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/layout/layout_node_renderer.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VisualAnnotationOverlay & Telemetry Integration Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late VisualInspectorService inspector;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      inspector =
          VisualInspectorService(viewportWidth: 1000, viewportHeight: 600);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    testWidgets(
        '1. Módulos folha são envolvidos em RepaintBoundary e registram telemetria real no VisualInspectorService',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final layoutTree = {
        'id': 'main_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.4, // 400px | 600px
        'children': [
          {
            'id': 'panel_editor',
            'type': 'rich_buffer',
            'title': 'Editor',
          },
          {
            'id': 'panel_sandbox',
            'type': 'html_sandbox',
            'title': 'Sandbox',
          },
        ],
      };

      final view = ViewDefinition(
        id: 'view_telemetry_test',
        name: 'Telemetry View',
        layoutTreeJson: jsonEncode(layoutTree),
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertView(view);
      await repository.setActiveView('view_telemetry_test');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(
              repository: repository,
              visualInspector: inspector,
              showAnnotations: false,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Valida que os dois módulos folha estão envolvidos em RepaintBoundary dedicados
      expect(find.byKey(const Key('repaint_boundary_panel_editor')),
          findsOneWidget);
      expect(find.byKey(const Key('repaint_boundary_panel_sandbox')),
          findsOneWidget);

      // 2. Valida que as anotações visuais NÃO são renderizadas quando showAnnotations == false
      expect(
          find.byKey(const Key('annotation_badge_panel_editor')), findsNothing);
      expect(find.byKey(const Key('annotation_badge_panel_sandbox')),
          findsNothing);

      // 3. Valida que o VisualInspectorService recebeu a telemetria pós-frame com dimensões reais
      final registered = inspector.registeredPanels;
      expect(registered.containsKey('panel_editor'), isTrue);
      expect(registered.containsKey('panel_sandbox'), isTrue);

      final editorTelemetry = registered['panel_editor']!;
      expect(editorTelemetry.width, greaterThan(350.0));
      expect(editorTelemetry.height, greaterThan(500.0));
      expect(editorTelemetry.isSqueezed, isFalse);

      final sandboxTelemetry = registered['panel_sandbox']!;
      expect(sandboxTelemetry.width, greaterThan(500.0));
      expect(sandboxTelemetry.height, greaterThan(500.0));
      expect(sandboxTelemetry.isSqueezed, isFalse);
    });

    testWidgets(
        '2. Quando showAnnotations == true, renderiza bordas de destaque e badges visuais [#id | LxA]',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const layoutNode = LayoutNode(
        id: 'panel_squeezed_sidebar',
        type: 'property_inspector',
        title: 'Inspector',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 150, // < 180px -> forçado a espremido!
              height: 400,
              child: LayoutNodeRenderer(
                node: layoutNode,
                repository: repository,
                visualInspector: inspector,
                showAnnotations: true,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Valida que RepaintBoundary está presente
      expect(
        find.byKey(const Key('repaint_boundary_panel_squeezed_sidebar')),
        findsOneWidget,
      );

      // 2. Valida que o badge de anotação foi renderizado
      final badgeFinder =
          find.byKey(const Key('annotation_badge_panel_squeezed_sidebar'));
      expect(badgeFinder, findsOneWidget);

      // 3. Valida o texto formatado [#view_id | LxA]
      final textWidget = tester.widget<Text>(
        find.descendant(of: badgeFinder, matching: find.byType(Text)),
      );
      expect(textWidget.data, contains('[#panel_squeezed_sidebar | 150x400]'));

      // 4. Valida registro da telemetria com isSqueezed = true
      final telemetry = inspector.registeredPanels['panel_squeezed_sidebar'];
      expect(telemetry, isNotNull);
      expect(telemetry!.width, equals(150.0));
      expect(telemetry.isSqueezed, isTrue);
    });
  });
}
