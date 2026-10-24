import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/spatial_canvas_primitive.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpatialCanvasPrimitive Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcCommandDispatcher dispatcher;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing = EventSourcingManager(
        engine: engine,
        repository: repository,
      );
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
      );
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    Future<void> seedWorldMapViaCli() async {
      // Schema para pontos de interesse
      final schemaRes = await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_schema_poi',
          domain: 'schema',
          action: 'upsert',
          payload: {
            'id': 'poi_schema',
            'label': 'Ponto de Interesse',
            'fields': {
              'region': {
                'name': 'region',
                'type': 'string',
                'required': true,
              },
              'danger_level': {
                'name': 'danger_level',
                'type': 'number',
              },
            },
          },
        ),
      );
      expect(schemaRes.ok, isTrue);

      // Mapa principal (Continente)
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_map_continent',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'map_continent',
            'label': 'Continente de Eldoria',
            'data': {
              'svg_path': 'M 40 60 L 740 80 L 700 520 L 80 500 Z',
            },
          },
        ),
      );

      // Ponto de interesse simples (sem sub-mapa)
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_poi_tower',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'poi_tower',
            'schema_id': 'poi_schema',
            'label': 'Torre de Vigia',
            'data': {
              'region': 'Costa Norte',
              'danger_level': 3,
            },
          },
        ),
      );

      // Sub-mapa (Masmorra) e entrada da masmorra
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_map_dungeon',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'map_dungeon',
            'label': 'Cripta Subterrânea',
            'data': {
              'svg_path': 'M 100 100 H 700 V 500 H 100 Z',
            },
          },
        ),
      );

      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_poi_dungeon_gate',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'poi_dungeon_gate',
            'schema_id': 'poi_schema',
            'label': 'Portão da Cripta',
            'data': {
              'region': 'Vale Sombrio',
              'danger_level': 8,
            },
          },
        ),
      );

      // Ponto de interesse interno ao sub-mapa
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_poi_altar',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'poi_altar',
            'schema_id': 'poi_schema',
            'label': 'Altar Ancestral',
            'data': {
              'region': 'Câmara Central',
              'danger_level': 10,
            },
          },
        ),
      );

      // Conecta pinos ao mapa raiz via edge.link com meta.x e meta.y
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_edge_tower',
          domain: 'edge',
          action: 'link',
          payload: {
            'source_id': 'map_continent',
            'target_id': 'poi_tower',
            'relation': 'has_pin',
            'meta': {'x': 0.25, 'y': 0.5},
          },
        ),
      );

      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_edge_dungeon',
          domain: 'edge',
          action: 'link',
          payload: {
            'source_id': 'map_continent',
            'target_id': 'poi_dungeon_gate',
            'relation': 'has_pin',
            'meta': {
              'x': 0.75,
              'y': 0.8,
              'drill_down_node': 'map_dungeon',
            },
          },
        ),
      );

      // Conecta pino interno ao sub-mapa
      await dispatcher.dispatch(
        const CommandRequest(
          id: 'req_edge_altar',
          domain: 'edge',
          action: 'link',
          payload: {
            'source_id': 'map_dungeon',
            'target_id': 'poi_altar',
            'relation': 'has_pin',
            'meta': {'x': 0.5, 'y': 0.5},
          },
        ),
      );
    }

    testWidgets(
      '1. Renderiza camada SVG procedural do mapa e pinos nas coordenadas normalizadas (x, y)',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await seedWorldMapViaCli();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SpatialCanvasPrimitive(
                nodeId: 'map_continent',
                repository: repository,
                canvasSize: const Size(800, 600),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verifica que o SVG do mapa raiz e os 2 pinos estão visíveis
        final mapSvgFinder =
            find.byKey(const Key('spatial_map_svg_map_continent'));
        final towerPinFinder = find.byKey(const Key('spatial_pin_poi_tower'));
        final dungeonPinFinder =
            find.byKey(const Key('spatial_pin_poi_dungeon_gate'));

        expect(mapSvgFinder, findsOneWidget);
        expect(towerPinFinder, findsOneWidget);
        expect(dungeonPinFinder, findsOneWidget);
        expect(find.text('Torre de Vigia'), findsOneWidget);
        expect(find.text('Portão da Cripta'), findsOneWidget);

        // Verifica posicionamento proporcional relativo ao canvas (800x600)
        final mapTopLeft = tester.getTopLeft(mapSvgFinder);
        final towerCenter = tester.getCenter(towerPinFinder) - mapTopLeft;
        final dungeonCenter = tester.getCenter(dungeonPinFinder) - mapTopLeft;

        // (0.25 * 800, 0.5 * 600) = (200, 300)
        expect(towerCenter.dx, closeTo(200.0, 1.0));
        expect(towerCenter.dy, closeTo(300.0, 1.0));

        // (0.75 * 800, 0.8 * 600) = (600, 480)
        expect(dungeonCenter.dx, closeTo(600.0, 1.0));
        expect(dungeonCenter.dy, closeTo(480.0, 1.0));
      },
    );

    testWidgets(
      '2. Suporta Zoom e Pan no InteractiveViewer preservando estado da matriz',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await seedWorldMapViaCli();
        final transformController = TransformationController();
        addTearDown(transformController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SpatialCanvasPrimitive(
                nodeId: 'map_continent',
                repository: repository,
                transformationController: transformController,
                canvasSize: const Size(800, 600),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final viewerFinder =
            find.byKey(const Key('spatial_interactive_viewer_map_continent'));
        expect(viewerFinder, findsOneWidget);

        // Aplica gesto de pan (drag) no InteractiveViewer
        await tester.drag(viewerFinder, const Offset(-80.0, -60.0));
        await tester.pumpAndSettle();

        final translationAfterPan = transformController.value.getTranslation();
        expect(translationAfterPan.x, lessThan(-40.0));
        expect(translationAfterPan.y, lessThan(-20.0));

        // Aplica zoom programático no controlador do InteractiveViewer
        transformController.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
        await tester.pumpAndSettle();

        expect(
          transformController.value.getMaxScaleOnAxis(),
          closeTo(2.0, 0.01),
        );
      },
    );

    testWidgets(
      '3. Drill-Down Fractal em pino com sub-mapa e retorno pelo histórico de Breadcrumbs',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await seedWorldMapViaCli();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SpatialCanvasPrimitive(
                nodeId: 'map_continent',
                repository: repository,
                canvasSize: const Size(800, 600),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No mapa raiz, a barra de breadcrumbs não aparece
        expect(find.byKey(const Key('spatial_breadcrumbs_bar')), findsNothing);
        expect(
          find.byKey(const Key('spatial_pin_poi_dungeon_gate')),
          findsOneWidget,
        );

        // Toca no pino com drill_down_node = 'map_dungeon'
        await tester.tap(find.byKey(const Key('spatial_pin_poi_dungeon_gate')));
        await tester.pumpAndSettle();

        // Verifica que navegou para o sub-mapa 'map_dungeon'
        expect(
            find.byKey(const Key('spatial_breadcrumbs_bar')), findsOneWidget);
        expect(
          find.byKey(const Key('spatial_map_svg_map_dungeon')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('spatial_pin_poi_altar')), findsOneWidget);
        expect(find.text('Altar Ancestral'), findsOneWidget);

        // Verifica os chips do breadcrumb
        expect(
          find.byKey(const Key('spatial_breadcrumb_map_continent')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('spatial_breadcrumb_map_dungeon')),
          findsOneWidget,
        );

        // Clica no breadcrumb do mapa ancestral ('map_continent') para retornar
        await tester.tap(
          find.byKey(const Key('spatial_breadcrumb_map_continent')),
        );
        await tester.pumpAndSettle();

        // Comprova que voltou ao mapa pai e a barra de breadcrumbs sumiu
        expect(find.byKey(const Key('spatial_breadcrumbs_bar')), findsNothing);
        expect(
          find.byKey(const Key('spatial_map_svg_map_continent')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('spatial_pin_poi_tower')), findsOneWidget);
      },
    );

    testWidgets(
      '4. Clicar em pino sem sub-mapa atualiza reativamente o PropertyInspectorPrimitive ao lado',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await seedWorldMapViaCli();

        // Define uma vista Split com spatial_canvas na esquerda e property_inspector na direita
        final layoutTree = {
          'id': 'root_split',
          'type': 'split',
          'props': {
            'direction': 'horizontal',
            'ratios': [0.6, 0.4],
          },
          'children': [
            {
              'id': 'panel_map',
              'type': 'spatial_canvas',
              'title': 'Mapa do Mundo',
              'props': {'node_id': 'map_continent'},
            },
            {
              'id': 'panel_inspector',
              'type': 'property_inspector',
              'title': 'Inspetor de Local',
              'props': {'node_id': 'map_continent'},
            },
          ],
        };

        await repository.upsertView(
          ViewDefinition(
            id: 'view_cartography',
            name: 'Cartografia',
            layoutTreeJson: jsonEncode(layoutTree),
            isActive: true,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WorkspaceCanvas(
                repository: repository,
                dispatcher: dispatcher,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Inicialmente o PropertyInspector exibe o nó inicial 'map_continent'
        expect(
          find.byKey(const Key('inspector_label_map_continent')),
          findsOneWidget,
        );

        // Clica no pino 'poi_tower' (que não tem sub-mapa)
        await tester.tap(find.byKey(const Key('spatial_pin_poi_tower')));
        await tester.pumpAndSettle();

        // O PropertyInspector ao lado deve atualizar imediatamente para inspecionar 'poi_tower'
        expect(
          find.byKey(const Key('inspector_label_poi_tower')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('inspector_field_poi_tower_region')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('inspector_field_poi_tower_danger_level')),
          findsOneWidget,
        );
        expect(find.text('Costa Norte'), findsOneWidget);
      },
    );
  });
}
