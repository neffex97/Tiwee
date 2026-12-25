import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/recent_channels_page.dart';
import 'package:tiwee/presentation/screens/multi_screen/multi_screen_page.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/four_square_glyph.dart';

/// Width of the shortcut column on wide windows, its end padding included.
///
/// Kept narrow so a 600 wide window still fits three card columns beside it:
/// the grid picks `ceil(width / 220)` columns, so 600 - 130 - 20 = 450 gives 3
/// where 440 or less would give 2.
const double kHomeShortcutsColumnWidth = 130;

/// The column width once the hub is at least [kHomeShortcutsWideFrom] wide:
/// room for bigger icon squares and one-line labels, while 1280 - 158 - 20 =
/// 1102 still gives the grid 6 columns there.
const double kHomeShortcutsWideColumnWidth = 158;
const double kHomeShortcutsWideFrom = 660;

/// The hub's quick links: Multi-Screen, All channels and Settings from the
/// design, with Saved and Recent before Settings, keyed
/// `home-shortcut-<multi|all|saved|recent|settings>`. Playlists and Add
/// playlist are in the drawer.
///
/// [Axis.vertical] is the column right of the card grid on wide windows,
/// [Axis.horizontal] the row of chips above it on phones; both scroll when
/// they do not fit.
class HomeShortcuts extends ConsumerWidget {
  const HomeShortcuts({required this.axis, this.wide = true, super.key});

  final Axis axis;

  /// Whether the vertical column has [kHomeShortcutsWideColumnWidth] to use.
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shortcuts = [
      _Shortcut(
        name: 'multi',
        label: 'Multi-Screen',
        glyph: (size) => FourSquareGlyph(size: size),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const MultiScreenPage()),
        ),
      ),
      _Shortcut(
        name: 'all',
        label: 'All',
        glyph: _iconGlyph(Icons.play_circle_filled_rounded),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const AllChannelsPage()),
        ),
      ),
      _Shortcut(
        name: 'saved',
        label: AppMenuItem.saved.label,
        glyph: _iconGlyph(Icons.star_rounded),
        // The same as the drawer's Saved entry.
        onTap: () => openMenuItem(context, ref, AppMenuItem.saved),
      ),
      _Shortcut(
        name: 'recent',
        label: 'Recent',
        glyph: _iconGlyph(Icons.history_rounded),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const RecentChannelsPage()),
        ),
      ),
      _Shortcut(
        name: 'settings',
        label: AppMenuItem.settings.label,
        glyph: _iconGlyph(Icons.settings_rounded),
        // The same as the drawer's Settings entry.
        onTap: () => openMenuItem(context, ref, AppMenuItem.settings),
      ),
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
    // The first square starts level with the first row of cards: the grid's
    // padding, its top gap and the card padding (see Menu).
    final topPadding = isShort ? 18.0 : 50.0;
    final bottomPadding = isShort ? 8.0 : 20.0;
    return SizedBox(
      width: wide ? kHomeShortcutsWideColumnWidth : kHomeShortcutsColumnWidth,
      child: SingleChildScrollView(
        // The page's SafeArea leaves the bottom inset to its scrollers, so the
        // last shortcut can scroll clear of the home indicator.
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          topPadding,
          wide ? 6 : 10,
          bottomPadding + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shortcuts.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ShortcutTile(shortcut: shortcuts[i], wide: wide),
            ],
          ],
        ),
      ),
    );
  }
}

Widget Function(double size) _iconGlyph(IconData icon) =>
    (size) => Icon(icon, size: size, color: Colors.white70);

class _Shortcut {
  const _Shortcut({
    required this.name,
    required this.label,
    required this.glyph,
    required this.onTap,
  });

  final String name;
  final String label;
  final Widget Function(double size) glyph;
  final VoidCallback onTap;

  Key get key => Key('home-shortcut-$name');
}

/// A row of the vertical column: an icon on a rounded square, then its label.
class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut, required this.wide});

  final _Shortcut shortcut;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final size = wide ? 48.0 : 40.0;
    return FocusableTile(
      key: shortcut.key,
      borderRadius: size * 0.36,
      semanticLabel: shortcut.label,
      onTap: shortcut.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * 0.36),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x24FFFFFF), Color(0x38FFFFFF)],
                ),
              ),
              child: SizedBox.square(
                dimension: size,
                child: Center(child: shortcut.glyph(wide ? 24 : 20)),
              ),
            ),
            SizedBox(width: wide ? 12 : 8),
            Expanded(
              child: Text(
                shortcut.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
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
              shortcut.glyph(20),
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
