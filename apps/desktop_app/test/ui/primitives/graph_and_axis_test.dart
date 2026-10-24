import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/layout/workspace_selection_scope.dart';
import 'package:desktop_app/ui/primitives/axis_track_primitive.dart';
import 'package:desktop_app/ui/primitives/graph_canvas_primitive.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GraphCanvasPrimitive, AxisTrackPrimitive & Caso Kyralin Suite', () {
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

    testWidgets(
      '1. Caso de uso "Kyralin" E2E: Mapa com pino da Runa Mãe, Grafo com Runas Falsas e glifos SVG, e Cronologia',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final agentController = AcpAgentController(dispatcher: dispatcher);
        addTearDown(agentController.dispose);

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

        // Aciona a decomposição ontológica de Kyralin via agente ACP
        await agentController.sendUserMessage(
          'Estruture o códice de Kyralin com o mapa das Runas Mãe, a árvore de Runas Falsas e a linha do tempo.',
        );
        await tester.pumpAndSettle();

        // 1. Verifica SpatialCanvas com o mapa de Kyralin e pino da Runa Mãe
        expect(
          find.byKey(const Key('spatial_map_svg_map_kyralin')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('spatial_pin_rune_mother_ignis')),
          findsOneWidget,
        );

        // 2. Verifica GraphCanvas ligando Runa Mãe às Runas Falsas com glifos SVG desenhados
        expect(find.byKey(const Key('graph_canvas_viewer')), findsOneWidget);
        expect(
          find.byKey(const Key('graph_edges_custom_paint')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_rune_mother_ignis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_rune_false_ash')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_rune_false_ember')),
          findsOneWidget,
        );

        // Glifos SVG (SvgPathPreview) dentro dos nós do grafo
        expect(
          find.byKey(const Key('graph_node_svg_rune_mother_ignis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_svg_rune_false_ash')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_svg_rune_false_ember')),
          findsOneWidget,
        );

        // 3. Verifica AxisTrack exibindo a cronologia de Kyralin
        expect(
          find.byKey(const Key('axis_track_item_evt_kyralin_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('axis_track_item_evt_kyralin_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('axis_track_item_evt_kyralin_3')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('axis_swimlane_Era Primordial')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('axis_swimlane_Era da Corrupção')),
          findsOneWidget,
        );

        // Clicar em uma Runa Falsa no grafo sincroniza o PropertyInspector ao lado
        await tester.tap(find.byKey(const Key('graph_node_rune_false_ash')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('inspector_label_rune_false_ash')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '2. AxisTrackPrimitive ordena eventos estritamente por time_point em múltiplas swimlanes com rolagem fluida',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final now = DateTime.now();

        // Insere eventos deliberadamente fora de ordem (300, 100, 200, 450)
        await repository.upsertNode(
          NodeEntity(
            id: 'evt_300',
            label: 'Terceiro Evento (T=300)',
            data: const {'time_point': 300, 'lane': 'Raia Beta'},
            createdAt: now,
            updatedAt: now,
          ),
        );
        await repository.upsertNode(
          NodeEntity(
            id: 'evt_100',
            label: 'Primeiro Evento (T=100)',
            data: const {'time_point': 100, 'lane': 'Raia Alfa'},
            createdAt: now,
            updatedAt: now,
          ),
        );
        await repository.upsertNode(
          NodeEntity(
            id: 'evt_200',
            label: 'Segundo Evento (T=200)',
            data: const {'time_point': 200, 'lane': 'Raia Beta'},
            createdAt: now,
            updatedAt: now,
          ),
        );
        await repository.upsertNode(
          NodeEntity(
            id: 'evt_450',
            label: 'Quarto Evento (T=450)',
            data: const {'time_point': 450, 'lane': 'Raia Alfa'},
            createdAt: now,
            updatedAt: now,
          ),
        );

        final selectionController = WorkspaceSelectionController();
        addTearDown(selectionController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WorkspaceSelectionScope(
                notifier: selectionController,
                child: AxisTrackPrimitive(
                  repository: repository,
                  timeProperty: 'time_point',
                  laneProperty: 'lane',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verifica que as duas raias foram criadas
        expect(
            find.byKey(const Key('axis_swimlane_Raia Alfa')), findsOneWidget);
        expect(
            find.byKey(const Key('axis_swimlane_Raia Beta')), findsOneWidget);

        // Comprova ordenação espacial estrita ao longo do eixo horizontal X (100 < 200 < 300 < 450)
        final dx100 = tester
            .getTopLeft(find.byKey(const Key('axis_track_item_evt_100')))
            .dx;
        final dx200 = tester
            .getTopLeft(find.byKey(const Key('axis_track_item_evt_200')))
            .dx;
        final dx300 = tester
            .getTopLeft(find.byKey(const Key('axis_track_item_evt_300')))
            .dx;
        final dx450 = tester
            .getTopLeft(find.byKey(const Key('axis_track_item_evt_450')))
            .dx;

        expect(dx100, lessThan(dx200));
        expect(dx200, lessThan(dx300));
        expect(dx300, lessThan(dx450));

        // Clica em um card e verifica seleção no WorkspaceSelectionScope
        await tester.tap(find.byKey(const Key('axis_track_item_evt_200')));
        await tester.pumpAndSettle();
        expect(selectionController.selectedNodeId, equals('evt_200'));

        // Verifica rolagem horizontal fluida sem erros
        await tester.drag(
          find.byKey(const Key('axis_track_scroll_view')),
          const Offset(-120.0, 0.0),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '3. GraphCanvasPrimitive renderiza 100 nós e 99 arestas com layout determinístico sem queda de performance',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final now = DateTime.now();

        // Insere 100 nós e 99 arestas em árvore k-ária
        for (var i = 0; i < 100; i++) {
          await repository.upsertNode(
            NodeEntity(
              id: 'scale_node_$i',
              label: 'Nó $i',
              data: i % 10 == 0
                  ? const {'glyph_svg': 'M 10 10 L 50 50 L 90 10 Z'}
                  : const {},
              createdAt: now,
              updatedAt: now,
            ),
          );
        }

        for (var i = 1; i < 100; i++) {
          final parentIdx = (i - 1) ~/ 4;
          await repository.linkEdge(
            EdgeEntity(
              id: 'scale_edge_$i',
              sourceId: 'scale_node_$parentIdx',
              targetId: 'scale_node_$i',
              relation: 'hierarchy',
              createdAt: now,
            ),
          );
        }

        final stopwatch = Stopwatch()..start();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GraphCanvasPrimitive(
                rootNodeId: 'scale_node_0',
                relationFilter: 'hierarchy',
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        stopwatch.stop();

        // Verifica que a renderização e layout de 100 nós foram rápidos (< 1500ms em ambiente de teste)
        expect(stopwatch.elapsedMilliseconds, lessThan(1500));
        expect(tester.takeException(), isNull);

        // Verifica camada de arestas e presença dos 100 nós no grafo
        expect(
          find.byKey(const Key('graph_edges_custom_paint')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_scale_node_0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_scale_node_99')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('graph_node_svg_scale_node_0')),
          findsOneWidget,
        );
      },
    );
  });
}
