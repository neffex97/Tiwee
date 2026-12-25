import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lets the Up and Down arrows leave the single-line search field in [child].
///
/// A text field keeps those keys for its cursor, which leaves a TV remote with
/// no way past it.
class SearchFieldArrows extends StatelessWidget {
  const SearchFieldArrows({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _move(TraversalDirection.up),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _move(TraversalDirection.down),
      },
      child: child,
    );
  }

  void _move(TraversalDirection direction) =>
      FocusManager.instance.primaryFocus?.focusInDirection(direction);
}
