import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_shell.dart';

const Duration _exitConfirmationWindow = Duration(seconds: 2);

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.now});

  /// Optional clock callback for tests; defaults to [DateTime.now].
  final DateTime Function()? now;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  /// The shell's Scaffold. The `canPop: false` scope below vetoes Back before
  /// the route offers it to the drawer's local history entry, so an open
  /// drawer has to be closed from here.
  final GlobalKey<ScaffoldState> _shellScaffoldKey =
      GlobalKey<ScaffoldState>();

  DateTime? _lastBackPressedAt;

  void _handleBack(bool didPop, Object? result) {
    if (didPop) return;

    final shellScaffold = _shellScaffoldKey.currentState;
    // Check hasDrawer too: Scaffold keeps isDrawerOpen set if the drawer is
    // removed while open (resized to the rail layout).
    if (shellScaffold != null &&
        shellScaffold.hasDrawer &&
        shellScaffold.isDrawerOpen) {
      // Closing the drawer is not a Back on Home: disarm the exit
      // confirmation so the next Back asks again instead of exiting.
      _lastBackPressedAt = null;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      shellScaffold.closeDrawer();
      return;
    }

    final destination = ref.read(appDestinationProvider);
    if (destination != AppDestination.home) {
      _lastBackPressedAt = null;
      ref.read(appDestinationProvider.notifier).select(AppDestination.home);
      return;
    }

    final now = (widget.now ?? DateTime.now)();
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
    ref.listen<AppDestination>(appDestinationProvider, (previous, next) {
      if (previous == next) return;
      _lastBackPressedAt = null;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: _handleBack,
      child: AppShell(scaffoldKey: _shellScaffoldKey),
    );
  }
}
