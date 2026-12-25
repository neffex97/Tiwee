import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/home_shortcuts.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/shell/window_class.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/clock_label.dart';

const Duration _exitConfirmationWindow = Duration(seconds: 2);

/// The hub: the shared top bar over the card grid and the shortcuts.
///
/// Windows at least [kCompactMaxWidth] wide put the shortcuts in a column
/// right of the grid; phones get them as a row of chips above it. Every
/// other screen is pushed over this one, and the drawer (from the top bar's
/// menu button) is a dialog route over it, so Back on those never reaches
/// the exit confirmation here.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.now});

  /// Optional clock callback for tests; defaults to [DateTime.now].
  final DateTime Function()? now;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// Keeps the grid's state and scroll position when the window crosses the
  /// compact breakpoint and the grid moves between the column and the row.
  final GlobalKey _menuKey = GlobalKey();

  DateTime? _lastBackPressedAt;
  bool _isCurrentRoute = true;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (_isCurrentRoute && !isCurrent) _disarmExit();
    _isCurrentRoute = isCurrent;
  }

  /// A page, the drawer or a dialog now covers Home: the next Back on Home
  /// starts the exit confirmation over, and a pending exit hint goes away.
  /// Any other snackbar is left alone.
  void _disarmExit() {
    final armedAt = _lastBackPressedAt;
    if (armedAt == null) return;
    _lastBackPressedAt = null;
    if (_now().difference(armedAt) > _exitConfirmationWindow) return;
    // Called while the route above is being built: the messenger is an
    // ancestor, so wait for the frame to finish before touching it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  void _handleBack(bool didPop, Object? result) {
    if (didPop) return;

    final now = _now();
    final previousPress = _lastBackPressedAt;
    if (previousPress != null &&
        now.difference(previousPress) <= _exitConfirmationWindow) {
      _lastBackPressedAt = null;
      unawaited(SystemNavigator.pop());
      return;
    }

    _lastBackPressedAt = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit Tiwee.'),
          duration: _exitConfirmationWindow,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final menu = Menu(key: _menuKey);
    final hub = LayoutBuilder(
      builder: (context, constraints) =>
          windowClassOf(context) == WindowClass.compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HomeShortcuts(axis: Axis.horizontal),
                Expanded(child: menu),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: menu),
                HomeShortcuts(
                  axis: Axis.vertical,
                  wide: constraints.maxWidth >= kHomeShortcutsWideFrom,
                ),
              ],
            ),
    );

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: _handleBack,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                context.colors.background,
                context.colors.backgroundEnd,
              ],
              begin: Alignment.topLeft,
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                const AppTopBar(
                  title: ClockLabel(),
                  current: AppMenuItem.home,
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: kContentMaxWidth,
                      ),
                      child: hub,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
