import 'package:flutter/material.dart';

/// Hamburger that opens the enclosing [Scaffold]'s drawer.
///
/// Renders nothing unless the nearest [Scaffold] has a drawer, so pages pushed
/// on top of the shell (they bring their own Scaffold) and the side-menu
/// layout never show it.
class ShellMenuButton extends StatelessWidget {
  const ShellMenuButton({super.key});

  /// Whether a [ShellMenuButton] built at [context] is visible.
  ///
  /// Same answer as `Scaffold.maybeOf(context)?.hasDrawer == true`, but it
  /// registers [context] for updates, so const parents still rebuild when the
  /// window switches between the drawer and side-menu layouts.
  static bool isShown(BuildContext context) => Scaffold.hasDrawer(context);

  @override
  Widget build(BuildContext context) {
    if (!isShown(context)) return const SizedBox.shrink();
    return IconButton(
      key: const Key('shell-menu-button'),
      tooltip: 'Menu',
      icon: const Icon(Icons.menu),
      color: Colors.white,
      onPressed: () => Scaffold.of(context).openDrawer(),
    );
  }
}
