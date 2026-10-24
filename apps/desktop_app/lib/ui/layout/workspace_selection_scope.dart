import 'package:flutter/widgets.dart';

/// Controlador reativo da seleção ativa de nó no workspace do Asterism.
class WorkspaceSelectionController extends ChangeNotifier {
  String? _selectedNodeId;

  String? get selectedNodeId => _selectedNodeId;

  void selectNode(String? nodeId) {
    if (_selectedNodeId != nodeId) {
      _selectedNodeId = nodeId;
      notifyListeners();
    } else {
      notifyListeners();
    }
  }
}

/// Escopo herdado que propaga o [WorkspaceSelectionController] para todas as primitivas.
class WorkspaceSelectionScope
    extends InheritedNotifier<WorkspaceSelectionController> {
  const WorkspaceSelectionScope({
    super.key,
    required WorkspaceSelectionController super.notifier,
    required super.child,
  });

  /// Assina mudanças de seleção no [context].
  static WorkspaceSelectionController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<WorkspaceSelectionScope>()
        ?.notifier;
  }

  /// Lê o controlador sem criar dependência de rebuild no [context].
  static WorkspaceSelectionController? readOf(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<WorkspaceSelectionScope>()
        ?.notifier;
  }
}
