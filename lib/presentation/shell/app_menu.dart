import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/widgets/playlist/add_playlist_dialog.dart';
import 'package:tiwee/presentation/widgets/setting/sleep_timer_picker.dart';

/// Entries of the app drawer: Home and the pages pushed over it (Saved,
/// Playlists, Settings), plus actions that open a dialog, sheet or page over
/// the current screen.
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
      case AppMenuItem.home:
        return Icons.home_outlined;
      case AppMenuItem.saved:
        return Icons.star_border_rounded;
      case AppMenuItem.playlists:
        return Icons.playlist_play_outlined;
      case AppMenuItem.addPlaylist:
        return Icons.add_circle_outline;
      case AppMenuItem.parental:
        return Icons.lock_outline;
      case AppMenuItem.sleepTimer:
        return Icons.bedtime_outlined;
      case AppMenuItem.settings:
        return Icons.settings_outlined;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppMenuItem.home:
        return Icons.home;
      case AppMenuItem.saved:
        return Icons.star_rounded;
      case AppMenuItem.playlists:
        return Icons.playlist_play;
      case AppMenuItem.addPlaylist:
        return Icons.add_circle;
      case AppMenuItem.parental:
        return Icons.lock;
      case AppMenuItem.sleepTimer:
        return Icons.bedtime;
      case AppMenuItem.settings:
        return Icons.settings;
    }
  }
}

/// Opens [item] from the modal drawer: destinations replace the navigation
/// stack, actions open on top of the current page.
///
/// Home pops back to the first route; Saved, Playlists and Settings pop back
/// to it and push their page, so the stack is never deeper than
/// `[Home, page]`. Add playlist, Parental control and Sleep timer leave the
/// current page in place.
///
/// [context] must outlive the drawer that triggered the call (use the
/// caller's context, not the drawer's). The navigator is captured before
/// popping, since the page [context] belongs to may itself be popped.
Future<void> openMenuItem(
  BuildContext context,
  WidgetRef ref,
  AppMenuItem item,
) async {
  switch (item) {
    case AppMenuItem.home:
      Navigator.of(context).popUntil((route) => route.isFirst);
    case AppMenuItem.saved:
      await _openOverHome(context, const SavedChannelsPage());
    case AppMenuItem.playlists:
      await _openOverHome(context, const PlaylistsPage());
    case AppMenuItem.settings:
      await _openOverHome(context, const SettingsPage());
    case AppMenuItem.addPlaylist:
      await showAddPlaylistDialog(context, ref);
    case AppMenuItem.parental:
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ParentalControlPage()),
      );
    case AppMenuItem.sleepTimer:
      await showSleepTimerPicker(context, ref);
  }
}

/// Pops back to the first route (Home), then pushes [page] over it.
Future<void> _openOverHome(BuildContext context, Widget page) {
  final navigator = Navigator.of(context)
    ..popUntil((route) => route.isFirst);
  return navigator.push<void>(MaterialPageRoute<void>(builder: (_) => page));
}

/// The scrollable list of [AppMenuItem]s shown in the drawer.
class AppMenuList extends ConsumerWidget {
  const AppMenuList({required this.onItemTap, this.current, super.key});

  final ValueChanged<AppMenuItem> onItemTap;

  /// The entry of the page being shown, marked selected. When null nothing is
  /// selected.
  final AppMenuItem? current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedCount = ref.watch(favouritesProvider.select((s) => s.length));
    final playlistCount = ref.watch(
      visiblePlaylistsProvider.select((list) => list.length),
    );

    Widget tile(AppMenuItem item) {
      final selected = item == current;
      final count = switch (item) {
        AppMenuItem.saved => savedCount,
        AppMenuItem.playlists => playlistCount,
        _ => 0,
      };
      final icon = Icon(selected ? item.selectedIcon : item.icon);
      return ListTile(
        key: Key('menu-item-${item.name}'),
        selected: selected,
        selectedColor: Colors.white,
        selectedTileColor: context.colors.card,
        iconColor: Colors.white70,
        textColor: Colors.white70,
        contentPadding: const EdgeInsetsDirectional.only(start: 24, end: 16),
        leading: count > 0 ? Badge.count(count: count, child: icon) : icon,
        title: Text(item.label),
        onTap: () => onItemTap(item),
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
