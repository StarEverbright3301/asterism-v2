import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/property_inspector_primitive.dart';
import 'package:desktop_app/ui/primitives/svg_path_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PropertyInspectorPrimitive Suite', () {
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
        '1. Renderização dinâmica de campos de todos os tipos via SchemaDefinition',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Cria Schema completo
      final schema = SchemaDefinition(
        id: 'product_schema',
        label: 'Produto Crochê',
        fields: {
          'sku': const FieldDefinition(
            name: 'sku',
            type: FieldType.string,
            required: true,
          ),
          'price': const FieldDefinition(
            name: 'price',
            type: FieldType.number,
          ),
          'in_stock': const FieldDefinition(
            name: 'in_stock',
            type: FieldType.boolean,
          ),
          'category': const FieldDefinition(
            name: 'category',
            type: FieldType.enumType,
            enumOptions: ['fio', 'agulha', 'acessorio'],
          ),
          'supplier_ref': const FieldDefinition(
            name: 'supplier_ref',
            type: FieldType.nodeRef,
          ),
          'glyph_path': const FieldDefinition(
            name: 'glyph_path',
            type: FieldType.svgPath,
          ),
        },
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertSchema(schema);

      // Cria nó auxiliar fornecedor
      final supplierNode = NodeEntity(
        id: 'node_supplier_1',
        label: 'Fornecedor Círculo',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(supplierNode);

      // Cria nó de produto
      final productNode = NodeEntity(
        id: 'node_prod_1',
        schemaId: 'product_schema',
        label: 'Novelo Anne',
        tags: const ['algodão', 'verão'],
        data: const {
          'sku': 'ANNE-001',
          'price': 18.5,
          'in_stock': true,
          'category': 'fio',
          'supplier_ref': 'node_supplier_1',
          'glyph_path': 'M 10 10 H 90 V 90 H 10 Z',
        },
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(productNode);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyInspectorPrimitive(
              nodeId: 'node_prod_1',
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica Rótulo e Schema Badge
      expect(
        find.byKey(const Key('inspector_label_node_prod_1')),
        findsOneWidget,
      );
      expect(find.text('product_schema'), findsOneWidget);
      expect(find.text('#algodão'), findsOneWidget);

      // Verifica campos dinâmicos renderizados
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_sku')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_price')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_in_stock')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_category')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_supplier_ref')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('inspector_field_node_prod_1_glyph_path')),
        findsOneWidget,
      );

      // Verifica preview SVG integrado
      expect(
        find.byKey(const Key('inspector_svg_preview_node_prod_1_glyph_path')),
        findsOneWidget,
      );
      expect(find.byType(SvgPathPreview), findsOneWidget);
    });

    testWidgets('2. Edição de campos persiste no data do nó via patchNode',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final schema = SchemaDefinition(
        id: 'simple_schema',
        label: 'Simples',
        fields: {
          'sku': const FieldDefinition(
            name: 'sku',
            type: FieldType.string,
          ),
          'price': const FieldDefinition(
            name: 'price',
            type: FieldType.number,
          ),
          'is_active': const FieldDefinition(
            name: 'is_active',
            type: FieldType.boolean,
          ),
        },
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertSchema(schema);

      final node = NodeEntity(
        id: 'node_edit_1',
        schemaId: 'simple_schema',
        label: 'Item de Teste',
        data: const {
          'sku': 'OLD-SKU',
          'price': 10.0,
          'is_active': false,
        },
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(node);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyInspectorPrimitive(
              nodeId: 'node_edit_1',
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Edita campo SKU
      final skuFinder =
          find.byKey(const Key('inspector_field_node_edit_1_sku'));
      await tester.enterText(skuFinder, 'NEW-SKU-999');
      await tester.pumpAndSettle();

      var updated = await repository.getNode('node_edit_1');
      expect(updated!.data['sku'], equals('NEW-SKU-999'));

      // Edita campo Preço
      final priceFinder =
          find.byKey(const Key('inspector_field_node_edit_1_price'));
      await tester.enterText(priceFinder, '45.5');
      await tester.pumpAndSettle();

      updated = await repository.getNode('node_edit_1');
      expect(updated!.data['price'], equals(45.5));

      // Alterna o Switch booleano
      final switchFinder =
          find.byKey(const Key('inspector_field_node_edit_1_is_active'));
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      updated = await repository.getNode('node_edit_1');
      expect(updated!.data['is_active'], isTrue);
    });

    testWidgets(
        '3. SvgPathPreview desenha caminhos vetoriais com CustomPainter sem falhas',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SvgPathPreview(
                svgPath: 'M 10 10 L 90 90 M 90 10 L 10 90',
                size: Size(100, 100),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPathPreview), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SvgPathPreview),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });
  });
}
