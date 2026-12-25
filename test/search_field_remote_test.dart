import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';

import 'helpers.dart';

/// A TV remote reaches a search field and must be able to leave it again.
Future<void> _expectArrowsLeaveSearch(WidgetTester tester) async {
  Future<void> press(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  bool inSearch() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TextField>() !=
      null;

  final field = find.byType(TextField);
  await tester.tap(field);
  await tester.pumpAndSettle();
  expect(inSearch(), isTrue);

  await press(LogicalKeyboardKey.arrowDown);
  expect(inSearch(), isFalse, reason: 'Down stays in the field');
  expect(
    FocusManager.instance.primaryFocus!.rect.top,
    greaterThanOrEqualTo(tester.getRect(field).bottom),
  );

  await press(LogicalKeyboardKey.arrowUp);
  expect(inSearch(), isTrue, reason: 'Up does not come back to the field');
  await press(LogicalKeyboardKey.arrowUp);
  expect(inSearch(), isFalse, reason: 'Up stays in the field');
}

void main() {
  testWidgets('All Channels: the arrows move on from the search field', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const AllChannelsPage(),
      wrapInScaffold: false,
      surfaceSize: const Size(1280, 720),
      channelRepository: FakeChannelRepository([
        fakeChannel('Alpha', 'US'),
        fakeChannel('Bravo', 'US'),
      ]),
      playlistRepository: FakePlaylistRepository(),
    );
    await tester.pumpAndSettle();

    await _expectArrowsLeaveSearch(tester);
  });

  testWidgets('a playlist: the arrows move on from the search field', (
    tester,
  ) async {
    final playlist = Playlist(
      id: 'one',
      name: 'My list',
      url: 'https://p.example/list.m3u',
      addedAt: DateTime(2026),
    );
    await pumpApp(
      tester,
      PlaylistChannelsPage(playlist: playlist),
      wrapInScaffold: false,
      surfaceSize: const Size(1280, 720),
      channelRepository: FakeChannelRepository(const []),
      playlistRepository: FakePlaylistRepository(
        initialPlaylists: [playlist],
        initialEntries: const {
          'one': [
            PlaylistEntry(
              name: 'Playlist News',
              url: 'https://p.example/news.m3u8',
              kind: MediaKind.live,
            ),
          ],
        },
      ),
    );
    await tester.pumpAndSettle();

    await _expectArrowsLeaveSearch(tester);
  });
}
