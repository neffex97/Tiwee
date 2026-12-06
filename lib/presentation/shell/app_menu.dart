import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/widgets/playlist/add_playlist_dialog.dart';
import 'package:tiwee/presentation/widgets/setting/sleep_timer_picker.dart';

/// Entries of the Kodi-style app menu: the four top-level destinations plus
/// actions that open a dialog, sheet or page instead of switching destination.
enum AppMenuItem {
  home,
  saved,
  playlists,
  addPlaylist,
  parental,
  sleepTimer,
  settings;

  /// Destinations and the add-playlist action.
  static const List<AppMenuItem> topGroup = [
    home,
    saved,
    playlists,
    addPlaylist,
  ];

  /// Utilities and settings, shown below a divider.
  static const List<AppMenuItem> bottomGroup = [parental, sleepTimer, settings];

  /// The shell destination this item selects, or null for action items.
  AppDestination? get destination {
    switch (this) {
      case AppMenuItem.home:
        return AppDestination.home;
      case AppMenuItem.saved:
        return AppDestination.saved;
      case AppMenuItem.playlists:
        return AppDestination.playlists;
      case AppMenuItem.settings:
        return AppDestination.settings;
      case AppMenuItem.addPlaylist:
      case AppMenuItem.parental:
      case AppMenuItem.sleepTimer:
        return null;
    }
  }

  String get label {
    switch (this) {
      case AppMenuItem.home:
        return 'Home';
      case AppMenuItem.saved:
        return 'Saved';
      case AppMenuItem.playlists:
        return 'Playlists';
      case AppMenuItem.addPlaylist:
        return 'Add playlist';
      case AppMenuItem.parental:
        return 'Parental control';
      case AppMenuItem.sleepTimer:
        return 'Sleep timer';
      case AppMenuItem.settings:
        return 'Settings';
    }
  }

  IconData get icon {
    switch (this) {
      case AppMenuItem.addPlaylist:
        return Icons.add_circle_outline;
      case AppMenuItem.parental:
        return Icons.lock_outline;
      case AppMenuItem.sleepTimer:
        return Icons.bedtime_outlined;
      case AppMenuItem.home:
      case AppMenuItem.saved:
      case AppMenuItem.playlists:
      case AppMenuItem.settings:
        return destination!.icon;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppMenuItem.addPlaylist:
        return Icons.add_circle;
      case AppMenuItem.parental:
        return Icons.lock;
      case AppMenuItem.sleepTimer:
        return Icons.bedtime;
      case AppMenuItem.home:
      case AppMenuItem.saved:
      case AppMenuItem.playlists:
      case AppMenuItem.settings:
        return destination!.selectedIcon;
    }
  }
}

/// Performs the action behind [item].
///
/// [context] must outlive any menu or drawer that triggered the call (use the
/// shell's long-lived context), since dialogs and routes are shown through it.
Future<void> activateMenuItem(
  BuildContext context,
  WidgetRef ref,
  AppMenuItem item,
) async {
  final destination = item.destination;
  if (destination != null) {
    ref.read(appDestinationProvider.notifier).select(destination);
    return;
  }
  switch (item) {
    case AppMenuItem.addPlaylist:
      await showAddPlaylistDialog(context, ref);
    case AppMenuItem.parental:
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ParentalControlPage()),
      );
    case AppMenuItem.sleepTimer:
      await showSleepTimerPicker(context, ref);
    case AppMenuItem.home:
    case AppMenuItem.saved:
    case AppMenuItem.playlists:
    case AppMenuItem.settings:
      break;
  }
}

/// The scrollable menu shared by the modal drawer and the side column.
///
/// When [expanded] is false only icons are shown, each with a tooltip and
/// semantics label.
class AppMenuList extends ConsumerStatefulWidget {
  const AppMenuList({
    required this.expanded,
    required this.onItemTap,
    super.key,
  });

  final bool expanded;
  final ValueChanged<AppMenuItem> onItemTap;

  @override
  ConsumerState<AppMenuList> createState() => _AppMenuListState();
}

class _AppMenuListState extends ConsumerState<AppMenuList> {
  /// One per entry, so a long press anywhere on a collapsed tile can show
  /// the label tooltip that otherwise only the 24 px icon would trigger.
  final Map<AppMenuItem, GlobalKey<TooltipState>> _tooltipKeys = {
    for (final item in AppMenuItem.values) item: GlobalKey<TooltipState>(),
  };

  @override
  Widget build(BuildContext context) {
    final expanded = widget.expanded;
    final onItemTap = widget.onItemTap;
    final current = ref.watch(appDestinationProvider);
    final savedCount = ref.watch(favouritesProvider.select((s) => s.length));
    final playlistCount = ref.watch(
      visiblePlaylistsProvider.select((list) => list.length),
    );

    Widget tile(AppMenuItem item) {
      final selected = item.destination == current;
      final count = switch (item) {
        AppMenuItem.saved => savedCount,
        AppMenuItem.playlists => playlistCount,
        _ => 0,
      };
      final icon = Icon(selected ? item.selectedIcon : item.icon);
      final badged = count > 0 ? Badge.count(count: count, child: icon) : icon;
      // Expanded and collapsed tiles have the same widget types down to the
      // ListTile, so flipping [expanded] (the side menu does it on focus)
      // updates the tile in place and a focused tile keeps its focus. Only
      // the leading icon gains a tooltip, and Semantics gains a label, when
      // the label text is not shown.
      return Semantics(
        label: expanded ? null : item.label,
        child: ListTile(
          key: Key('menu-item-${item.name}'),
          selected: selected,
          selectedColor: Colors.white,
          selectedTileColor: context.colors.card,
          iconColor: Colors.white70,
          textColor: Colors.white70,
          // The same start inset in both modes centres the icon in the
          // 72 px side column and keeps it in place when the column expands.
          contentPadding: const EdgeInsetsDirectional.only(start: 24, end: 16),
          leading: expanded
              ? badged
              : Tooltip(
                  key: _tooltipKeys[item],
                  message: item.label,
                  excludeFromSemantics: true,
                  child: badged,
                ),
          title: expanded ? Text(item.label) : null,
          onTap: () => onItemTap(item),
          // Touch has no hover: a long press on any part of a collapsed tile
          // shows its label. Expanded, there is no tooltip to show.
          onLongPress: () =>
              _tooltipKeys[item]?.currentState?.ensureTooltipVisible(),
        ),
      );
    }

    return ListView(
      children: [
        for (final item in AppMenuItem.topGroup) tile(item),
        const Divider(),
        for (final item in AppMenuItem.bottomGroup) tile(item),
      ],
    );
  }
}
