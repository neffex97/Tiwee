import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/shell/window_class.dart';

/// Viewport height threshold below which the navigation rail collapses to
/// icon-only with tooltips so short landscape windows keep vertical room.
const double _kShortWindowMaxHeight = 480;

/// Adaptive navigation shell hosting the four top-level destinations.
///
/// At [WindowClass.compact] with a viewport at least 480 high it offers the
/// [AppMenuList] in a modal [Drawer], opened by the `ShellMenuButton` in each
/// destination's header. [WindowClass.medium] / [WindowClass.expanded] and
/// short windows (< 480 high) get a [NavigationRail] instead. The destination
/// body stays under one [GlobalKey] so crossing width breakpoints preserves
/// scroll position, focus, and page state.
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
    if (!_showsSideChrome(MediaQuery.sizeOf(context))) return;
    final scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.hasDrawer && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
    }
  }

  static bool _showsSideChrome(Size size) =>
      windowClassForWidth(size.width) != WindowClass.compact ||
      size.height < _kShortWindowMaxHeight;

  void _selectDestination(int index) {
    ref.read(appDestinationProvider.notifier).select(
          AppDestination.values[index],
        );
  }

  /// Closes the drawer, then runs [item] with this state's context and ref.
  ///
  /// The drawer's own context is unmounted once it has closed, while the
  /// dialogs, sheets and routes [activateMenuItem] opens check
  /// `context.mounted` and read providers after they return.
  ///
  /// Closes through the Scaffold rather than `Navigator.pop`: after a resize
  /// to the rail and back, Scaffold restores the drawer open without its
  /// local history entry, and a pop activated without a pointer (keyboard,
  /// TalkBack) would then remove the HomePage route itself.
  void _onDrawerItemTap(AppMenuItem item) {
    _scaffoldKey.currentState?.closeDrawer();
    unawaited(activateMenuItem(context, ref, item));
  }

  Widget _destinationIcon(
    AppDestination destination, {
    required bool selected,
    required int savedCount,
    required int playlistCount,
    required bool showTooltip,
  }) {
    final icon = Icon(selected ? destination.selectedIcon : destination.icon);
    final count = switch (destination) {
      AppDestination.saved => savedCount,
      AppDestination.playlists => playlistCount,
      AppDestination.home || AppDestination.settings => 0,
    };
    final badged = count > 0 ? Badge.count(count: count, child: icon) : icon;
    if (!showTooltip) return badged;
    return Tooltip(message: destination.label, child: badged);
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
    final savedCount = ref.watch(favouritesProvider.select((s) => s.length));
    final playlistCount = ref.watch(
      visiblePlaylistsProvider.select((list) => list.length),
    );

    final size = MediaQuery.sizeOf(context);
    final windowClass = windowClassForWidth(size.width);
    final isShort = size.height < _kShortWindowMaxHeight;
    final showRail = _showsSideChrome(size);
    final isExtended =
        showRail && !isShort && windowClass == WindowClass.expanded;
    final railLabelType = isShort || isExtended
        ? NavigationRailLabelType.none
        : NavigationRailLabelType.all;
    final showRailTooltips = isShort;

    final body = SafeArea(
      left: !showRail,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: FocusScope.withExternalFocusNode(
            focusScopeNode: _bodyFocusScopeNode,
            child: Actions(
              actions: <Type, Action<Intent>>{
                DirectionalFocusIntent: _ShellBodyDirectionalFocusAction(
                  bodyScopeNode: _bodyFocusScopeNode,
                  allowParentLeft: showRail,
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
        drawer: showRail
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
          child: showRail
              ? Row(
                  children: [
                    FocusTraversalOrder(
                      order: const NumericFocusOrder(0),
                      child: SafeArea(
                        right: false,
                        child: NavigationRail(
                          key: const Key('app-shell-navigation-rail'),
                          backgroundColor: Colors.transparent,
                          selectedIndex: destination.index,
                          extended: isExtended,
                          labelType: railLabelType,
                          scrollable: isShort,
                          onDestinationSelected: _selectDestination,
                          destinations: [
                            for (final item in AppDestination.values)
                              NavigationRailDestination(
                                icon: _destinationIcon(
                                  item,
                                  selected: false,
                                  savedCount: savedCount,
                                  playlistCount: playlistCount,
                                  showTooltip: showRailTooltips,
                                ),
                                selectedIcon: _destinationIcon(
                                  item,
                                  selected: true,
                                  savedCount: savedCount,
                                  playlistCount: playlistCount,
                                  showTooltip: showRailTooltips,
                                ),
                                label: Text(item.label),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: Colors.white12,
                    ),
                    Expanded(child: keyedBody),
                  ],
                )
              : keyedBody,
        ),
      ),
    );
  }
}

/// Keeps vertical arrow traversal inside the destination body when the rail is
/// on the left (preventing ArrowUp at the top row from jumping sideways into the
/// rail), while still allowing ArrowLeft to enter the rail.
class _ShellBodyDirectionalFocusAction extends Action<DirectionalFocusIntent> {
  _ShellBodyDirectionalFocusAction({
    required this.bodyScopeNode,
    required this.allowParentLeft,
  });

  final FocusScopeNode bodyScopeNode;
  final bool allowParentLeft;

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
    try {
      current.focusInDirection(intent.direction);
    } finally {
      bodyScopeNode.directionalTraversalEdgeBehavior =
          TraversalEdgeBehavior.stop;
    }
  }
}
