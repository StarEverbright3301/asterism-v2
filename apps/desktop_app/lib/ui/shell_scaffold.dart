import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'chat_drawer.dart';
import 'workspace_canvas.dart';

/// Estrutura visual principal da aplicação que abriga o [WorkspaceCanvas] e o [ChatDrawer] lateral.
class ShellScaffold extends StatefulWidget {
  final bool initialDrawerOpen;
  final Widget? canvasChild;
  final Widget? drawerContent;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final AcpAgentController? acpController;
  final WorkspaceManager? workspaceManager;
  final ValueChanged<ActiveWorkspaceSession>? onWorkspaceSessionChanged;

  const ShellScaffold({
    super.key,
    this.initialDrawerOpen = true,
    this.canvasChild,
    this.drawerContent,
    this.repository,
    this.dispatcher,
    this.acpController,
    this.workspaceManager,
    this.onWorkspaceSessionChanged,
  });

  @override
  State<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends State<ShellScaffold> {
  late bool _isDrawerOpen;

  @override
  void initState() {
    super.initState();
    _isDrawerOpen = widget.initialDrawerOpen;
  }

  void _toggleDrawer() {
    setState(() {
      _isDrawerOpen = !_isDrawerOpen;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          Expanded(
            child: WorkspaceCanvas(
              repository: widget.repository,
              dispatcher: widget.dispatcher,
              workspaceManager: widget.workspaceManager,
              onWorkspaceSessionChanged: widget.onWorkspaceSessionChanged,
              child: widget.canvasChild,
            ),
          ),
          ChatDrawer(
            isOpen: _isDrawerOpen,
            onToggle: _toggleDrawer,
            content: widget.drawerContent,
            acpController: widget.acpController,
          ),
        ],
      ),
    );
  }
}
