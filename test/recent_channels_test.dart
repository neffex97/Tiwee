import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/playlist_channel_mapper.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/player.dart';
import 'package:tiwee/presentation/screens/home/recent_channels_page.dart';
import 'package:tiwee/presentation/widgets/channel_player.dart';

import 'fake_player_platform.dart';
import 'helpers.dart';

const String _key = 'recent_channel_ids';

const PlaylistEntry _entry = PlaylistEntry(
  name: 'Mine',
  url: 'https://stream.example.com/mine.m3u8',
  kind: MediaKind.live,
);

Playlist _playlist({bool isAdult = false}) => Playlist(
  id: 'p1',
  name: 'List',
  url: 'https://example.com/list.m3u',
  isAdult: isAdult,
  addedAt: DateTime.utc(2026, 12, 25),
  updatedAt: DateTime.utc(2026, 12, 25),
  channelCount: 1,
);

/// The names on the Recent list, once it has loaded.
Future<List<String>> _names(ProviderContainer container) async {
  final sub = container.listen(recentChannelsProvider, (_, _) {});
  for (var i = 0; i < 20 && sub.read().isLoading; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  final names = [for (final channel in sub.read().requireValue) channel.name];
  sub.close();
  return names;
}

Future<void> _pumpPage(
  WidgetTester tester,
  SharedPreferences preferences,
) async {
  await pumpApp(
    tester,
    const RecentChannelsPage(),
    surfaceSize: const Size(874, 402),
    preferences: preferences,
    channelRepository: FakeChannelRepository([
      fakeChannel('Alpha', 'US'),
      fakeChannel('Bravo', 'US'),
    ]),
    playlistRepository: FakePlaylistRepository(),
    wrapInScaffold: false,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('recent channels', () {
    test('are kept newest first, once each, and survive a restart', () async {
      final container = await testContainer();
      final recents = container.read(recentChannelIdsProvider.notifier);
      for (final id in ['a', 'b', 'c', 'a']) {
        recents.add(id);
      }

      expect(container.read(recentChannelIdsProvider), ['a', 'c', 'b']);
      expect(container.read(preferencesStoreProvider).recentChannelIds(), [
        'a',
        'c',
        'b',
      ]);
    });

    test('stop at 20', () async {
      final container = await testContainer();
      final recents = container.read(recentChannelIdsProvider.notifier);
      for (var i = 1; i <= 25; i++) {
        recents.add('$i');
      }

      final ids = container.read(recentChannelIdsProvider);
      expect(ids, hasLength(20));
      expect(ids.first, '25');
      expect(ids.last, '6');
    });

    test('mix catalog and playlist channels in the order watched', () async {
      final container = await testContainer(
        values: {
          _key: ['Bravo', entryToChannel('p1', _entry).id, 'Alpha'],
        },
        channelRepository: FakeChannelRepository([
          fakeChannel('Alpha', 'US'),
          fakeChannel('Bravo', 'US'),
        ]),
        playlistRepository: FakePlaylistRepository(
          initialPlaylists: [_playlist()],
          initialEntries: const {
            'p1': [_entry],
          },
        ),
      );

      expect(await _names(container), ['Bravo', 'Mine', 'Alpha']);
    });

    test('leave out channels that parental control hides', () async {
      final container = await testContainer(
        values: {
          _key: [entryToChannel('p1', _entry).id],
        },
        playlistRepository: FakePlaylistRepository(
          initialPlaylists: [_playlist(isAdult: true)],
          initialEntries: const {
            'p1': [_entry],
          },
        ),
      );
      expect(await _names(container), isEmpty);

      container
          .read(parentalSettingsProvider.notifier)
          .setAllowAdultChannels(allow: true);
      expect(await _names(container), ['Mine']);
    });

    test('of a removed playlist are forgotten', () async {
      final container = await testContainer(
        values: {
          _key: [entryToChannel('p1', _entry).id, 'Alpha'],
        },
        playlistRepository: FakePlaylistRepository(
          initialPlaylists: [_playlist()],
        ),
      );

      await container.read(playlistsProvider.notifier).remove('p1');

      expect(container.read(recentChannelIdsProvider), ['Alpha']);
    });
  });

  testWidgets('opening a channel puts it on the list', (tester) async {
    registerFakePlayer();
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            TextButton(
              onPressed: () =>
                  launchChannelPlayer(context, fakeChannel('Alpha', 'US')),
              child: const Text('Open'),
            ),
            TextButton(
              onPressed: () => launchChannelPlayer(
                context,
                const ChannelEntity(
                  id: 'Broken',
                  name: 'Broken',
                  altNames: [],
                  country: 'US',
                  categories: [],
                  isNsfw: false,
                ),
              ),
              child: const Text('Open broken'),
            ),
          ],
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.text('Open')),
    );

    // A channel without a stream was never watched.
    await tester.tap(find.text('Open broken'));
    await tester.pump();
    expect(container.read(recentChannelIdsProvider), isEmpty);

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(Player), findsOneWidget);
    expect(container.read(recentChannelIdsProvider), ['Alpha']);
  });

  group('RecentChannelsPage', () {
    testWidgets('explains itself while nothing has been watched', (
      tester,
    ) async {
      await _pumpPage(tester, await mockPreferences());

      expect(find.text('Nothing watched yet'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
    });

    testWidgets('lists the channels and clears them after asking', (
      tester,
    ) async {
      final preferences = await mockPreferences({
        _key: ['Bravo', 'Alpha'],
      });
      await _pumpPage(tester, preferences);

      expect(
        tester.getTopLeft(find.text('Bravo')).dx,
        lessThan(tester.getTopLeft(find.text('Alpha')).dx),
      );

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Bravo'), findsOneWidget);

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove all'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing watched yet'), findsOneWidget);
      expect(preferences.getStringList(_key), isEmpty);
    });
  });
}
