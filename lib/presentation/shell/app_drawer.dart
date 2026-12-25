import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_logo.dart';

/// Widest the drawer gets, in logical pixels, beside a notch.
const double kAppDrawerMaxWidth = 320;

/// Share of the window width the drawer may take on narrow windows.
const double kAppDrawerWidthFraction = 0.85;

/// Opens the app menu as a modal drawer sliding in from the right, under the
/// menu button that opens it.
///
/// The drawer is a dialog on the root navigator, so it covers any page and is
/// closed by Back, its button, the barrier or choosing an entry. [current] marks the entry
/// of the page being shown as selected.
///
/// Choosing an entry pops the drawer first, then runs [openMenuItem] with the
/// caller's [context] and [ref], which stay valid after the drawer's own
/// context is gone.
Future<void> showAppDrawer(
  BuildContext context,
  WidgetRef ref, {
  AppMenuItem? current,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (dialogContext, _, _) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: _AppDrawer(
          current: current,
          onItemTap: (item) {
            Navigator.of(dialogContext).pop();
            openMenuItem(context, ref, item);
          },
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      return SlideTransition(
        position: Tween<Offset>(
          begin: Offset(rtl ? -1 : 1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: child,
      );
    },
  );
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({required this.current, required this.onItemTap});

  final AppMenuItem? current;
  final ValueChanged<AppMenuItem> onItemTap;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final insets = MediaQuery.paddingOf(context);
    final width = math.min(
      kAppDrawerMaxWidth + (rtl ? insets.left : insets.right),
      kAppDrawerWidthFraction * MediaQuery.sizeOf(context).width,
    );
    return SizedBox(
      key: const Key('app-drawer'),
      width: width,
      height: double.infinity,
      child: Material(
        color: context.colors.background,
        elevation: 16,
        // Rounded on the edge facing the page, like the panels in the design.
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.horizontal(
            start: Radius.circular(28),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          // The drawer hugs the trailing edge: the opposite inset is not its.
          left: rtl,
          right: !rtl,
          child: AppMenuList(
            current: current,
            onItemTap: onItemTap,
            header: const _DrawerHeader(),
          ),
        ),
      ),
    );
  }
}

/// The app logo and name above the entries, and the button that closes them.
class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('app-drawer-header'),
      padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 12, 8),
      child: Row(
        children: [
          const AppLogo(size: 40),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Tiwee',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            key: const Key('app-drawer-close'),
            tooltip: 'Close menu',
            color: Colors.white70,
            focusColor: Colors.white24,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}
