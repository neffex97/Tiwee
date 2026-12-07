import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';

import 'helpers.dart';

Playlist _playlist(String id) => Playlist(
  id: id,
  name: 'List $id',
  url: 'http://example.com/$id.m3u',
  addedAt: DateTime.utc(2026, 12, 5, 10),
  updatedAt: DateTime.utc(2026, 12, 5, 12),
  channelCount: 3,
);

Future<void> _pumpMenu(
  WidgetTester tester, {
  bool expanded = true,
  ValueChanged<AppMenuItem>? onItemTap,
  FakePlaylistRepository? repo,
  AppMenuItem? current,
}) {
  return pumpApp(
    tester,
    AppMenuList(
      expanded: expanded,
      onItemTap: onItemTap ?? (_) {},
      current: current,
    ),
    playlistRepository: repo ?? FakePlaylistRepository(),
    surfaceSize: const Size(400, 900),
  );
}

void main() {
  group('AppMenuItem', () {
    test('groups, labels and icons', () {
      expect(AppMenuItem.topGroup, [
        AppMenuItem.home,
        AppMenuItem.saved,
        AppMenuItem.playlists,
        AppMenuItem.addPlaylist,
      ]);
      expect(AppMenuItem.bottomGroup, [
        AppMenuItem.parental,
        AppMenuItem.sleepTimer,
        AppMenuItem.settings,
      ]);
      expect(AppMenuItem.addPlaylist.label, 'Add playlist');
      expect(AppMenuItem.parental.label, 'Parental control');
      expect(AppMenuItem.sleepTimer.label, 'Sleep timer');
      expect(AppMenuItem.home.icon, Icons.home_outlined);
      expect(AppMenuItem.settings.selectedIcon, Icons.settings);
      for (final item in AppMenuItem.values) {
        expect(item.selectedIcon, isNot(item.icon), reason: item.name);
      }
    });
  });

  group('AppMenuList', () {
    testWidgets('shows the seven labels in order', (tester) async {
      await _pumpMenu(tester);

      final labels = [
        'Home',
        'Saved',
        'Playlists',
        'Add playlist',
        'Parental control',
        'Sleep timer',
        'Settings',
      ];
      double? previousTop;
      for (final label in labels) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: label);
        final top = tester.getTopLeft(finder).dy;
        if (previousTop != null) expect(top, greaterThan(previousTop));
        previousTop = top;
      }
      expect(find.byType(Divider), findsOneWidget);
    });

    testWidgets('without current nothing is selected', (tester) async {
      await _pumpMenu(tester);

      for (final item in AppMenuItem.values) {
        expect(
          tester
              .widget<ListTile>(find.byKey(Key('menu-item-${item.name}')))
              .selected,
          isFalse,
          reason: item.name,
        );
      }
    });

    testWidgets('current marks only that tile selected', (tester) async {
      await _pumpMenu(tester, current: AppMenuItem.addPlaylist);

      for (final item in AppMenuItem.values) {
        expect(
          tester
              .widget<ListTile>(find.byKey(Key('menu-item-${item.name}')))
              .selected,
          item == AppMenuItem.addPlaylist,
          reason: item.name,
        );
      }
    });

    testWidgets('tapping a tile reports the item', (tester) async {
      final tapped = <AppMenuItem>[];
      await _pumpMenu(tester, onItemTap: tapped.add);

      await tester.tap(find.byKey(const Key('menu-item-saved')));
      await tester.pump();

      expect(tapped, [AppMenuItem.saved]);
    });

    testWidgets('badges playlist count only when positive', (tester) async {
      await _pumpMenu(tester);
      expect(find.byType(Badge), findsNothing);
    });

    testWidgets('shows badge with visible playlist count', (tester) async {
      await _pumpMenu(
        tester,
        repo: FakePlaylistRepository(
          initialPlaylists: [_playlist('a'), _playlist('b')],
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('menu-item-playlists')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('menu-item-saved')),
          matching: find.byType(Badge),
        ),
        findsNothing,
      );
    });

    testWidgets('collapsed shows icons with tooltips and no labels', (
      tester,
    ) async {
      await _pumpMenu(tester, expanded: false);

      expect(find.text('Saved'), findsNothing);
      expect(find.byTooltip('Saved'), findsOneWidget);
      expect(find.byTooltip('Sleep timer'), findsOneWidget);
    });
  });
}
