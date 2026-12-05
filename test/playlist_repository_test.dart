import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/repositories/playlist_repository_impl.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

import 'helpers.dart';

const String _validM3u = '''
#EXTM3U
#EXTINF:-1 group-title="News",Alpha TV
https://stream.example.com/alpha.m3u8
#EXTINF:-1 group-title="VOD",Space Movie
https://stream.example.com/movie/space.mp4
''';

const String _updatedM3u = '''
#EXTM3U
#EXTINF:-1 group-title="News",Beta TV
https://stream.example.com/beta.m3u8
#EXTINF:-1 group-title="Sports",Gamma TV
https://stream.example.com/gamma.m3u8
''';

const String _movieOnlyM3u = '''
#EXTM3U
#EXTINF:-1 group-title="Cinema",Only Movie
https://stream.example.com/movie/only.mp4
''';

class _ToggleablePrefs extends Fake implements SharedPreferences {
  final Map<String, Object> _store = <String, Object>{};
  bool failSetString = false;

  @override
  String? getString(String key) => _store[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    _store[key] = value;
    if (failSetString && key == 'custom_playlists') return false;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _store.remove(key);
    return true;
  }
}

void main() {
  late Directory tempDir;
  late FakePlaylistDataSource remote;
  late DateTime now;
  late int nextId;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tiwee_pl_repo_test');
    remote = FakePlaylistDataSource(body: _validM3u);
    now = DateTime.utc(2026, 12, 5, 10);
    nextId = 1;
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  CatalogCacheStore makeCacheStore({
    Future<Directory> Function()? directoryProvider,
  }) {
    return CatalogCacheStore(
      directoryProvider: directoryProvider ?? (() async => tempDir),
    );
  }

  PlaylistRepository makeRepo({
    PreferencesStore? preferences,
    CatalogCacheStore? cacheStore,
  }) {
    return PlaylistRepository(
      remote: remote,
      preferences: preferences ??
          PreferencesStore(
            // Replaced synchronously in tests that pass a PreferencesStore;
            // default uses _ToggleablePrefs so repo construction is synchronous.
            _ToggleablePrefs(),
          ),
      cacheStore: cacheStore ?? makeCacheStore(),
      idGenerator: () => 'p${nextId++}',
      clock: () => now,
    );
  }

  File cacheFile(String id) => File('${tempDir.path}/tiwee/playlist_$id.json');

  group('PlaylistRepository', () {
    test('add persists playlist and cache and counts live channels', () async {
      final prefs = PreferencesStore(await mockPreferences());
      final repo = makeRepo(preferences: prefs);

      final added = await repo.add(
        name: '  My List  ',
        url: 'https://example.com/list.m3u',
        isAdult: true,
      );

      expect(added.id, 'p1');
      expect(added.name, 'My List');
      expect(added.channelCount, 1);
      expect(added.isAdult, isTrue);
      expect(added.addedAt, now);
      expect(added.updatedAt, now);
      expect(repo.playlists(), [added]);
      expect(cacheFile('p1').existsSync(), isTrue);

      final entries = await repo.entries('p1');
      expect(entries, hasLength(2));
      expect(entries.first.name, 'Alpha TV');
    });

    test('add falls back to URL host when name is blank', () async {
      final repo = makeRepo();

      final added = await repo.add(
        name: '   ',
        url: 'http://user:secret@tv.example.com:8080/list.m3u',
        isAdult: false,
      );

      expect(added.name, 'tv.example.com');
    });

    test('add rejects HTML body and saves nothing', () async {
      remote.body = '<html><body>Login</body></html>';
      final repo = makeRepo();

      await expectLater(
        () => repo.add(
          name: 'Bad',
          url: 'https://secret.example.com/list.m3u?pass=secret',
          isAdult: false,
        ),
        throwsA(
          isA<PlaylistException>()
              .having(
                (e) => e.message,
                'message',
                'This does not look like an M3U playlist.',
              )
              .having(
                (e) => e.message,
                'no URL leak',
                allOf(
                  isNot(contains('secret')),
                  isNot(contains('example.com')),
                ),
              ),
        ),
      );

      expect(repo.playlists(), isEmpty);
      expect(cacheFile('p1').existsSync(), isFalse);
    });

    test('add rejects HLS media and master manifests as single streams',
        () async {
      final repo = makeRepo();

      for (final manifest in [
        '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\nseg0.ts\n',
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1280000\nlow.m3u8\n',
      ]) {
        remote.body = manifest;
        await expectLater(
          () => repo.add(
            name: 'Stream',
            url: 'https://secret.example.com/live.m3u8?token=secret',
            isAdult: false,
          ),
          throwsA(
            isA<PlaylistException>()
                .having(
                  (e) => e.message,
                  'message',
                  'This looks like a single stream, not a playlist of channels.',
                )
                .having(
                  (e) => e.message,
                  'no URL leak',
                  allOf(
                    isNot(contains('secret')),
                    isNot(contains('example.com')),
                  ),
                ),
          ),
        );
      }

      expect(repo.playlists(), isEmpty);
      expect(cacheFile('p1').existsSync(), isFalse);
    });

    test('add rejects M3U with zero entries and saves nothing', () async {
      remote.body = '#EXTM3U\n#EXTINF:-1,Bad\nftp://invalid/stream\n';
      final repo = makeRepo();

      await expectLater(
        () => repo.add(
          name: 'Empty',
          url: 'https://secret.example.com/empty.m3u',
          isAdult: false,
        ),
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'No channels found in this playlist.',
          ),
        ),
      );

      expect(repo.playlists(), isEmpty);
      expect(cacheFile('p1').existsSync(), isFalse);
    });

    test('add accepts movie-only playlist with channelCount 0', () async {
      remote.body = _movieOnlyM3u;
      final repo = makeRepo();

      final added = await repo.add(
        name: 'Movies',
        url: 'https://example.com/movies.m3u',
        isAdult: false,
      );

      expect(added.channelCount, 0);
      final entries = await repo.entries(added.id);
      expect(entries, hasLength(1));
      expect(entries.single.kind, MediaKind.movie);
    });

    test('refresh replaces entries and bumps updatedAt', () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      now = now.add(const Duration(hours: 2));
      remote.body = _updatedM3u;

      final refreshed = await repo.refresh(added.id);
      expect(refreshed.updatedAt, now);
      expect(refreshed.channelCount, 2);
      expect(
        (await repo.entries(added.id)).map((e) => e.name),
        ['Beta TV', 'Gamma TV'],
      );
    });

    test('failed refresh keeps old entries and old updatedAt', () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      now = now.add(const Duration(hours: 2));
      remote.error = ApiException('No internet connection.');

      await expectLater(
        () => repo.refresh(added.id),
        throwsA(isA<ApiException>()),
      );

      expect(repo.playlists().single.updatedAt, added.updatedAt);
      expect(
        (await repo.entries(added.id)).map((e) => e.name),
        ['Alpha TV', 'Space Movie'],
      );
    });

    test('entries re-fetches when cache file was deleted', () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      await cacheFile(added.id).delete();
      remote.body = _updatedM3u;

      final entries = await repo.entries(added.id);
      expect(entries.map((e) => e.name), ['Beta TV', 'Gamma TV']);
      expect(cacheFile(added.id).existsSync(), isTrue);
    });

    test('entries with allowDownload false returns empty without fetching',
        () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );
      await cacheFile(added.id).delete();
      final callsBefore = remote.calls;

      final entries = await repo.entries(added.id, allowDownload: false);
      expect(entries, isEmpty);
      expect(remote.calls, callsBefore);
    });

    test('remove deletes cache file and playlist entry', () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );
      expect(cacheFile(added.id).existsSync(), isTrue);

      await repo.remove(added.id);

      expect(repo.playlists(), isEmpty);
      expect(cacheFile(added.id).existsSync(), isFalse);
    });

    test('rename trims name and persists, falling back to host if blank',
        () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'Initial',
        url: 'https://tv.example.com/list.m3u',
        isAdult: false,
      );

      await repo.rename(added.id, '  Renamed  ');
      expect(repo.playlists().single.name, 'Renamed');

      await repo.rename(added.id, '   ');
      expect(repo.playlists().single.name, 'tv.example.com');
    });

    test('tryWrite failure in add saves nothing', () async {
      final brokenCache = makeCacheStore(
        directoryProvider: () async => throw const FileSystemException('full'),
      );
      final repo = makeRepo(cacheStore: brokenCache);

      await expectLater(
        () => repo.add(
          name: 'My List',
          url: 'https://secret.example.com/list.m3u',
          isAdult: false,
        ),
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'Could not save the playlist on this device.',
          ),
        ),
      );

      expect(repo.playlists(), isEmpty);
    });

    test('saving list failure in add deletes cache file and throws', () async {
      final prefs = _ToggleablePrefs()..failSetString = true;
      final repo = makeRepo(preferences: PreferencesStore(prefs));

      await expectLater(
        () => repo.add(
          name: 'My List',
          url: 'https://example.com/list.m3u',
          isAdult: false,
        ),
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'Could not save playlists.',
          ),
        ),
      );

      expect(repo.playlists(), isEmpty);
      expect(cacheFile('p1').existsSync(), isFalse);
    });

    test('saving list failure in refresh restores previous cache contents',
        () async {
      final prefs = _ToggleablePrefs();
      final repo = makeRepo(preferences: PreferencesStore(prefs));
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      prefs.failSetString = true;
      remote.body = _updatedM3u;

      await expectLater(
        () => repo.refresh(added.id),
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'Could not save playlists.',
          ),
        ),
      );

      expect(repo.playlists(), [added]);
      expect(
        (await repo.entries(added.id)).map((e) => e.name),
        ['Alpha TV', 'Space Movie'],
      );
    });

    test('rename is not blocked by a pending download', () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'Initial',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      final gate = Completer<String>();
      remote.onFetch = (_) => gate.future;

      final refreshFuture = repo.refresh(added.id);

      await repo.rename(added.id, 'Renamed While Loading');
      expect(repo.playlists().single.name, 'Renamed While Loading');

      gate.complete(_updatedM3u);
      final refreshed = await refreshFuture;
      expect(refreshed.name, 'Renamed While Loading');
    });

    test('refresh finishing after remove leaves no cache or playlist',
        () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      final gate = Completer<String>();
      remote.onFetch = (_) => gate.future;

      final refreshFuture = repo.refresh(added.id);
      await repo.remove(added.id);

      gate.complete(_updatedM3u);

      await expectLater(
        refreshFuture,
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'This playlist was removed.',
          ),
        ),
      );
      expect(repo.playlists(), isEmpty);
      expect(cacheFile(added.id).existsSync(), isFalse);
    });

    test('entries recovery finishing after remove leaves no cache or playlist',
        () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );
      await cacheFile(added.id).delete();

      final gate = Completer<String>();
      remote.onFetch = (_) => gate.future;

      final entriesFuture = repo.entries(added.id);
      await repo.remove(added.id);

      gate.complete(_updatedM3u);

      await expectLater(
        entriesFuture,
        throwsA(
          isA<PlaylistException>().having(
            (e) => e.message,
            'message',
            'This playlist was removed.',
          ),
        ),
      );
      expect(repo.playlists(), isEmpty);
      expect(cacheFile(added.id).existsSync(), isFalse);
    });

    test('overlapping refresh calls keep newer commit over late older download',
        () async {
      final repo = makeRepo();
      final added = await repo.add(
        name: 'My List',
        url: 'https://example.com/list.m3u',
        isAdult: false,
      );

      final olderGate = Completer<String>();
      final newerGate = Completer<String>();
      var fetchCount = 0;
      remote.onFetch = (_) {
        fetchCount++;
        return fetchCount == 1 ? olderGate.future : newerGate.future;
      };

      final olderRefresh = repo.refresh(added.id);
      final newerRefresh = repo.refresh(added.id);

      // Newer download completes and commits first.
      newerGate.complete(_updatedM3u);
      await newerRefresh;

      // Older download completes afterwards with stale single-channel list.
      olderGate.complete(_movieOnlyM3u);
      await olderRefresh;

      expect(repo.playlists().single.channelCount, 2);
      expect(
        (await repo.entries(added.id)).map((e) => e.name),
        ['Beta TV', 'Gamma TV'],
      );
    });
  });
}
