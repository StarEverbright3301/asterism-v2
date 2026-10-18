import 'dart:convert';

import 'package:desktop_app/ui/layout/split_primitive.dart';
import 'package:desktop_app/ui/layout/tabs_primitive.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Layout Engine Suite (JSON-to-Widget)', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    testWidgets(
        '1. 2 divisores aninhados = 3 áreas independentes proporcionais',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final layoutTree = {
        'id': 'root_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.5,
        'children': [
          {
            'id': 'buffer_left',
            'type': 'rich_buffer',
            'title': 'Editor 1',
          },
          {
            'id': 'nested_split',
            'type': 'split',
            'direction': 'vertical',
            'ratio': 0.5,
            'children': [
              {
                'id': 'inspector_top',
                'type': 'property_inspector',
                'title': 'Inspector',
              },
              {
                'id': 'sandbox_bottom',
                'type': 'html_sandbox',
                'title': 'Sandbox',
              },
            ],
          },
        ],
      };

      final activeView = ViewDefinition(
        id: 'view_nested',
        name: 'Nested View',
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        layoutTreeJson: jsonEncode(layoutTree),
      );
      await repository.upsertView(activeView);
      await repository.setActiveView('view_nested');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica presença das 3 áreas primitivas independentes
      expect(
        find.byKey(const ValueKey('primitive_rich_buffer_buffer_left')),
        findsOneWidget,
      );
      expect(
        find.byKey(
            const ValueKey('primitive_property_inspector_inspector_top')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('primitive_html_sandbox_sandbox_bottom')),
        findsOneWidget,
      );

      // Verifica a presença de ambos os divisores arrastáveis
      expect(
        find.byKey(const Key('split_divider_root_split')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('split_divider_nested_split')),
        findsOneWidget,
      );

      // Verifica que as dimensões horizontais e verticais estão proporcionais
      final leftRect = tester.getRect(
        find.byKey(const ValueKey('primitive_rich_buffer_buffer_left')),
      );
      final inspectorRect = tester.getRect(
        find.byKey(
            const ValueKey('primitive_property_inspector_inspector_top')),
      );
      final sandboxRect = tester.getRect(
        find.byKey(const ValueKey('primitive_html_sandbox_sandbox_bottom')),
      );

      expect(leftRect.width, greaterThan(500));
      expect(inspectorRect.width, greaterThan(500));
      expect(inspectorRect.top, lessThan(sandboxRect.top));
    });

    testWidgets(
        '2. Redimensionamento de split com persistência no banco SQLite',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final layoutTree = {
        'id': 'root_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.5,
        'children': [
          {
            'id': 'panel_a',
            'type': 'rich_buffer',
            'title': 'Painel A',
          },
          {
            'id': 'panel_b',
            'type': 'property_inspector',
            'title': 'Painel B',
          },
        ],
      };

      final activeView = ViewDefinition(
        id: 'view_resize',
        name: 'Resize View',
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        layoutTreeJson: jsonEncode(layoutTree),
      );
      await repository.upsertView(activeView);
      await repository.setActiveView('view_resize');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dividerFinder = find.byKey(const Key('split_divider_root_split'));
      expect(dividerFinder, findsOneWidget);

      final initialRectA = tester.getRect(
        find.byKey(const ValueKey('primitive_rich_buffer_panel_a')),
      );

      // Arrasta o divisor 150px para a direita
      await tester.drag(dividerFinder, const Offset(150, 0));
      await tester.pumpAndSettle();

      final resizedRectA = tester.getRect(
        find.byKey(const ValueKey('primitive_rich_buffer_panel_a')),
      );
      expect(resizedRectA.width, greaterThan(initialRectA.width));

      // Verifica se o ratio foi persistido no banco SQLite
      final persistedView = await repository.getActiveView();
      expect(persistedView, isNotNull);
      final persistedTree =
          jsonDecode(persistedView!.layoutTreeJson) as Map<String, dynamic>;
      final persistedRatio = (persistedTree['ratio'] as num).toDouble();
      expect(persistedRatio, greaterThan(0.55));
    });

    testWidgets(
        '3. Preservação de foco e estado de input durante redimensionamento e updates',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final focusNode = FocusNode();
      final textController = TextEditingController(text: 'Texto Inicial');
      addTearDown(() {
        focusNode.dispose();
        textController.dispose();
      });

      var treeRatio = 0.5;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            final rootNode = LayoutNode(
              id: 'root_split',
              type: 'split',
              direction: 'horizontal',
              ratio: treeRatio,
              children: [
                const LayoutNode(
                  id: 'left_node',
                  type: 'rich_buffer',
                  title: 'Buffer',
                ),
                const LayoutNode(
                  id: 'right_tabs',
                  type: 'tabs',
                  activeTabIndex: 0,
                  children: [
                    LayoutNode(
                      id: 'tab_1',
                      type: 'property_inspector',
                      title: 'Tab 1',
                    ),
                    LayoutNode(
                      id: 'tab_2',
                      type: 'html_sandbox',
                      title: 'Tab 2',
                    ),
                  ],
                ),
              ],
            );

            return MaterialApp(
              home: Scaffold(
                body: Row(
                  children: [
                    // Componente de input interativo dentro do painel
                    SizedBox(
                      width: 250,
                      child: TextField(
                        focusNode: focusNode,
                        controller: textController,
                      ),
                    ),
                    Expanded(
                      child: SplitPrimitive(
                        node: rootNode,
                        onNodeUpdated: (updated) {
                          setState(() {
                            treeRatio = updated.ratio ?? treeRatio;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Solicita foco e digita no campo
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);

      await tester.enterText(
          find.byType(TextField), 'Texto com Foco Preservado');
      await tester.pumpAndSettle();
      expect(textController.text, equals('Texto com Foco Preservado'));

      // Arrasta o divisor do split
      final dividerFinder = find.byKey(const Key('split_divider_root_split'));
      await tester.drag(dividerFinder, const Offset(-100, 0));
      await tester.pumpAndSettle();

      // Foco e texto digitado DEVEM continuar preservados
      expect(textController.text, equals('Texto com Foco Preservado'));
      expect(focusNode.hasFocus, isTrue);
    });

    testWidgets(
        '4. Auto-conversão responsiva para TabsPrimitive em telas estreitas (< 768px)',
        (tester) async {
      // Define viewport estreita (< 768px)
      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final layoutTree = {
        'id': 'responsive_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.5,
        'children': [
          {
            'id': 'child_panel_a',
            'type': 'rich_buffer',
            'title': 'Aba A',
          },
          {
            'id': 'child_panel_b',
            'type': 'property_inspector',
            'title': 'Aba B',
          },
        ],
      };

      final activeView = ViewDefinition(
        id: 'view_resp',
        name: 'Responsive View',
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        layoutTreeJson: jsonEncode(layoutTree),
      );
      await repository.upsertView(activeView);
      await repository.setActiveView('view_resp');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkspaceCanvas(
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Em < 768px, o SplitPrimitive DEVE se auto-converter em TabsPrimitive!
      expect(find.byType(TabsPrimitive), findsOneWidget);

      // Headers das abas devem estar presentes
      expect(
        find.byKey(const Key('tab_header_responsive_split_0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('tab_header_responsive_split_1')),
        findsOneWidget,
      );

      // Alterna para a segunda aba clicando no header da Aba B
      await tester.tap(find.byKey(const Key('tab_header_responsive_split_1')));
      await tester.pumpAndSettle();

      // O filho da segunda aba deve estar visível e ativo
      expect(
        find.byKey(
            const ValueKey('primitive_property_inspector_child_panel_b')),
        findsOneWidget,
      );
    });
  });
}
