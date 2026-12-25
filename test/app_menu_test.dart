import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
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
      // Four rows, then three tiles side by side.
      final spots = [
        for (final label in labels) tester.getCenter(find.text(label)),
      ];
      for (var i = 1; i < 4; i++) {
        expect(spots[i].dy, greaterThan(spots[i - 1].dy), reason: labels[i]);
      }
      expect(spots[4].dy, greaterThan(spots[3].dy));
      expect(spots[4].dx, lessThan(spots[5].dx));
      expect(spots[5].dx, lessThan(spots[6].dx));
      expect(find.byType(Divider), findsOneWidget);
    });

    testWidgets('without current nothing is selected', (tester) async {
      await _pumpMenu(tester);

      for (final item in AppMenuItem.values) {
        expect(
          tester
              .widget<AppMenuEntry>(find.byKey(Key('menu-item-${item.name}')))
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
              .widget<AppMenuEntry>(find.byKey(Key('menu-item-${item.name}')))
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

    testWidgets('the selected entry shows its filled icon', (tester) async {
      await _pumpMenu(tester, current: AppMenuItem.saved);

      expect(find.byIcon(AppMenuItem.saved.selectedIcon), findsOneWidget);
      expect(find.byIcon(AppMenuItem.saved.icon), findsNothing);
      expect(find.byIcon(AppMenuItem.home.icon), findsOneWidget);
    });

    testWidgets('says whether the sleep timer is on', (tester) async {
      await _pumpMenu(tester);
      final entry = find.byKey(const Key('menu-item-sleepTimer'));
      Finder inside(Pattern text) =>
          find.descendant(of: entry, matching: find.textContaining(text));
      expect(inside('Off'), findsOneWidget);

      final timer = ProviderScope.containerOf(
        tester.element(entry),
      ).read(sleepTimerProvider.notifier)..start(const Duration(minutes: 30));
      await tester.pump();
      expect(inside('until'), findsOneWidget);
      expect(inside('Off'), findsNothing);
      timer.cancel();
      await tester.pump();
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
