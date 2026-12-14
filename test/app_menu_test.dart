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
  ValueChanged<AppMenuItem>? onItemTap,
  FakePlaylistRepository? repo,
  AppMenuItem? current,
  Widget? header,
}) {
  return pumpApp(
    tester,
    AppMenuList(
      onItemTap: onItemTap ?? (_) {},
      current: current,
      header: header,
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

    testWidgets('selected tile has the purple chip and a purple outline', (
      tester,
    ) async {
      await _pumpMenu(tester, current: AppMenuItem.saved);

      ShapeBorder shapeOf(String name) =>
          tester.widget<ListTile>(find.byKey(Key('menu-item-$name'))).shape!;
      Finder chipOf(String name) => find.descendant(
        of: find.byKey(Key('menu-item-$name')),
        matching: find.byType(DecoratedBox),
      );

      final selected = shapeOf('saved') as RoundedRectangleBorder;
      expect(selected.side.color.a, greaterThan(0));
      expect((shapeOf('home') as RoundedRectangleBorder).side, BorderSide.none);

      // Selected entries swap the dark chip for the brand gradient and the
      // outlined icon for the filled one.
      final selectedChip =
          tester.widget<DecoratedBox>(chipOf('saved').first).decoration
              as BoxDecoration;
      final idleChip =
          tester.widget<DecoratedBox>(chipOf('home').first).decoration
              as BoxDecoration;
      expect(selectedChip.gradient, isNotNull);
      expect(idleChip.gradient, isNull);
      expect(find.byIcon(AppMenuItem.saved.selectedIcon), findsOneWidget);
      expect(find.byIcon(AppMenuItem.saved.icon), findsNothing);
      expect(find.byIcon(AppMenuItem.home.icon), findsOneWidget);
    });

    testWidgets('the header scrolls with the entries above the first one', (
      tester,
    ) async {
      await _pumpMenu(tester, header: const Text('Header here'));

      expect(
        tester.getTopLeft(find.text('Header here')).dy,
        lessThan(tester.getTopLeft(find.text('Home')).dy),
      );
    });

    testWidgets('the count badge sits at the end of the tile', (tester) async {
      await _pumpMenu(
        tester,
        repo: FakePlaylistRepository(initialPlaylists: [_playlist('a')]),
      );

      final tile = tester.getRect(find.byKey(const Key('menu-item-playlists')));
      final badge = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('menu-item-playlists')),
          matching: find.byType(Badge),
        ),
      );
      expect(badge.right, greaterThan(tile.right - 40));
      expect(badge.left, greaterThan(tile.center.dx));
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
  });
}
