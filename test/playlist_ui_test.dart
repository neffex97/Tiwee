import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';

import 'helpers.dart';

const Size _smallPortrait = Size(360, 640);

Playlist _samplePlaylist({
  String id = 'p1',
  String name = 'My IPTV',
  String url = 'http://u:secret@example.com/list.m3u?password=secret',
  bool isAdult = false,
  int channelCount = 5,
  DateTime? updatedAt,
}) {
  return Playlist(
    id: id,
    name: name,
    url: url,
    isAdult: isAdult,
    addedAt: DateTime.utc(2026, 12, 5, 10),
    updatedAt: updatedAt ?? DateTime.utc(2026, 12, 5, 12),
    channelCount: channelCount,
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

class _MenuChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      const [
        ChannelEntity(
          id: 'Alpha.us',
          name: 'Alpha',
          altNames: [],
          country: 'US',
          categories: ['news'],
          isNsfw: false,
          streams: [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
        ),
      ];

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

class _MenuCategoryRepository implements ICategoryRepository {
  @override
  Future<List<CategoryEntity>> getCategories() async => const [
        CategoryEntity(id: 'news', name: 'News'),
      ];

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  Future<void> refresh() async {}
}

class _PendingChannelRepository implements IChannelRepository {
  final Completer<List<ChannelEntity>> _completer =
      Completer<List<ChannelEntity>>();

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) =>
      _completer.future;

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

class _FailingChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    throw ApiException('No internet connection.');
  }

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

void main() {
  group('PlaylistsPage', () {
    testWidgets('shows empty state with explanation and add button', (
      tester,
    ) async {
      final repo = FakePlaylistRepository();

      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: _smallPortrait,
        wrapInScaffold: false,
      );

      expect(find.textContaining('Add a playlist'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add playlist'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'lists playlist name, host only, and channel count without exposing credentials',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'Home List', channelCount: 12),
          ],
        )..failingEntryIds.add('p1');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        expect(find.text('Home List'), findsOneWidget);
        expect(find.textContaining('example.com'), findsOneWidget);
        expect(find.textContaining('12 channels'), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secret');
        expect(repo.entriesCalls, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'add dialog validates empty and non-http URLs without calling repository',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(find.textContaining('URL'), findsWidgets);
        expect(repo.addCalls, isEmpty);

        final urlField = find.byKey(const Key('add-playlist-url-field'));
        await tester.enterText(urlField, 'ftp://x');
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(
          find.text('Enter an http or https URL with a valid host.'),
          findsOneWidget,
        );
        expect(repo.addCalls, isEmpty);

        await tester.enterText(urlField, 'http://');
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(repo.addCalls, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'add dialog shows PlaylistException and stays open on failure',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = const PlaylistException(
            'This does not look like an M3U playlist.',
          );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'Broken List',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/not-m3u.html',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(
          find.text('This does not look like an M3U playlist.'),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(repo.playlists(), isEmpty);
      },
    );

    testWidgets(
      'add dialog shows ApiException message verbatim and stays open on failure',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = ApiException('No internet connection.');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(find.text('No internet connection.'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(repo.playlists(), isEmpty);
      },
    );

    testWidgets(
      'add dialog hides raw details for unexpected errors and never leaks URL',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = Exception(
            'DioException for https://user:secret@example.com/list.m3u',
          );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not add this playlist right now.'),
          findsOneWidget,
        );
        _expectNoSecretAnywhere(tester, 'secret');
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets(
      'add dialog shows loading indicator while adding, passes isAdult, and lists playlist on success',
      (tester) async {
        final completer = Completer<Playlist>();
        final repo = FakePlaylistRepository()
          ..onAdd = ({
            required String name,
            required String url,
            required bool isAdult,
          }) =>
              completer.future;

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'Late Night',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://late.example.com/list.m3u',
        );
        await tester.tap(find.text('Contains adult content'));
        await tester.pump();

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        final loader = tester.widget<LottieBuilder>(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.byType(LottieBuilder),
          ),
        );
        expect(
          (loader.lottie as AssetLottie).assetName,
          'assets/animation/loading.json',
        );
        final cancelButton = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Cancel'),
        );
        expect(cancelButton.onPressed, isNull);

        expect(repo.addCalls.single.name, 'Late Night');
        expect(repo.addCalls.single.url, 'https://late.example.com/list.m3u');
        expect(repo.addCalls.single.isAdult, isTrue);

        // Complete with a non-adult playlist so it is visible when parental
        // switch is off in this test.
        final created = _samplePlaylist(
          id: 'added_1',
          name: 'Late Night',
          url: 'https://late.example.com/list.m3u',
          channelCount: 4,
        );
        // Simulate persistence in fake repo.
        repo.onAdd = null;
        await repo.add(
          name: 'Late Night',
          url: 'https://late.example.com/list.m3u',
          isAdult: false,
        );
        completer.complete(created);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Late Night'), findsOneWidget);
        expect(find.textContaining('late.example.com'), findsOneWidget);
      },
    );

    testWidgets(
      'row menu supports Refresh, Rename, and Delete with confirmation',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [_samplePlaylist(name: 'Initial Name')],
          initialEntries: {
            'p1': [
              const PlaylistEntry(
                name: 'One',
                url: 'https://example.com/1.m3u8',
                kind: MediaKind.live,
              ),
              const PlaylistEntry(
                name: 'Two',
                url: 'https://example.com/2.m3u8',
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

        // Refresh
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, ['p1']);
        expect(find.textContaining('2 channels'), findsOneWidget);

        // Rename
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('rename-playlist-field')),
          'Renamed List',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(repo.renameCalls, [(id: 'p1', name: 'Renamed List')]);
        expect(find.text('Renamed List'), findsOneWidget);

        // Delete: cancel first
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Renamed List'), findsWidgets);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(repo.removeCalls, isEmpty);
        expect(find.text('Renamed List'), findsOneWidget);

        // Delete: confirm
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(repo.removeCalls, ['p1']);
        expect(find.textContaining('Add a playlist'), findsOneWidget);
      },
    );

    testWidgets(
      'pull-to-refresh refreshes visible playlists and swallows failures into one snackbar',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(id: 'good', name: 'Good List', channelCount: 3),
            _samplePlaylist(
              id: 'bad',
              name: 'Bad List',
              url: 'http://u:secret@bad.example.com/a.m3u?password=secret',
              channelCount: 2,
            ),
          ],
        )..failingRefreshIds.add('bad');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.fling(
          find.text('Good List'),
          const Offset(0, 300),
          1000,
        );
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, containsAll(['good', 'bad']));
        expect(find.byType(SnackBar), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secret');
      },
    );

    testWidgets(
      'row refresh shows ApiException message verbatim in snackbar',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [_samplePlaylist(name: 'Offline List')],
        )..refreshErrors['p1'] = ApiException('No internet connection.');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();

        expect(find.text('No internet connection.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Menu My playlists card', () {
    testWidgets(
      'shows summed visible channelCount, excludes adult playlists when off, and does not load entries',
      (tester) async {
        setViewSize(tester, const Size(402, 874));
        final playlistRepo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'One', channelCount: 3),
            _samplePlaylist(id: 'p2', name: 'Two', channelCount: 7),
            _samplePlaylist(
              id: 'adult',
              name: 'Adult',
              isAdult: true,
              channelCount: 99,
            ),
          ],
        )..failingEntryIds.addAll(['p1', 'p2', 'adult']);

        final prefs = await mockPreferences();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            channelRepositoryProvider.overrideWithValue(
              _MenuChannelRepository(),
            ),
            categoryRepositoryProvider.overrideWithValue(
              _MenuCategoryRepository(),
            ),
            playlistRepositoryProvider.overrideWithValue(playlistRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Menu()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('My playlists'), findsOneWidget);
        expect(find.text('10 Channels'), findsOneWidget);
        expect(playlistRepo.entriesCalls, isEmpty);

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: true);
        await tester.pumpAndSettle();

        expect(find.text('109 Channels'), findsOneWidget);
        expect(playlistRepo.entriesCalls, isEmpty);

        await tester.tap(find.text('My playlists'));
        await tester.pumpAndSettle();

        expect(find.byType(PlaylistsPage), findsOneWidget);
      },
    );

    testWidgets(
      'shows My playlists card and opens PlaylistsPage while catalog is loading',
      (tester) async {
        setViewSize(tester, const Size(402, 874));
        final playlistRepo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'One', channelCount: 4),
          ],
        )..failingEntryIds.add('p1');

        final prefs = await mockPreferences();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            channelRepositoryProvider.overrideWithValue(
              _PendingChannelRepository(),
            ),
            categoryRepositoryProvider.overrideWithValue(
              _MenuCategoryRepository(),
            ),
            playlistRepositoryProvider.overrideWithValue(playlistRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Menu()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));

        expect(find.text('My playlists'), findsOneWidget);
        expect(find.text('4 Channels'), findsOneWidget);
        expect(playlistRepo.entriesCalls, isEmpty);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('My playlists'));
        await tester.pumpAndSettle();

        expect(find.byType(PlaylistsPage), findsOneWidget);
      },
    );

    testWidgets(
      'shows My playlists card alongside CatalogErrorView when catalog throws',
      (tester) async {
        setViewSize(tester, const Size(402, 874));
        final playlistRepo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'One', channelCount: 6),
          ],
        )..failingEntryIds.add('p1');

        final prefs = await mockPreferences();
        final container = ProviderContainer(
          retry: (_, __) => null,
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            channelRepositoryProvider.overrideWithValue(
              _FailingChannelRepository(),
            ),
            categoryRepositoryProvider.overrideWithValue(
              _MenuCategoryRepository(),
            ),
            playlistRepositoryProvider.overrideWithValue(playlistRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Menu()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('My playlists'), findsOneWidget);
        expect(find.text('6 Channels'), findsOneWidget);
        expect(find.byType(CatalogErrorView), findsOneWidget);
        expect(playlistRepo.entriesCalls, isEmpty);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('My playlists'));
        await tester.pumpAndSettle();

        expect(find.byType(PlaylistsPage), findsOneWidget);
      },
    );

    for (final entry in <String, Size>{
      'small portrait': const Size(320, 568),
      'landscape': const Size(874, 402),
      'small landscape': const Size(568, 320),
    }.entries) {
      testWidgets(
        'loading and error menu states lay out without overflow in ${entry.key}',
        (tester) async {
          setViewSize(tester, entry.value);
          final playlistRepo = FakePlaylistRepository(
            initialPlaylists: [
              _samplePlaylist(name: 'One', channelCount: 2),
            ],
          );
          final prefs = await mockPreferences();

          // Loading state
          final loadingContainer = ProviderContainer(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              channelRepositoryProvider.overrideWithValue(
                _PendingChannelRepository(),
              ),
              categoryRepositoryProvider.overrideWithValue(
                _MenuCategoryRepository(),
              ),
              playlistRepositoryProvider.overrideWithValue(playlistRepo),
            ],
          );
          addTearDown(loadingContainer.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: loadingContainer,
              child: const MaterialApp(home: Menu()),
            ),
          );
          await tester.pump(const Duration(milliseconds: 600));

          expect(find.text('My playlists'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Error state
          final errorContainer = ProviderContainer(
            retry: (_, __) => null,
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              channelRepositoryProvider.overrideWithValue(
                _FailingChannelRepository(),
              ),
              categoryRepositoryProvider.overrideWithValue(
                _MenuCategoryRepository(),
              ),
              playlistRepositoryProvider.overrideWithValue(playlistRepo),
            ],
          );
          addTearDown(errorContainer.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: errorContainer,
              child: const MaterialApp(home: Menu()),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('My playlists'), findsOneWidget);
          expect(find.byType(CatalogErrorView), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
