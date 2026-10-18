import 'package:flutter/material.dart';

import 'chat_drawer.dart';
import 'workspace_canvas.dart';

/// Estrutura visual principal da aplicacao que abriga o WorkspaceCanvas e o ChatDrawer lateral.
class ShellScaffold extends StatefulWidget {
  final bool initialDrawerOpen;
  final Widget? canvasChild;
  final Widget? drawerContent;

  const ShellScaffold({
    super.key,
    this.initialDrawerOpen = true,
    this.canvasChild,
    this.drawerContent,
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
              child: widget.canvasChild,
            ),
          ),
          ChatDrawer(
            isOpen: _isDrawerOpen,
            onToggle: _toggleDrawer,
            content: widget.drawerContent,
          ),
        ],
      ),
    );
  }
}
