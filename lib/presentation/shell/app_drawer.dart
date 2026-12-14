import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';

/// Widest the drawer gets, in logical pixels.
const double kAppDrawerMaxWidth = 320;

/// Share of the window width the drawer may take on narrow windows.
const double kAppDrawerWidthFraction = 0.85;

/// Opens the app menu as a modal drawer sliding in from the left.
///
/// The drawer is a dialog on the root navigator, so it covers any page and is
/// closed by Back, the barrier or choosing an entry. [current] marks the entry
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
        alignment: AlignmentDirectional.centerStart,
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
          begin: Offset(rtl ? 1 : -1, 0),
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
    final width = math.min(
      kAppDrawerMaxWidth,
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
            end: Radius.circular(28),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          // The drawer hugs the leading edge: the opposite inset is not its.
          right: false,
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

/// The app logo and name above the entries.
class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      key: Key('app-drawer-header'),
      padding: EdgeInsetsDirectional.fromSTEB(20, 18, 20, 14),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(14)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff6A359C), Color(0xff9969C7)],
              ),
            ),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(Icons.videocam_rounded, color: Colors.white),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tiwee',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
