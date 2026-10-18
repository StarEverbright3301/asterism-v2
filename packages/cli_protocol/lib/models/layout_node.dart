import 'package:meta/meta.dart';

/// Nó imutável da árvore de layout JSON-to-Widget do Asterism.
///
/// Modela estruturas hierárquicas compostas por divisões de tela ([type] == 'split'),
/// abas empilhadas ([type] == 'tabs') e primitivas visuais folha (ex: 'rich_buffer',
/// 'property_inspector', 'html_sandbox').
@immutable
class LayoutNode {
  static int _idCounter = 0;

  final String id;
  final String type;
  final String? title;
  final String? direction;
  final double? ratio;
  final int? activeTabIndex;
  final Map<String, dynamic> props;
  final List<LayoutNode> children;

  const LayoutNode({
    required this.id,
    required this.type,
    this.title,
    this.direction,
    this.ratio,
    this.activeTabIndex,
    this.props = const <String, dynamic>{},
    this.children = const <LayoutNode>[],
  });

  /// Constrói um [LayoutNode] a partir de um mapa deserializado de JSON.
  factory LayoutNode.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] as String?;
    final resolvedId = (rawId != null && rawId.trim().isNotEmpty)
        ? rawId
        : 'node_${++_idCounter}_${DateTime.now().microsecondsSinceEpoch}';

    final type = (json['type'] as String?)?.trim() ?? 'split';
    final title = json['title'] as String?;

    final rawDirection =
        (json['direction'] as String?) ?? (json['orientation'] as String?);
    final direction = rawDirection?.trim().toLowerCase();

    final rawRatio = (json['ratio'] as num?)?.toDouble();
    final double? ratio;
    if (rawRatio != null) {
      ratio = rawRatio.clamp(0.1, 0.9);
    } else if (type == 'split') {
      ratio = 0.5;
    } else {
      ratio = null;
    }

    final rawActiveTab = (json['active_tab_index'] as num?)?.toInt() ??
        (json['activeTabIndex'] as num?)?.toInt();
    final activeTabIndex = rawActiveTab ?? (type == 'tabs' ? 0 : null);

    final rawProps = json['props'];
    final Map<String, dynamic> props = (rawProps is Map)
        ? Map<String, dynamic>.from(rawProps)
        : const <String, dynamic>{};

    final rawChildren = json['children'];
    final List<LayoutNode> children;
    if (rawChildren is List) {
      children = rawChildren
          .whereType<Map<String, dynamic>>()
          .map(LayoutNode.fromJson)
          .toList(growable: false);
    } else {
      children = const <LayoutNode>[];
    }

    return LayoutNode(
      id: resolvedId,
      type: type,
      title: title,
      direction: direction,
      ratio: ratio,
      activeTabIndex: activeTabIndex,
      props: props,
      children: children,
    );
  }

  /// Converte este nó e seus filhos recursivamente para um mapa compatível com JSON.
  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'type': type,
    };

    if (title != null) map['title'] = title;
    if (direction != null) map['direction'] = direction;
    if (ratio != null) map['ratio'] = ratio;
    if (activeTabIndex != null) map['active_tab_index'] = activeTabIndex;
    if (props.isNotEmpty) map['props'] = props;
    if (children.isNotEmpty) {
      map['children'] = children.map((c) => c.toJson()).toList(growable: false);
    }

    return map;
  }

  /// Cria uma cópia imutável substituindo os campos especificados.
  LayoutNode copyWith({
    String? id,
    String? type,
    String? title,
    String? direction,
    double? ratio,
    int? activeTabIndex,
    Map<String, dynamic>? props,
    List<LayoutNode>? children,
  }) {
    return LayoutNode(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      direction: direction ?? this.direction,
      ratio: ratio ?? this.ratio,
      activeTabIndex: activeTabIndex ?? this.activeTabIndex,
      props: props ?? this.props,
      children: children ?? this.children,
    );
  }

  /// Percorre a subárvore procurando o nó com [targetId] e aplica [updater] de forma imutável.
  ///
  /// Se o nó procurado for o próprio nó atual, retorna o resultado de `updater(this)`.
  /// Se o nó estiver entre os filhos em qualquer profundidade, retorna uma nova árvore
  /// refletindo a modificação sem mutar o nó original.
  /// Se [targetId] não existir, retorna `this` intacto.
  LayoutNode replaceNode(
      String targetId, LayoutNode Function(LayoutNode current) updater) {
    if (id == targetId) {
      return updater(this);
    }

    if (children.isEmpty) {
      return this;
    }

    var hasChanged = false;
    final updatedChildren = <LayoutNode>[];

    for (final child in children) {
      final updatedChild = child.replaceNode(targetId, updater);
      if (!identical(updatedChild, child)) {
        hasChanged = true;
      }
      updatedChildren.add(updatedChild);
    }

    if (!hasChanged) {
      return this;
    }

    return copyWith(children: List<LayoutNode>.unmodifiable(updatedChildren));
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! LayoutNode) return false;
    if (runtimeType != other.runtimeType) return false;

    if (id != other.id ||
        type != other.type ||
        title != other.title ||
        direction != other.direction ||
        ratio != other.ratio ||
        activeTabIndex != other.activeTabIndex ||
        children.length != other.children.length) {
      return false;
    }

    for (var i = 0; i < children.length; i++) {
      if (children[i] != other.children[i]) return false;
    }

    return true;
  }

  @override
  int get hashCode => Object.hash(
        id,
        type,
        title,
        direction,
        ratio,
        activeTabIndex,
        Object.hashAll(children),
      );
}
