import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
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
  final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
  return navigator.push<void>(MaterialPageRoute<void>(builder: (_) => page));
}

/// The scrollable list of [AppMenuItem]s shown in the drawer.
///
/// Each entry is a rounded card with a round icon chip, like the shortcut
/// chips on Home; the selected one is tinted purple. [header] scrolls with
/// the entries so short windows keep every entry reachable.
class AppMenuList extends ConsumerWidget {
  const AppMenuList({
    required this.onItemTap,
    this.current,
    this.header,
    super.key,
  });

  final ValueChanged<AppMenuItem> onItemTap;

  /// The entry of the page being shown, marked selected. When null nothing is
  /// selected.
  final AppMenuItem? current;

  /// Shown above the entries.
  final Widget? header;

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
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: ListTile(
          key: Key('menu-item-${item.name}'),
          selected: selected,
          selectedColor: Colors.white,
          selectedTileColor: kPurple.withValues(alpha: 0.16),
          tileColor: context.colors.card,
          textColor: Colors.white70,
          focusColor: Colors.white12,
          visualDensity: const VisualDensity(vertical: -1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: selected
                ? BorderSide(color: kPurple.withValues(alpha: 0.7))
                : BorderSide.none,
          ),
          contentPadding: const EdgeInsetsDirectional.only(start: 10, end: 12),
          horizontalTitleGap: 12,
          minLeadingWidth: 36,
          leading: _IconChip(
            icon: selected ? item.selectedIcon : item.icon,
            selected: selected,
          ),
          // One line: a long label scales down a little instead of wrapping.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              item.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          trailing: count > 0
              ? Badge.count(
                  count: count,
                  backgroundColor: kPurple,
                  textColor: Colors.white,
                )
              : null,
          onTap: () => onItemTap(item),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        ?header,
        for (final item in AppMenuItem.topGroup) tile(item),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Divider(height: 1, color: Colors.white12),
        ),
        for (final item in AppMenuItem.bottomGroup) tile(item),
      ],
    );
  }
}

/// The round icon chip of a menu entry: dark with a soft icon, or the brand
/// purple gradient with a white icon when selected.
class _IconChip extends StatelessWidget {
  const _IconChip({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? null : context.colors.background,
        gradient: selected
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff6A359C), Color(0xff9969C7)],
              )
            : null,
      ),
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(
          icon,
          size: 19,
          color: selected ? Colors.white : Colors.white70,
        ),
      ),
    );
  }
}
