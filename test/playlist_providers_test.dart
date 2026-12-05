import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/playlist_channel_mapper.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

import 'helpers.dart';

ChannelEntity _catalogChannel(String id, {bool isNsfw = false}) =>
    ChannelEntity(
      id: id,
      name: id,
      altNames: const [],
      country: 'US',
      categories: const ['general'],
      isNsfw: isNsfw,
      streams: const [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
    );

class _ThrowingChannelRepository implements IChannelRepository {
  int getChannelsCalls = 0;

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    getChannelsCalls++;
    throw Exception('Catalog offline');
  }

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      throw Exception('Catalog offline');

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      throw Exception('Catalog offline');

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

class _FakeChannelRepository implements IChannelRepository {
  _FakeChannelRepository(this.channels);

  final List<ChannelEntity> channels;

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      includeNsfw
          ? channels
          : channels.where((channel) => !channel.isNsfw).toList();

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      channels;

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      channels;

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

class _RecordedEntriesCall {
  const _RecordedEntriesCall(this.id, {required this.allowDownload});

  final String id;
  final bool allowDownload;
}

class _FakePlaylistRepository implements IPlaylistRepository {
  _FakePlaylistRepository({
    List<Playlist>? initialPlaylists,
    Map<String, List<PlaylistEntry>>? initialEntries,
  })  : _playlists = List<Playlist>.of(initialPlaylists ?? const []),
        _entries = {
          for (final entry in (initialEntries ?? const {}).entries)
            entry.key: List<PlaylistEntry>.of(entry.value),
        };

  final List<Playlist> _playlists;
  final Map<String, List<PlaylistEntry>> _entries;

  /// Replaces a playlist's entries, as a provider reordering its rows would.
  void setEntries(String id, List<PlaylistEntry> entries) =>
      _entries[id] = List<PlaylistEntry>.of(entries);
  final Set<String> failingEntryIds = <String>{};
  final List<_RecordedEntriesCall> entriesCalls = <_RecordedEntriesCall>[];
  Map<String, List<PlaylistEntry>> refreshedEntries =
      <String, List<PlaylistEntry>>{};
  int _nextId = 1;

  @override
  List<Playlist> playlists() => List<Playlist>.unmodifiable(_playlists);

  @override
  Future<Playlist> add({
    required String name,
    required String url,
    required bool isAdult,
  }) async {
    final id = 'added_${_nextId++}';
    final now = DateTime.utc(2026, 12, 5, 12);
    final playlist = Playlist(
      id: id,
      name: name,
      url: url,
      isAdult: isAdult,
      addedAt: now,
      updatedAt: now,
      channelCount: 1,
    );
    _playlists.add(playlist);
    _entries[id] = <PlaylistEntry>[
      const PlaylistEntry(
        name: 'Added Live',
        url: 'https://example.com/added.m3u8',
        kind: MediaKind.live,
      ),
    ];
    return playlist;
  }

  @override
  Future<void> rename(String id, String name) async {
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1) throw const PlaylistException('Missing');
    _playlists[index] = _playlists[index].copyWith(name: name);
  }

  @override
  Future<void> remove(String id) async {
    _playlists.removeWhere((playlist) => playlist.id == id);
    _entries.remove(id);
  }

  @override
  Future<Playlist> refresh(String id) async {
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1) throw const PlaylistException('Missing');
    if (refreshedEntries.containsKey(id)) {
      _entries[id] = List<PlaylistEntry>.of(refreshedEntries[id]!);
    }
    final updated = _playlists[index].copyWith(
      updatedAt: DateTime.utc(2026, 12, 5, 13),
      channelCount: (_entries[id] ?? const <PlaylistEntry>[])
          .where((entry) => entry.kind == MediaKind.live)
          .length,
    );
    _playlists[index] = updated;
    return updated;
  }

  @override
  Future<List<PlaylistEntry>> entries(
    String id, {
    bool allowDownload = true,
  }) async {
    entriesCalls.add(_RecordedEntriesCall(id, allowDownload: allowDownload));
    if (failingEntryIds.contains(id)) {
      throw const PlaylistException('Could not load playlist cache.');
    }
    return List<PlaylistEntry>.unmodifiable(
      _entries[id] ?? const <PlaylistEntry>[],
    );
  }
}

Playlist _playlist(String id, {bool isAdult = false, String name = 'List'}) {
  return Playlist(
    id: id,
    name: name,
    url: 'https://user:pass@example.com/$id.m3u',
    isAdult: isAdult,
    addedAt: DateTime.utc(2026, 12, 5),
    updatedAt: DateTime.utc(2026, 12, 5),
    channelCount: 1,
  );
}

const PlaylistEntry _entryA = PlaylistEntry(
  name: 'News One',
  url: 'https://stream.example.com/news.m3u8',
  kind: MediaKind.live,
  group: 'News',
);

const PlaylistEntry _entryB = PlaylistEntry(
  name: 'Sports Two',
  url: 'https://stream.example.com/sports.m3u8',
  kind: MediaKind.live,
  group: 'Sports',
);

const PlaylistEntry _movieEntry = PlaylistEntry(
  name: 'Big Movie',
  url: 'https://stream.example.com/movie/big.mp4',
  kind: MediaKind.movie,
);

void main() {
  group('playlist favourites and filtering providers', () {
    test(
      'favourites with only pl: ids resolve even when channelRepository throws',
      () async {
        final favId = entryToChannel('p1', _entryA).id;
        final channelRepo = _ThrowingChannelRepository();
        final playlistRepo = _FakePlaylistRepository(
          initialPlaylists: [_playlist('p1')],
          initialEntries: {
            'p1': [_entryA],
          },
        );

        final container = await testContainer(
          values: {
            'favourite_channel_ids': [favId],
          },
          channelRepository: channelRepo,
          playlistRepository: playlistRepo,
        );

        final sub = container.listen(favouriteChannelsProvider, (_, __) {});
        addTearDown(sub.close);

        expect(container.read(favouriteChannelsProvider).isLoading, isTrue);
        await container.read(cachedPlaylistChannelsProvider('p1').future);

        final favs = container.read(favouriteChannelsProvider);
        expect(favs.hasValue, isTrue);
        expect(favs.value!.map((c) => c.id), [favId]);
        expect(channelRepo.getChannelsCalls, 0);
      },
    );

    test('mixed favourites keep saved order', () async {
      final favA = entryToChannel('p1', _entryA).id;
      final favB = entryToChannel('p2', _entryB).id;

      final container = await testContainer(
        values: {
          'favourite_channel_ids': [favB, 'Alpha.us', favA, 'Beta.fr'],
        },
        channelRepository: _FakeChannelRepository([
          _catalogChannel('Alpha.us'),
          _catalogChannel('Beta.fr'),
        ]),
        playlistRepository: _FakePlaylistRepository(
          initialPlaylists: [_playlist('p1'), _playlist('p2')],
          initialEntries: {
            'p1': [_entryA],
            'p2': [_entryB],
          },
        ),
      );

      final sub = container.listen(favouriteChannelsProvider, (_, __) {});
      addTearDown(sub.close);

      await Future.wait([
        container.read(channelsProvider.future),
        container.read(cachedPlaylistChannelsProvider('p1').future),
        container.read(cachedPlaylistChannelsProvider('p2').future),
      ]);

      final favs = container.read(favouriteChannelsProvider).value!;
      expect(
        favs.map((c) => c.id),
        [favB, 'Alpha.us', favA, 'Beta.fr'],
      );
    });

    test(
      'isAdult playlist is hidden when parental switch is off and shown when on',
      () async {
        final adultFav = entryToChannel('adult', _entryA).id;
        final safeFav = entryToChannel('safe', _entryB).id;

        final container = await testContainer(
          values: {
            'favourite_channel_ids': [adultFav, safeFav],
          },
          playlistRepository: _FakePlaylistRepository(
            initialPlaylists: [
              _playlist('safe'),
              _playlist('adult', isAdult: true),
            ],
            initialEntries: {
              'safe': [_entryB],
              'adult': [_entryA],
            },
          ),
        );

        final sub = container.listen(favouriteChannelsProvider, (_, __) {});
        addTearDown(sub.close);

        expect(
          container.read(visiblePlaylistsProvider).map((p) => p.id),
          ['safe'],
        );

        await Future.wait([
          container.read(cachedPlaylistChannelsProvider('safe').future),
          container.read(cachedPlaylistChannelsProvider('adult').future),
        ]);

        expect(
          container.read(favouriteChannelsProvider).value!.map((c) => c.id),
          [safeFav],
        );

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: true);

        expect(
          container.read(visiblePlaylistsProvider).map((p) => p.id),
          ['safe', 'adult'],
        );

        await container.read(cachedPlaylistChannelsProvider('adult').future);
        expect(
          container.read(favouriteChannelsProvider).value!.map((c) => c.id),
          [adultFav, safeFav],
        );
      },
    );

    test('remove drops that playlist favourites but keeps others', () async {
      final favP1 = entryToChannel('p1', _entryA).id;
      final favP2 = entryToChannel('p2', _entryB).id;

      final container = await testContainer(
        values: {
          'favourite_channel_ids': [favP1, 'Alpha.us', favP2],
        },
        channelRepository:
            _FakeChannelRepository([_catalogChannel('Alpha.us')]),
        playlistRepository: _FakePlaylistRepository(
          initialPlaylists: [_playlist('p1'), _playlist('p2')],
          initialEntries: {
            'p1': [_entryA],
            'p2': [_entryB],
          },
        ),
      );

      await container.read(playlistsProvider.notifier).remove('p1');

      expect(container.read(favouritesProvider), {'Alpha.us', favP2});
      expect(
        container.read(preferencesStoreProvider).favouriteIds(),
        ['Alpha.us', favP2],
      );
      expect(
        container.read(playlistsProvider).map((p) => p.id),
        ['p2'],
      );
    });

    test('reordering rows that differ in group keeps each favourite id',
        () async {
      const inNews = PlaylistEntry(
        name: 'Dup TV',
        url: 'https://stream.example.com/dup.m3u8',
        kind: MediaKind.live,
        group: 'News',
      );
      const inSports = PlaylistEntry(
        name: 'Dup TV',
        url: 'https://stream.example.com/dup.m3u8',
        kind: MediaKind.live,
        group: 'Sports',
      );
      final repo = _FakePlaylistRepository(
        initialPlaylists: [_playlist('p1')],
        initialEntries: {
          'p1': [inNews, inSports],
        },
      );
      final container = await testContainer(playlistRepository: repo);

      final before =
          await container.read(playlistChannelsProvider('p1').future);
      final sportsId =
          before.firstWhere((c) => c.categories.contains('Sports')).id;

      repo.setEntries('p1', [inSports, inNews]);
      container.invalidate(playlistChannelsProvider('p1'));
      final after = await container.read(playlistChannelsProvider('p1').future);

      expect(
        after.firstWhere((c) => c.id == sportsId).categories,
        ['Sports'],
      );
    });

    test('duplicate url+name entries get distinct channel ids', () async {
      final container = await testContainer(
        playlistRepository: _FakePlaylistRepository(
          initialPlaylists: [_playlist('p1')],
          initialEntries: {
            'p1': [_entryA, _movieEntry, _entryA],
          },
        ),
      );

      final channels =
          await container.read(playlistChannelsProvider('p1').future);
      expect(channels, hasLength(2));
      expect(channels[0].id, isNot(channels[1].id));
      expect(channels[0].id, entryToChannel('p1', _entryA).id);
      expect(channels[1].id, entryToChannel('p1', _entryA, occurrence: 1).id);
    });

    test(
      'favourites only read playlists with saved ids and set allowDownload=false',
      () async {
        final favA = entryToChannel('p1', _entryA).id;
        final playlistRepo = _FakePlaylistRepository(
          initialPlaylists: [_playlist('p1'), _playlist('p2')],
          initialEntries: {
            'p1': [_entryA],
            'p2': [_entryB],
          },
        );

        final container = await testContainer(
          values: {
            'favourite_channel_ids': [favA],
          },
          playlistRepository: playlistRepo,
        );

        // Trigger the read via favouriteChannelsProvider so only p1 is watched.
        final sub = container.listen(favouriteChannelsProvider, (_, __) {});
        addTearDown(sub.close);
        await container.read(cachedPlaylistChannelsProvider('p1').future);

        final favs = container.read(favouriteChannelsProvider).value!;
        expect(favs.map((c) => c.id), [favA]);

        expect(playlistRepo.entriesCalls, hasLength(1));
        expect(playlistRepo.entriesCalls.single.id, 'p1');
        expect(playlistRepo.entriesCalls.single.allowDownload, isFalse);
      },
    );

    test('a failing playlist is skipped and does not break favourites',
        () async {
      final favBad = entryToChannel('bad', _entryA).id;
      final favGood = entryToChannel('good', _entryB).id;

      final playlistRepo = _FakePlaylistRepository(
        initialPlaylists: [_playlist('bad'), _playlist('good')],
        initialEntries: {
          'good': [_entryB],
        },
      )..failingEntryIds.add('bad');

      final container = await testContainer(
        values: {
          'favourite_channel_ids': [favBad, favGood],
        },
        playlistRepository: playlistRepo,
      );

      final sub = container.listen(favouriteChannelsProvider, (_, __) {});
      addTearDown(sub.close);
      await Future.wait([
        container.read(cachedPlaylistChannelsProvider('bad').future),
        container.read(cachedPlaylistChannelsProvider('good').future),
      ]);

      final favs = container.read(favouriteChannelsProvider);
      expect(favs.hasError, isFalse);
      expect(favs.value!.map((c) => c.id), [favGood]);
    });

    test(
      'playlistChannelsProvider reacts to adult switch and removal in same container',
      () async {
        final container = await testContainer(
          values: {'allow_adult_channels': true},
          playlistRepository: _FakePlaylistRepository(
            initialPlaylists: [_playlist('adult', isAdult: true)],
            initialEntries: {
              'adult': [_entryA],
            },
          ),
        );

        // Keep provider watched as an open page would.
        final sub = container.listen(
          playlistChannelsProvider('adult'),
          (_, __) {},
        );
        addTearDown(sub.close);

        final initial =
            await container.read(playlistChannelsProvider('adult').future);
        expect(initial, hasLength(1));

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: false);

        final afterHidden =
            await container.read(playlistChannelsProvider('adult').future);
        expect(afterHidden, isEmpty);

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: true);

        final afterRestored =
            await container.read(playlistChannelsProvider('adult').future);
        expect(afterRestored, hasLength(1));

        await container.read(playlistsProvider.notifier).remove('adult');
        final afterRemoved =
            await container.read(playlistChannelsProvider('adult').future);
        expect(afterRemoved, isEmpty);
      },
    );

    test('playlistsNotifier add, rename, and refresh update state and channels',
        () async {
      final playlistRepo = _FakePlaylistRepository();
      final container = await testContainer(playlistRepository: playlistRepo);

      final added = await container.read(playlistsProvider.notifier).add(
            name: 'My IPTV',
            url: 'https://example.com/list.m3u',
          );
      expect(container.read(playlistsProvider), [added]);

      // Keep channels watched before refreshing to verify no cycle error.
      final sub = container.listen(
        playlistChannelsProvider(added.id),
        (_, __) {},
      );
      addTearDown(sub.close);
      expect(
        (await container.read(playlistChannelsProvider(added.id).future))
            .map((c) => c.name),
        ['Added Live'],
      );

      await container
          .read(playlistsProvider.notifier)
          .rename(added.id, 'Renamed IPTV');
      expect(container.read(playlistsProvider).single.name, 'Renamed IPTV');

      playlistRepo.refreshedEntries[added.id] = [_entryA, _entryB];
      await container.read(playlistsProvider.notifier).refresh(added.id);

      final channels =
          await container.read(playlistChannelsProvider(added.id).future);
      expect(channels.map((c) => c.name), ['News One', 'Sports Two']);
    });

    test(
        'empty favourites resolves synchronously without touching repositories',
        () async {
      final channelRepo = _ThrowingChannelRepository();
      final playlistRepo = _FakePlaylistRepository(
        initialPlaylists: [_playlist('p1')],
      );

      final container = await testContainer(
        channelRepository: channelRepo,
        playlistRepository: playlistRepo,
      );

      final favs = container.read(favouriteChannelsProvider);
      expect(favs, const AsyncData<List<ChannelEntity>>([]));
      expect(channelRepo.getChannelsCalls, 0);
      expect(playlistRepo.entriesCalls, isEmpty);
    });

    test(
        'skips unknown pl: ids and surfaces download errors only on live provider',
        () async {
      final unknownFav = entryToChannel('missing', _entryA).id;
      final staleFav = entryToChannel('p1', _entryB).id;
      final validFav = entryToChannel('p1', _entryA).id;

      final playlistRepo = _FakePlaylistRepository(
        initialPlaylists: [_playlist('p1'), _playlist('bad')],
        initialEntries: {
          'p1': [_entryA],
        },
      )..failingEntryIds.add('bad');

      final container = await testContainer(
        values: {
          'favourite_channel_ids': [unknownFav, staleFav, validFav],
        },
        playlistRepository: playlistRepo,
      );

      final sub = container.listen(favouriteChannelsProvider, (_, __) {});
      addTearDown(sub.close);
      await Future.wait([
        container.read(cachedPlaylistChannelsProvider('missing').future),
        container.read(cachedPlaylistChannelsProvider('p1').future),
      ]);

      final favs = container.read(favouriteChannelsProvider).value!;
      expect(favs.map((c) => c.id), [validFav]);

      expect(
        await container.read(cachedPlaylistChannelsProvider('bad').future),
        isEmpty,
      );
      await expectLater(
        container.read(playlistChannelsProvider('bad').future),
        throwsA(isA<PlaylistException>()),
      );
    });

    test(
      'turning adult switch off hides adult favourites and playlistVisibleProvider synchronously',
      () async {
        final adultFav = entryToChannel('adult', _entryA).id;
        final safeFav = entryToChannel('safe', _entryB).id;

        final container = await testContainer(
          values: {
            'allow_adult_channels': true,
            'favourite_channel_ids': [adultFav, safeFav],
          },
          playlistRepository: _FakePlaylistRepository(
            initialPlaylists: [
              _playlist('safe'),
              _playlist('adult', isAdult: true),
            ],
            initialEntries: {
              'safe': [_entryB],
              'adult': [_entryA],
            },
          ),
        );

        final favSub = container.listen(favouriteChannelsProvider, (_, __) {});
        final visibleSub =
            container.listen(playlistVisibleProvider('adult'), (_, __) {});
        addTearDown(() {
          favSub.close();
          visibleSub.close();
        });

        await Future.wait([
          container.read(cachedPlaylistChannelsProvider('safe').future),
          container.read(cachedPlaylistChannelsProvider('adult').future),
        ]);

        expect(container.read(playlistVisibleProvider('adult')), isTrue);
        expect(
          container.read(favouriteChannelsProvider).value?.map((c) => c.id),
          [adultFav, safeFav],
        );

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: false);

        expect(container.read(playlistVisibleProvider('adult')), isFalse);
        final favs = container.read(favouriteChannelsProvider);
        expect(
          favs.value?.map((c) => c.id) ?? const <String>[],
          isNot(contains(adultFav)),
        );
        expect(favs.value?.map((c) => c.id), [safeFav]);
      },
    );

    test(
      'cachedPlaylistChannelsProvider disposes after last listener closes',
      () async {
        final playlistRepo = _FakePlaylistRepository(
          initialPlaylists: [_playlist('p')],
          initialEntries: {
            'p': [_entryA],
          },
        );
        final container = await testContainer(playlistRepository: playlistRepo);

        final sub = container.listen(
          cachedPlaylistChannelsProvider('p'),
          (_, __) {},
        );
        expect(
          await container.read(cachedPlaylistChannelsProvider('p').future),
          hasLength(1),
        );
        expect(
          await container.read(cachedPlaylistChannelsProvider('p').future),
          hasLength(1),
        );
        expect(playlistRepo.entriesCalls, hasLength(1));

        sub.close();
        await Future<void>.delayed(Duration.zero);
        await container.pump();

        expect(
          await container.read(cachedPlaylistChannelsProvider('p').future),
          hasLength(1),
        );
        expect(playlistRepo.entriesCalls, hasLength(2));
      },
    );

    test(
      'favouriteChannelsProvider and playlistChannelsProvider release channels on dispose',
      () async {
        final favId = entryToChannel('p', _entryA).id;
        final playlistRepo = _FakePlaylistRepository(
          initialPlaylists: [_playlist('p')],
          initialEntries: {
            'p': [_entryA],
          },
        );
        final container = await testContainer(
          values: {
            'favourite_channel_ids': [favId],
          },
          playlistRepository: playlistRepo,
        );

        final favSub = container.listen(favouriteChannelsProvider, (_, __) {});
        await container.read(cachedPlaylistChannelsProvider('p').future);
        expect(
          container.read(favouriteChannelsProvider).value!.map((c) => c.id),
          [favId],
        );
        expect(playlistRepo.entriesCalls, hasLength(1));

        favSub.close();
        await Future<void>.delayed(Duration.zero);
        await container.pump();

        final favSub2 = container.listen(favouriteChannelsProvider, (_, __) {});
        addTearDown(favSub2.close);
        await container.read(cachedPlaylistChannelsProvider('p').future);
        expect(playlistRepo.entriesCalls, hasLength(2));

        final liveSub = container.listen(
          playlistChannelsProvider('p'),
          (_, __) {},
        );
        await container.read(playlistChannelsProvider('p').future);
        await container.read(playlistChannelsProvider('p').future);
        expect(playlistRepo.entriesCalls, hasLength(3));

        liveSub.close();
        await Future<void>.delayed(Duration.zero);
        await container.pump();

        await container.read(playlistChannelsProvider('p').future);
        expect(playlistRepo.entriesCalls, hasLength(4));
      },
    );
  });
}
