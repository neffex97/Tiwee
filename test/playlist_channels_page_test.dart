import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/widgets/tv_card.dart';

import 'helpers.dart';

const Size _smallPortrait = Size(360, 640);

Playlist _playlist({
  String id = 'p1',
  String name = 'My List',
  String url = 'http://u:secret@example.com/list.m3u?password=secret',
  bool isAdult = false,
}) {
  return Playlist(
    id: id,
    name: name,
    url: url,
    isAdult: isAdult,
    addedAt: DateTime.utc(2026, 12, 5, 10),
    updatedAt: DateTime.utc(2026, 12, 5, 12),
    channelCount: 3,
  );
}

void _expectNoSecretAnywhere(WidgetTester tester, String secret) {
  expect(find.textContaining(secret), findsNothing);
  final root = tester.binding.renderViews.first.debugSemantics;
  if (root != null) {
    void visit(SemanticsNode node) {
      expect(node.label, isNot(contains(secret)));
      expect(node.value, isNot(contains(secret)));
      expect(node.hint, isNot(contains(secret)));
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(root);
  }
}

void main() {
  group('PlaylistChannelsPage', () {
    testWidgets(
      'shows sorted group chips with Ungrouped last, filters by group and search',
      (tester) async {
        final playlist = _playlist();
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialEntries: {
            'p1': const [
              PlaylistEntry(
                name: 'Goal TV',
                url: 'https://example.com/goal.m3u8',
                kind: MediaKind.live,
                group: 'Sports',
              ),
              PlaylistEntry(
                name: 'World News',
                url: 'https://example.com/news.m3u8',
                kind: MediaKind.live,
                group: 'News',
              ),
              PlaylistEntry(
                name: 'Tennis Live',
                url: 'https://example.com/tennis.m3u8',
                kind: MediaKind.live,
                group: 'Sports',
              ),
              PlaylistEntry(
                name: 'Mystery Stream',
                url: 'https://example.com/mystery.m3u8',
                kind: MediaKind.live,
              ),
              PlaylistEntry(
                name: 'Feature Film',
                url: 'https://example.com/movie.mp4',
                kind: MediaKind.movie,
                group: 'Movies',
              ),
            ],
          },
        );

        await pumpApp(
          tester,
          PlaylistChannelsPage(playlist: playlist),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );
        await tester.pumpAndSettle();

        final chipLabels = tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .map((chip) => (chip.label as Text).data)
            .toList();
        expect(chipLabels, ['All', 'News', 'Sports', 'Ungrouped']);

        expect(find.byType(TvCard), findsNWidgets(4));
        expect(find.text('Feature Film'), findsNothing);

        // Tap Sports chip.
        await tester.tap(find.widgetWithText(ChoiceChip, 'Sports'));
        await tester.pumpAndSettle();

        expect(find.byType(TvCard), findsNWidgets(2));
        expect(find.text('Goal TV'), findsOneWidget);
        expect(find.text('Tennis Live'), findsOneWidget);
        expect(find.text('World News'), findsNothing);

        // Search within Sports group.
        await tester.enterText(
          find.byKey(const Key('playlist-channels-search')),
          'ten',
        );
        await tester.pumpAndSettle();

        expect(find.byType(TvCard), findsNWidgets(1));
        expect(find.text('Tennis Live'), findsOneWidget);
        expect(find.text('Goal TV'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('shows empty state when playlist has zero live channels', (
      tester,
    ) async {
      final playlist = _playlist();
      final repo = FakePlaylistRepository(
        initialPlaylists: [playlist],
        initialEntries: {'p1': const []},
      );

      await pumpApp(
        tester,
        PlaylistChannelsPage(playlist: playlist),
        playlistRepository: repo,
        surfaceSize: _smallPortrait,
        wrapInScaffold: false,
      );
      await tester.pumpAndSettle();

      expect(find.byType(TvCard), findsNothing);
      expect(find.text('No live channels in this playlist'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shows error without URL and retries by calling refresh',
      (tester) async {
        final playlist = _playlist();
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialEntries: {
            'p1': const [
              PlaylistEntry(
                name: 'Recovered TV',
                url: 'https://example.com/recovered.m3u8',
                kind: MediaKind.live,
                group: 'News',
              ),
            ],
          },
        )..failingEntryIds.add('p1');

        await pumpApp(
          tester,
          PlaylistChannelsPage(playlist: playlist),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );
        await tester.pumpAndSettle();

        expect(find.text('Could not load playlist cache.'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secret');

        repo.failingEntryIds.remove('p1');
        await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, ['p1']);
        expect(find.text('Recovered TV'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows ApiException message verbatim on initial load and retry failure',
      (tester) async {
        final playlist = _playlist();
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
        )
          ..entryErrors['p1'] = ApiException('No internet connection.')
          ..refreshErrors['p1'] = ApiException('No internet connection.');

        await pumpApp(
          tester,
          PlaylistChannelsPage(playlist: playlist),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );
        await tester.pumpAndSettle();

        expect(find.text('No internet connection.'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, ['p1']);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text('No internet connection.'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'hides adult playlist name and channels immediately on a single pump when parental switch turns off',
      (tester) async {
        setViewSize(tester, _smallPortrait);
        final adultPlaylist = _playlist(
          id: 'adult',
          name: 'Secret Name',
          isAdult: true,
        );
        final repo = FakePlaylistRepository(
          initialPlaylists: [adultPlaylist],
          initialEntries: {
            'adult': const [
              PlaylistEntry(
                name: 'Adult Stream',
                url: 'https://example.com/adult.m3u8',
                kind: MediaKind.live,
                group: 'Adult',
              ),
            ],
          },
        );
        final prefs = await mockPreferences({'allow_adult_channels': true});
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            playlistRepositoryProvider.overrideWithValue(repo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: PlaylistChannelsPage(playlist: adultPlaylist),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Secret Name'), findsOneWidget);
        expect(find.byType(TvCard), findsOneWidget);
        expect(find.text('Adult Stream'), findsOneWidget);

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: false);
        await tester.pump();

        expect(find.text('Secret Name'), findsNothing);
        expect(find.text('Playlist'), findsOneWidget);
        expect(
          find.text('This playlist is hidden by parental controls.'),
          findsOneWidget,
        );
        expect(find.byType(TvCard), findsNothing);
        expect(find.text('Adult Stream'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('tapping a playlist row in PlaylistsPage opens its channels', (
      tester,
    ) async {
      final playlist = _playlist(name: 'Tap Target');
      final repo = FakePlaylistRepository(
        initialPlaylists: [playlist],
        initialEntries: {
          'p1': const [
            PlaylistEntry(
              name: 'Opened Channel',
              url: 'https://example.com/opened.m3u8',
              kind: MediaKind.live,
            ),
          ],
        },
      );

      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: _smallPortrait,
        wrapInScaffold: false,
      );

      await tester.tap(find.text('Tap Target'));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistChannelsPage), findsOneWidget);
      expect(find.text('Opened Channel'), findsOneWidget);
    });
  });
}
