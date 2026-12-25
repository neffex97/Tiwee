import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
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

/// The entries of the drawer: the destinations as rows, like the shortcuts on
/// Home, and the utilities as three small tiles below, like the tiles of the
/// settings screen. [header] scrolls with them, so short windows keep every
/// entry reachable.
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
    final sleepsAt = ref.watch(sleepTimerProvider.select((it) => it.endsAt));

    AppMenuEntry entry(AppMenuItem item) => AppMenuEntry(
      key: Key('menu-item-${item.name}'),
      item: item,
      selected: item == current,
      // A remote starts where the user is.
      autofocus: item == (current ?? AppMenuItem.home),
      asTile: AppMenuItem.bottomGroup.contains(item),
      count: switch (item) {
        AppMenuItem.saved => savedCount,
        AppMenuItem.playlists => playlistCount,
        _ => 0,
      },
      status: item == AppMenuItem.sleepTimer
          ? (sleepsAt == null
                ? 'Off'
                : 'until ${DateFormat.jm().format(sleepsAt)}')
          : null,
      active: item == AppMenuItem.sleepTimer && sleepsAt != null,
      onTap: () => onItemTap(item),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 2,
              children: AppMenuItem.topGroup.map(entry).toList(),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Divider(height: 1, color: Colors.white12),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              spacing: 8,
              children: [
                for (final item in AppMenuItem.bottomGroup)
                  Expanded(child: entry(item)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One entry of [AppMenuList]: a row, or a small tile when [asTile].
class AppMenuEntry extends StatelessWidget {
  const AppMenuEntry({
    required this.item,
    required this.selected,
    required this.onTap,
    this.asTile = false,
    this.autofocus = false,
    this.count = 0,
    this.status,
    this.active = false,
    super.key,
  });

  final AppMenuItem item;

  /// Whether this is the page being shown.
  final bool selected;
  final VoidCallback onTap;
  final bool asTile;
  final bool autofocus;

  /// Shown at the end of a row when positive.
  final int count;

  /// A second line on a tile, green while [active].
  final String? status;
  final bool active;

  static const double _rowHeight = 48;
  static const double _tileHeight = 78;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: FocusableTile(
        autofocus: autofocus,
        borderRadius: 16,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? kPurple.withValues(alpha: 0.18)
                : asTile
                ? context.colors.card
                : null,
          ),
          child: asTile ? _tile() : _row(),
        ),
      ),
    );
  }

  Widget _row() {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, end: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _rowHeight),
        child: Row(
          children: [
            _IconSquare(
              icon: selected ? item.selectedIcon : item.icon,
              selected: selected,
            ),
            const SizedBox(width: 12),
            // One line: a long label scales down instead of wrapping.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
            if (count > 0)
              Badge.count(
                count: count,
                backgroundColor: Colors.white12,
                textColor: Colors.white70,
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile() {
    return SizedBox(
      height: _tileHeight,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected || active ? item.selectedIcon : item.icon,
                size: 22,
                color: active ? Colors.green : Colors.white70,
              ),
              const SizedBox(height: 6),
              Text(
                item.label,
                maxLines: 1,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              if (status case final status?)
                Text(
                  status,
                  maxLines: 1,
                  style: TextStyle(
                    color: active ? Colors.green : Colors.white38,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The icon of a row on a rounded square, as on Home's shortcuts; the logo's
/// violet when selected.
class _IconSquare extends StatelessWidget {
  const _IconSquare({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: selected
              ? const [Color(0xffAB6DF4), Color(0xff8B46EA)]
              : const [Color(0x24FFFFFF), Color(0x38FFFFFF)],
        ),
      ),
      child: SizedBox.square(
        dimension: 36,
        child: Icon(
          icon,
          size: 20,
          color: selected ? Colors.white : Colors.white70,
        ),
      ),
    );
  }
}
