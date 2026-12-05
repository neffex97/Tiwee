import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/window_class.dart';

/// Viewport height threshold below which the navigation rail collapses to
/// icon-only with tooltips so short landscape windows keep vertical room.
const double _kShortWindowMaxHeight = 480;

/// Adaptive navigation shell hosting the four top-level destinations.
///
/// Renders a bottom [NavigationBar] at [WindowClass.compact] and a
/// [NavigationRail] at [WindowClass.medium] / [WindowClass.expanded], while
/// keeping the destination body under one [GlobalKey] so crossing width
/// breakpoints preserves scroll position, focus, and page state.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final GlobalKey _bodyKey = GlobalKey();

  void _selectDestination(int index) {
    ref.read(appDestinationProvider.notifier).select(
          AppDestination.values[index],
        );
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
        if (currentChild != null) currentChild,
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
    final showRail = windowClass != WindowClass.compact;
    final isShort = size.height < _kShortWindowMaxHeight;
    final isExtended =
        showRail && !isShort && windowClass == WindowClass.expanded;
    final railLabelType = isShort || isExtended
        ? NavigationRailLabelType.none
        : NavigationRailLabelType.all;
    final showRailTooltips = isShort;

    final body = SafeArea(
      left: !showRail,
      bottom: showRail,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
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
    );

    final keyedBody = FocusTraversalOrder(
      order: const NumericFocusOrder(1),
      child: KeyedSubtree(key: _bodyKey, child: body),
    );

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Scaffold(
        bottomNavigationBar: showRail
            ? null
            : FocusTraversalOrder(
                order: const NumericFocusOrder(0),
                child: NavigationBar(
                  key: const Key('app-shell-navigation-bar'),
                  backgroundColor: context.colors.card,
                  selectedIndex: destination.index,
                  onDestinationSelected: _selectDestination,
                  destinations: [
                    for (final item in AppDestination.values)
                      NavigationDestination(
                        icon: _destinationIcon(
                          item,
                          selected: false,
                          savedCount: savedCount,
                          playlistCount: playlistCount,
                          showTooltip: false,
                        ),
                        selectedIcon: _destinationIcon(
                          item,
                          selected: true,
                          savedCount: savedCount,
                          playlistCount: playlistCount,
                          showTooltip: false,
                        ),
                        label: item.label,
                      ),
                  ],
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
