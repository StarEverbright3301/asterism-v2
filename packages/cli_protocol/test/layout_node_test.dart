import 'package:cli_protocol/cli_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('LayoutNode Suite', () {
    test('serializes and deserializes minimal leaf node', () {
      final jsonMap = {
        'id': 'leaf_1',
        'type': 'rich_buffer',
        'title': 'Editor',
      };

      final node = LayoutNode.fromJson(jsonMap);
      expect(node.id, equals('leaf_1'));
      expect(node.type, equals('rich_buffer'));
      expect(node.title, equals('Editor'));
      expect(node.children, isEmpty);
      expect(node.props, isEmpty);

      final encoded = node.toJson();
      expect(encoded['id'], equals('leaf_1'));
      expect(encoded['type'], equals('rich_buffer'));
      expect(encoded['title'], equals('Editor'));
    });

    test('serializes and deserializes recursive tree with split and tabs', () {
      final treeJson = {
        'id': 'root_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.6,
        'children': [
          {
            'id': 'panel_left',
            'type': 'rich_buffer',
            'title': 'Documento',
            'props': {'node_id': 'n1'},
          },
          {
            'id': 'tabs_right',
            'type': 'tabs',
            'active_tab_index': 1,
            'children': [
              {
                'id': 'tab_inspector',
                'type': 'property_inspector',
                'title': 'Inspetor',
              },
              {
                'id': 'tab_sandbox',
                'type': 'html_sandbox',
                'title': 'Preview HTML',
              },
            ],
          },
        ],
      };

      final node = LayoutNode.fromJson(treeJson);
      expect(node.id, equals('root_split'));
      expect(node.type, equals('split'));
      expect(node.direction, equals('horizontal'));
      expect(node.ratio, equals(0.6));
      expect(node.children.length, equals(2));

      final leftChild = node.children[0];
      expect(leftChild.id, equals('panel_left'));
      expect(leftChild.props['node_id'], equals('n1'));

      final rightChild = node.children[1];
      expect(rightChild.id, equals('tabs_right'));
      expect(rightChild.activeTabIndex, equals(1));
      expect(rightChild.children.length, equals(2));
      expect(rightChild.children[0].title, equals('Inspetor'));
      expect(rightChild.children[1].title, equals('Preview HTML'));

      final encoded = node.toJson();
      expect(encoded['id'], equals('root_split'));
      expect(encoded['ratio'], equals(0.6));
      expect(encoded['children'], isA<List<dynamic>>());
      expect((encoded['children'] as List<dynamic>).length, equals(2));
    });

    test(
        'handles fallback fields: orientation, camelCase activeTabIndex, missing id',
        () {
      final raw = {
        'orientation': 'vertical',
        'activeTabIndex': 2,
        'ratio': 1.5, // deve clampar para <= 1.0 ou respeitar
      };

      final node = LayoutNode.fromJson(raw);
      expect(node.id, isNotEmpty);
      expect(node.direction, equals('vertical'));
      expect(node.activeTabIndex, equals(2));
      expect(node.ratio, equals(0.9)); // clampado em [0.1, 0.9] para split
    });

    test(
        'replaceNode updates target node at root or deep inside tree without side effects',
        () {
      const root = LayoutNode(
        id: 'root',
        type: 'split',
        direction: 'horizontal',
        ratio: 0.5,
        children: [
          const LayoutNode(id: 'c1', type: 'rich_buffer', title: 'A'),
          const LayoutNode(
            id: 'c2',
            type: 'tabs',
            children: [
              LayoutNode(id: 'sub_c2_1', type: 'property_inspector'),
              LayoutNode(id: 'sub_c2_2', type: 'html_sandbox'),
            ],
          ),
        ],
      );

      // Atualiza raiz
      final updatedRoot =
          root.replaceNode('root', (current) => current.copyWith(ratio: 0.7));
      expect(updatedRoot.ratio, equals(0.7));
      expect(updatedRoot.children.length, equals(2));

      // Atualiza filho aninhado sub_c2_2
      final deepUpdated = root.replaceNode(
        'sub_c2_2',
        (current) => current.copyWith(title: 'Novo Titulo'),
      );
      final deepTabs = deepUpdated.children[1];
      expect(deepTabs.children[1].title, equals('Novo Titulo'));
      expect(deepTabs.children[0].title, isNull);
      expect(deepUpdated.children[0].title, equals('A'));

      // Tenta atualizar nó inexistente
      final notFound = root.replaceNode(
          'non_existent', (current) => current.copyWith(title: 'X'));
      expect(identical(notFound, root) || notFound == root, isTrue);
    });
  });
}
