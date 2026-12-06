import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/shell/app_side_menu.dart';
import 'package:tiwee/presentation/shell/window_class.dart';

/// Windows shorter than this use the side menu even at compact width, so
/// short landscape phones keep their vertical room for content.
const double _kShortWindowMaxHeight = 480;

/// Adaptive navigation shell hosting the four top-level destinations.
///
/// At [WindowClass.compact] with a viewport at least 480 high it offers the
/// [AppMenuList] in a modal [Drawer], opened by the `ShellMenuButton` in each
/// destination's header. [WindowClass.medium] / [WindowClass.expanded] and
/// short windows (< 480 high) get the permanent [AppSideMenu] instead: a
/// slot of [kSideMenuCollapsedWidth] is reserved left of the content, and
/// the menu expands over the content without moving it. The destination body
/// stays under one [GlobalKey] so crossing width breakpoints preserves scroll
/// position, focus, and page state.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({this.scaffoldKey, super.key});

  /// Key for the shell's [Scaffold], so the host page can tell whether the
  /// drawer is open (and close it) when the system Back button is pressed.
  final GlobalKey<ScaffoldState>? scaffoldKey;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final GlobalKey _bodyKey = GlobalKey();
  final GlobalKey<ScaffoldState> _ownScaffoldKey = GlobalKey<ScaffoldState>();
  final FocusScopeNode _bodyFocusScopeNode = FocusScopeNode(
    debugLabel: 'AppShellBodyScope',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  final AppSideMenuController _sideMenuController = AppSideMenuController();

  GlobalKey<ScaffoldState> get _scaffoldKey =>
      widget.scaffoldKey ?? _ownScaffoldKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dismissDrawerIfReplaced();
  }

  @override
  void dispose() {
    _bodyFocusScopeNode.dispose();
    super.dispose();
  }

  /// Dismisses a drawer that is still open when the window stops offering it.
  ///
  /// Runs before the build that drops `Scaffold.drawer` (the Scaffold still
  /// has it, so [ScaffoldState.closeDrawer] acts). Otherwise Scaffold keeps
  /// its open flag and shows the drawer again, open, once the window is back
  /// in the phone layout.
  void _dismissDrawerIfReplaced() {
    if (!_showsSideMenu(MediaQuery.sizeOf(context))) return;
    final scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.hasDrawer && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
    }
  }

  static bool _showsSideMenu(Size size) =>
      windowClassForWidth(size.width) != WindowClass.compact ||
      size.height < _kShortWindowMaxHeight;

  /// Closes the drawer, then runs [item] with this state's context and ref.
  ///
  /// The drawer's own context is unmounted once it has closed, while the
  /// dialogs, sheets and routes [activateMenuItem] opens check
  /// `context.mounted` and read providers after they return.
  ///
  /// Closes through the Scaffold rather than `Navigator.pop`, which would
  /// remove the HomePage route itself if the drawer were ever shown without
  /// its local history entry (activation by keyboard or TalkBack).
  void _onDrawerItemTap(AppMenuItem item) {
    _scaffoldKey.currentState?.closeDrawer();
    unawaited(activateMenuItem(context, ref, item));
  }

  /// Runs [item] chosen in the side menu, with this state's context and ref.
  void _onSideMenuItemTap(AppMenuItem item) {
    unawaited(activateMenuItem(context, ref, item));
  }

  Widget _destinationPage(AppDestination destination) {
    return switch (destination) {
      AppDestination.home => const Menu(
          key: ValueKey<AppDestination>(AppDestination.home),
        ),
      AppDestination.saved => const SavedChannelsPage(
          key: ValueKey<AppDestination>(AppDestination.saved),
          embedded: true,
        ),
      AppDestination.playlists => const PlaylistsPage(
          key: ValueKey<AppDestination>(AppDestination.playlists),
          embedded: true,
        ),
      AppDestination.settings => const Setting(
          key: ValueKey<AppDestination>(AppDestination.settings),
        ),
    };
  }

  static Widget _switcherLayoutBuilder(
    Widget? currentChild,
    List<Widget> previousChildren,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final previous in previousChildren)
          ExcludeFocus(
            child: ExcludeSemantics(
              child: IgnorePointer(child: previous),
            ),
          ),
        ?currentChild,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final destination = ref.watch(appDestinationProvider);
    final showSideMenu = _showsSideMenu(MediaQuery.sizeOf(context));

    final body = SafeArea(
      // The side menu's slot already clears the left inset.
      left: !showSideMenu,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: FocusScope.withExternalFocusNode(
            focusScopeNode: _bodyFocusScopeNode,
            child: Actions(
              actions: <Type, Action<Intent>>{
                DirectionalFocusIntent: _ShellBodyDirectionalFocusAction(
                  bodyScopeNode: _bodyFocusScopeNode,
                  allowParentLeft: showSideMenu,
                  onEnteredShellChrome: _sideMenuController.enteredFromContent,
                ),
              },
              child: FocusTraversalGroup(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  switchInCurve: Curves.easeOut,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: child,
                  ),
                  layoutBuilder: _switcherLayoutBuilder,
                  child: _destinationPage(destination),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final keyedBody = FocusTraversalOrder(
      order: const NumericFocusOrder(1),
      child: KeyedSubtree(key: _bodyKey, child: body),
    );

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Scaffold(
        key: _scaffoldKey,
        drawer: showSideMenu
            ? null
            : Drawer(
                key: const Key('app-shell-drawer'),
                backgroundColor: context.colors.background,
                child: AppMenuList(
                  expanded: true,
                  onItemTap: _onDrawerItemTap,
                ),
              ),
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
          child: showSideMenu
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Row(
                      children: [
                        // Reserved for the collapsed menu (and the left
                        // inset), so its expansion never moves the body.
                        SizedBox(
                          width: MediaQuery.paddingOf(context).left +
                              kSideMenuCollapsedWidth,
                        ),
                        const VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: Colors.white12,
                        ),
                        Expanded(child: keyedBody),
                      ],
                    ),
                    // Only left/top/bottom: the menu sizes its own width,
                    // so outside it the content keeps every pointer event.
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(0),
                        child: Actions(
                          actions: <Type, Action<Intent>>{
                            DirectionalFocusIntent:
                                _SideMenuDirectionalFocusAction(
                              bodyScopeNode: _bodyFocusScopeNode,
                            ),
                          },
                          // The right inset (landscape notch on that side)
                          // is not the menu's: left in MediaQuery, every
                          // ListTile would pad by it inside the 72 px column.
                          child: MediaQuery.removePadding(
                            context: context,
                            removeRight: true,
                            child: SafeArea(
                              right: false,
                              child: AppSideMenu(
                                key: const Key('app-shell-side-menu'),
                                controller: _sideMenuController,
                                onItemTap: _onSideMenuItemTap,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : keyedBody,
        ),
      ),
    );
  }
}

/// Keeps vertical arrow traversal inside the destination body when the side
/// menu is on the left (preventing ArrowUp at the top row from jumping
/// sideways into the menu), while still allowing ArrowLeft at the content's
/// left edge to enter the menu.
class _ShellBodyDirectionalFocusAction extends Action<DirectionalFocusIntent> {
  _ShellBodyDirectionalFocusAction({
    required this.bodyScopeNode,
    required this.allowParentLeft,
    required this.onEnteredShellChrome,
  });

  final FocusScopeNode bodyScopeNode;
  final bool allowParentLeft;

  /// Called after ArrowLeft moved focus out of the body.
  final VoidCallback onEnteredShellChrome;

  @override
  void invoke(DirectionalFocusIntent intent) {
    final current = FocusManager.instance.primaryFocus;
    if (current == null) return;
    if (current.focusInDirection(intent.direction)) return;

    final canCrossToShellChrome =
        intent.direction == TraversalDirection.left && allowParentLeft;
    if (!canCrossToShellChrome) return;

    bodyScopeNode.directionalTraversalEdgeBehavior =
        TraversalEdgeBehavior.parentScope;
    var crossed = false;
    try {
      crossed = current.focusInDirection(intent.direction);
    } finally {
      bodyScopeNode.directionalTraversalEdgeBehavior =
          TraversalEdgeBehavior.stop;
    }
    if (crossed) onEnteredShellChrome();
  }
}

/// Arrow keys inside the side menu: Up/Down move between entries and stop at
/// the ends; Right returns to the content, to the item that last had focus
/// there.
///
/// Right is not left to geometric traversal: the expanded menu covers the
/// first column of the content, which would make Right skip it.
class _SideMenuDirectionalFocusAction extends Action<DirectionalFocusIntent> {
  _SideMenuDirectionalFocusAction({required this.bodyScopeNode});

  final FocusScopeNode bodyScopeNode;

  @override
  void invoke(DirectionalFocusIntent intent) {
    final current = FocusManager.instance.primaryFocus;
    if (current == null) return;
    if (intent.direction != TraversalDirection.right) {
      current.focusInDirection(intent.direction);
      return;
    }
    if (bodyScopeNode.focusedChild != null) {
      // Restores the remembered child.
      bodyScopeNode.requestFocus();
      return;
    }
    final first = FocusTraversalGroup.maybeOfNode(bodyScopeNode)
        ?.findFirstFocus(bodyScopeNode, ignoreCurrentFocus: true);
    (first ?? bodyScopeNode).requestFocus();
  }
}
