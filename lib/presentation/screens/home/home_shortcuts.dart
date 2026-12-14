import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';

/// Width of the shortcut column on wide windows, its end padding included.
///
/// Kept narrow so a 600 wide window still fits three card columns beside it:
/// the grid picks `ceil(width / 220)` columns, so 600 - 130 - 20 = 450 gives 3
/// where 440 or less would give 2.
const double kHomeShortcutsColumnWidth = 130;

/// The hub's quick links: All channels, Saved, Playlists, Add playlist and
/// Settings, keyed `home-shortcut-<all|saved|playlists|add|settings>`.
///
/// [Axis.vertical] is the column right of the card grid on wide windows,
/// [Axis.horizontal] the row of chips above it on phones; both scroll when
/// they do not fit. Saved and Playlists carry the same counts as the drawer.
class HomeShortcuts extends ConsumerWidget {
  const HomeShortcuts({required this.axis, super.key});

  final Axis axis;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedCount = ref.watch(favouritesProvider.select((s) => s.length));
    final playlistCount = ref.watch(
      visiblePlaylistsProvider.select((list) => list.length),
    );

    // Saved, Playlists, Add playlist and Settings do what their drawer
    // entries do.
    _Shortcut fromMenu(String name, AppMenuItem entry, {int count = 0}) =>
        _Shortcut(
          name: name,
          label: entry.label,
          icon: entry.icon,
          count: count,
          onTap: () => openMenuItem(context, ref, entry),
        );

    final shortcuts = [
      _Shortcut(
        name: 'all',
        label: 'All',
        icon: Icons.live_tv_rounded,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const AllChannelsPage()),
        ),
      ),
      fromMenu('saved', AppMenuItem.saved, count: savedCount),
      fromMenu('playlists', AppMenuItem.playlists, count: playlistCount),
      fromMenu('add', AppMenuItem.addPlaylist),
      fromMenu('settings', AppMenuItem.settings),
    ];

    if (axis == Axis.horizontal) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Row(
          children: [
            for (var i = 0; i < shortcuts.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _ShortcutChip(shortcut: shortcuts[i]),
            ],
          ],
        ),
      );
    }

    final isShort = MediaQuery.sizeOf(context).height < 480;
    final verticalPadding = isShort ? 8.0 : 20.0;
    return SizedBox(
      width: kHomeShortcutsColumnWidth,
      child: SingleChildScrollView(
        // The page's SafeArea leaves the bottom inset to its scrollers, so the
        // last shortcut can scroll clear of the home indicator.
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          verticalPadding,
          10,
          verticalPadding + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shortcuts.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ShortcutTile(shortcut: shortcuts[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _Shortcut {
  const _Shortcut({
    required this.name,
    required this.label,
    required this.icon,
    required this.onTap,
    this.count = 0,
  });

  final String name;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// Shown as a badge on the icon when positive.
  final int count;

  Key get key => Key('home-shortcut-$name');

  Widget badgedIcon(double size) {
    final glyph = Icon(icon, size: size, color: Colors.white70);
    return count > 0 ? Badge.count(count: count, child: glyph) : glyph;
  }
}

/// A square-ish tile of the vertical column: icon over a label.
class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut});

  final _Shortcut shortcut;

  @override
  Widget build(BuildContext context) {
    return FocusableTile(
      key: shortcut.key,
      borderRadius: 18,
      semanticLabel: shortcut.label,
      onTap: shortcut.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.card,
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(child: shortcut.badgedIcon(20)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                shortcut.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A pill of the horizontal row: icon beside a label.
class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({required this.shortcut});

  final _Shortcut shortcut;

  @override
  Widget build(BuildContext context) {
    return FocusableTile(
      key: shortcut.key,
      semanticLabel: shortcut.label,
      onTap: shortcut.onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              shortcut.badgedIcon(20),
              const SizedBox(width: 8),
              Text(
                shortcut.label,
                maxLines: 1,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
