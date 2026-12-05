import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/datasources/playlist_credential_store.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/repositories/playlist_repository_impl.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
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
  late InMemoryPlaylistCredentialStore credentialStore;
  late DateTime now;
  late int nextId;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tiwee_pl_repo_test');
    remote = FakePlaylistDataSource(body: _validM3u);
    credentialStore = InMemoryPlaylistCredentialStore();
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
    InMemoryPlaylistCredentialStore? credentials,
  }) {
    return PlaylistRepository(
      remote: remote,
      preferences: preferences ??
          PreferencesStore(
            // Replaced synchronously in tests that pass a PreferencesStore;
            // default uses _ToggleablePrefs so repo construction is synchronous.
            _ToggleablePrefs(),
          ),
      credentialStore: credentials ?? credentialStore,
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

    group('authentication, Xtream Codes, and rollback', () {
      const specialPassword = 'p@ss:w/rd#&+ %ü';

      test(
          'add m3u with login stores credentials securely and keeps prefs secret-free',
          () async {
        final rawPrefs = await mockPreferences();
        final repo = makeRepo(preferences: PreferencesStore(rawPrefs));

        final added = await repo.add(
          name: 'Auth List',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: '  alice  ',
            password: specialPassword,
          ),
          userAgent: '  TiweePlayer/2.0  ',
        );

        expect(added.type, PlaylistType.m3u);
        expect(added.hasCredentials, isTrue);
        expect(added.userAgent, 'TiweePlayer/2.0');
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );
        expect(remote.lastUserAgent, 'TiweePlayer/2.0');
        expect(remote.lastCredentialedUrl, isFalse);

        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );

        final savedJson = rawPrefs.getString('custom_playlists')!;
        expect(savedJson, isNot(contains('alice')));
        expect(savedJson, isNot(contains(specialPassword)));
        expect(savedJson, isNot(contains('p@ss')));
      });

      test('add m3u accepts empty password and rejects blank username',
          () async {
        final repo = makeRepo();

        final ok = await repo.add(
          name: 'Empty Pass',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(username: 'u', password: ''),
        );
        expect(ok.hasCredentials, isTrue);
        expect(
          await repo.credentials(ok.id),
          const PlaylistCredentials(username: 'u', password: ''),
        );
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(username: 'u', password: ''),
        );

        final callsBefore = remote.calls;
        await expectLater(
          () => repo.add(
            name: 'No User',
            url: 'https://example.com/list.m3u',
            isAdult: false,
            credentials: const PlaylistCredentials(
              username: '   ',
              password: specialPassword,
            ),
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              allOf(
                'Enter the username too.',
                isNot(contains(specialPassword)),
              ),
            ),
          ),
        );
        expect(remote.calls, callsBefore);
        expect(repo.playlists(), [ok]);
      });

      test('add m3u extracts userinfo from URL and explicit credentials win',
          () async {
        final rawPrefs = await mockPreferences();
        final repo = makeRepo(preferences: PreferencesStore(rawPrefs));

        final fromUserInfo = await repo.add(
          name: 'UserInfo',
          url: 'https://u%40x:p%3Aw%20%C3%BC@example.com/list.m3u',
          isAdult: false,
        );

        expect(fromUserInfo.url, 'https://example.com/list.m3u');
        expect(fromUserInfo.hasCredentials, isTrue);
        expect(remote.lastUrl, 'https://example.com/list.m3u');
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(username: 'u@x', password: 'p:w ü'),
        );
        expect(
          await repo.credentials(fromUserInfo.id),
          const PlaylistCredentials(username: 'u@x', password: 'p:w ü'),
        );

        final explicitWins = await repo.add(
          name: 'Explicit Wins',
          url: 'https://olduser:oldpass@example.com/list2.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'newuser',
            password: 'new pass',
          ),
        );

        expect(explicitWins.url, 'https://example.com/list2.m3u');
        expect(remote.lastUrl, 'https://example.com/list2.m3u');
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(username: 'newuser', password: 'new pass'),
        );
        expect(
          await repo.credentials(explicitWins.id),
          const PlaylistCredentials(username: 'newuser', password: 'new pass'),
        );

        final savedJson = rawPrefs.getString('custom_playlists')!;
        expect(savedJson, isNot(contains('u@x')));
        expect(savedJson, isNot(contains('olduser')));
        expect(savedJson, isNot(contains('oldpass')));
        expect(savedJson, isNot(contains('newuser')));
        expect(savedJson, isNot(contains('new pass')));
      });

      test(
          'add xtream builds get.php URL, stores base only, and keeps prefs clean',
          () async {
        final rawPrefs = await mockPreferences();
        final repo = makeRepo(preferences: PreferencesStore(rawPrefs));

        final added = await repo.add(
          name: 'Xtream Panel',
          url: 'https://old:cred@panel.example.com:8443/live/get.php?foo=bar',
          isAdult: false,
          type: PlaylistType.xtream,
          credentials: const PlaylistCredentials(
            username: '  alice  ',
            password: specialPassword,
          ),
          userAgent: '   ',
        );

        expect(added.type, PlaylistType.xtream);
        expect(added.url, 'https://panel.example.com:8443/live');
        expect(added.hasCredentials, isTrue);
        expect(added.userAgent, isNull);
        expect(remote.lastBasicAuth, isNull);
        expect(remote.lastCredentialedUrl, isTrue);
        expect(remote.lastUserAgent, isNull);

        final fetchedUri = Uri.parse(remote.lastUrl!);
        expect(fetchedUri.path, '/live/get.php');
        expect(fetchedUri.queryParameters, <String, String>{
          'username': 'alice',
          'password': specialPassword,
          'type': 'm3u_plus',
          'output': 'm3u8',
        });

        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );

        final savedJson = rawPrefs.getString('custom_playlists')!;
        expect(savedJson, isNot(contains('alice')));
        expect(savedJson, isNot(contains(specialPassword)));
        expect(savedJson, isNot(contains('get.php')));
      });

      test('add xtream validates credentials, server address, and M3U body',
          () async {
        final repo = makeRepo();

        for (final badCreds in <PlaylistCredentials?>[
          null,
          const PlaylistCredentials(username: '   ', password: 'pw'),
          const PlaylistCredentials(username: 'alice', password: ''),
        ]) {
          await expectLater(
            () => repo.add(
              name: 'Xtream',
              url: 'https://panel.example.com',
              isAdult: false,
              type: PlaylistType.xtream,
              credentials: badCreds,
            ),
            throwsA(
              isA<PlaylistException>().having(
                (e) => e.message,
                'message',
                'Enter the username and password.',
              ),
            ),
          );
        }

        await expectLater(
          () => repo.add(
            name: 'Xtream',
            url: 'ftp://panel.example.com',
            isAdult: false,
            type: PlaylistType.xtream,
            credentials: const PlaylistCredentials(
              username: 'alice',
              password: 'pw',
            ),
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Enter an http or https server address.',
            ),
          ),
        );
        expect(remote.calls, 0);

        for (final badBody in [
          '<html><body>Bad login</body></html>',
          '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\nseg0.ts\n',
        ]) {
          remote.body = badBody;
          await expectLater(
            () => repo.add(
              name: 'Xtream',
              url: 'https://panel.example.com',
              isAdult: false,
              type: PlaylistType.xtream,
              credentials: const PlaylistCredentials(
                username: 'alice',
                password: specialPassword,
              ),
            ),
            throwsA(
              isA<PlaylistException>().having(
                (e) => e.message,
                'message',
                allOf(
                  'The server did not return a playlist. Check the server address, username and password.',
                  isNot(contains(specialPassword)),
                ),
              ),
            ),
          );
        }

        expect(repo.playlists(), isEmpty);
        expect(cacheFile('p1').existsSync(), isFalse);
        expect(await credentialStore.read('p1'), isNull);
      });

      test('add rolls back cache and store on credential write failure',
          () async {
        final repo = makeRepo();

        credentialStore.failWrites = true;
        await expectLater(
          () => repo.add(
            name: 'List',
            url: 'https://example.com/list.m3u',
            isAdult: false,
            credentials: const PlaylistCredentials(
              username: 'alice',
              password: specialPassword,
            ),
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              allOf(
                'Could not save the login securely on this device.',
                isNot(contains(specialPassword)),
              ),
            ),
          ),
        );
        expect(repo.playlists(), isEmpty);
        expect(cacheFile('p1').existsSync(), isFalse);
        expect(await credentialStore.read('p1'), isNull);

        credentialStore.persistBeforeFailing = true;
        await expectLater(
          () => repo.add(
            name: 'List 2',
            url: 'https://example.com/list.m3u',
            isAdult: false,
            credentials: const PlaylistCredentials(
              username: 'alice',
              password: specialPassword,
            ),
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Could not save the login securely on this device.',
            ),
          ),
        );
        expect(repo.playlists(), isEmpty);
        expect(cacheFile('p2').existsSync(), isFalse);
        expect(await credentialStore.read('p2'), isNull);
      });

      test('add rolls back cache and stored login when preferences write fails',
          () async {
        final prefs = _ToggleablePrefs()..failSetString = true;
        final repo = makeRepo(preferences: PreferencesStore(prefs));

        await expectLater(
          () => repo.add(
            name: 'List',
            url: 'https://example.com/list.m3u',
            isAdult: false,
            credentials: const PlaylistCredentials(
              username: 'alice',
              password: specialPassword,
            ),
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
        expect(await credentialStore.read('p1'), isNull);
      });

      test('remove deletes stored login and surfaces delete failure', () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );
        expect(await credentialStore.read(added.id), isNotNull);

        await repo.remove(added.id);
        expect(await credentialStore.read(added.id), isNull);
        expect(repo.playlists(), isEmpty);
        expect(cacheFile(added.id).existsSync(), isFalse);

        final second = await repo.add(
          name: 'Auth 2',
          url: 'https://example.com/list2.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
        );
        credentialStore.failDeletes = true;

        await expectLater(
          () => repo.remove(second.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'The playlist was removed, but its saved login could not be deleted from this device.',
            ),
          ),
        );
        expect(repo.playlists(), isEmpty);
        expect(cacheFile(second.id).existsSync(), isFalse);
      });

      test('refresh passes stored login and UA, and reports missing login',
          () async {
        final repo = makeRepo();
        final m3u = await repo.add(
          name: 'M3U Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
          userAgent: 'Agent/1',
        );
        final xtream = await repo.add(
          name: 'Xtream',
          url: 'https://panel.example.com',
          isAdult: false,
          type: PlaylistType.xtream,
          credentials: const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
          userAgent: 'Agent/2',
        );

        remote.body = _updatedM3u;
        await repo.refresh(m3u.id);
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );
        expect(remote.lastUserAgent, 'Agent/1');
        expect(remote.lastCredentialedUrl, isFalse);

        await repo.refresh(xtream.id);
        expect(remote.lastBasicAuth, isNull);
        expect(remote.lastUserAgent, 'Agent/2');
        expect(remote.lastCredentialedUrl, isTrue);
        expect(
          Uri.parse(remote.lastUrl!).queryParameters['password'],
          specialPassword,
        );

        await credentialStore.delete(m3u.id);
        final callsBefore = remote.calls;
        await expectLater(
          () => repo.refresh(m3u.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'The saved login for this playlist is missing. Choose Edit login to enter it again.',
            ),
          ),
        );
        expect(remote.calls, callsBefore);
      });

      test('updateAccess replaces login and UA and leaves old state on error',
          () async {
        final repo = makeRepo();
        final m3u = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: 'old',
          ),
          userAgent: 'OldUA',
        );

        now = now.add(const Duration(hours: 1));
        remote.body = _updatedM3u;
        final updated = await repo.updateAccess(
          m3u.id,
          credentials: const PlaylistCredentials(
            username: '  bob  ',
            password: specialPassword,
          ),
          userAgent: '  NewUA  ',
        );

        expect(updated.userAgent, 'NewUA');
        expect(updated.hasCredentials, isTrue);
        expect(updated.channelCount, 2);
        expect(
          await repo.credentials(m3u.id),
          const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
        );
        expect(
          remote.lastBasicAuth,
          const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
        );
        expect(remote.lastUserAgent, 'NewUA');
        expect(
          (await repo.entries(m3u.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );

        // Blank UA clears the stored UA; failure leaves prior state untouched.
        remote.error = ApiException(
          'The provider rejected the login. Check your username and password.',
          401,
        );
        await expectLater(
          () => repo.updateAccess(
            m3u.id,
            credentials: const PlaylistCredentials(
              username: 'carol',
              password: 'wrong',
            ),
            userAgent: '   ',
          ),
          throwsA(isA<ApiException>()),
        );
        expect(repo.playlists().single.userAgent, 'NewUA');
        expect(
          await repo.credentials(m3u.id),
          const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
        );
        expect(
          (await repo.entries(m3u.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );

        remote
          ..error = null
          ..body = _validM3u;
        final clearedUa = await repo.updateAccess(
          m3u.id,
          credentials: const PlaylistCredentials(
            username: 'bob',
            password: specialPassword,
          ),
          userAgent: '   ',
        );
        expect(clearedUa.userAgent, isNull);
      });

      test('updateAccess enforces null-credentials rules across playlist types',
          () async {
        final repo = makeRepo();
        final openM3u = await repo.add(
          name: 'Open',
          url: 'https://example.com/open.m3u',
          isAdult: false,
          userAgent: 'UA1',
        );
        final protectedM3u = await repo.add(
          name: 'Protected',
          url: 'https://example.com/protected.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: 'pw',
          ),
        );
        final xtream = await repo.add(
          name: 'Xtream',
          url: 'https://panel.example.com',
          isAdult: false,
          type: PlaylistType.xtream,
          credentials: const PlaylistCredentials(
            username: 'bob',
            password: 'pw',
          ),
        );

        remote.body = _updatedM3u;
        final uaOnly = await repo.updateAccess(openM3u.id, userAgent: 'UA2');
        expect(uaOnly.userAgent, 'UA2');
        expect(uaOnly.hasCredentials, isFalse);
        expect(remote.lastUserAgent, 'UA2');
        expect(remote.lastBasicAuth, isNull);

        final callsBefore = remote.calls;
        await expectLater(
          () => repo.updateAccess(protectedM3u.id, userAgent: 'UA2'),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Use Remove login to delete the saved login.',
            ),
          ),
        );
        await expectLater(
          () => repo.updateAccess(xtream.id, userAgent: 'UA2'),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Enter the username and password.',
            ),
          ),
        );
        expect(remote.calls, callsBefore);
      });

      test('updateAccess rolls back cache and credentials on write failures',
          () async {
        final prefs = _ToggleablePrefs();
        final repo = makeRepo(preferences: PreferencesStore(prefs));
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: 'old',
          ),
          userAgent: 'OldUA',
        );

        remote.body = _updatedM3u;
        credentialStore
          ..failWrites = true
          ..persistBeforeFailing = true;
        await expectLater(
          () => repo.updateAccess(
            added.id,
            credentials: const PlaylistCredentials(
              username: 'bob',
              password: specialPassword,
            ),
            userAgent: 'NewUA',
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Could not save the login securely on this device.',
            ),
          ),
        );
        expect(repo.playlists().single, added);
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );

        // Reset failure flags and restore original credentials to test prefs rollback.
        credentialStore
          ..failWrites = false
          ..persistBeforeFailing = false;
        await credentialStore.write(
          added.id,
          const PlaylistCredentials(username: 'alice', password: 'old'),
        );

        prefs.failSetString = true;
        await expectLater(
          () => repo.updateAccess(
            added.id,
            credentials: const PlaylistCredentials(
              username: 'bob',
              password: specialPassword,
            ),
            userAgent: 'NewUA',
          ),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Could not save playlists.',
            ),
          ),
        );
        expect(repo.playlists().single, added);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'alice', password: 'old'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );
      });

      test(
          'clearLogin removes login without remote call and keeps cache and UA',
          () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Protected',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
          userAgent: 'KeepUA',
        );

        remote.error = ApiException(
          'The provider rejected the login. Check your username and password.',
          401,
        );
        final callsBefore = remote.calls;

        final cleared = await repo.clearLogin(added.id);

        expect(remote.calls, callsBefore);
        expect(cleared.hasCredentials, isFalse);
        expect(cleared.userAgent, 'KeepUA');
        expect(await repo.credentials(added.id), isNull);
        expect(cacheFile(added.id).existsSync(), isTrue);
        expect(
          (await repo.entries(added.id, allowDownload: false))
              .map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );
      });

      test('clearLogin handles delete failure, deleteThenFail, and prefs error',
          () async {
        final prefs = _ToggleablePrefs();
        final repo = makeRepo(preferences: PreferencesStore(prefs));
        final added = await repo.add(
          name: 'Protected',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );

        // Prefs failure leaves stored login intact.
        prefs.failSetString = true;
        await expectLater(
          () => repo.clearLogin(added.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Could not save playlists.',
            ),
          ),
        );
        expect(repo.playlists().single.hasCredentials, isTrue);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );

        // Delete throws while secret remains stored -> restores prefs and throws.
        prefs.failSetString = false;
        credentialStore.failDeletes = true;
        await expectLater(
          () => repo.clearLogin(added.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Could not remove the saved login from this device.',
            ),
          ),
        );
        expect(repo.playlists().single.hasCredentials, isTrue);
        expect(await repo.credentials(added.id), isNotNull);

        // Delete throws after removing secret -> succeeds with hasCredentials false.
        credentialStore
          ..failDeletes = false
          ..deleteThenFail = true;
        final cleared = await repo.clearLogin(added.id);
        expect(cleared.hasCredentials, isFalse);
        expect(repo.playlists().single.hasCredentials, isFalse);
        expect(await repo.credentials(added.id), isNull);
      });

      test('clearLogin on xtream keeps cache readable and blocks refresh',
          () async {
        final repo = makeRepo();
        final xtream = await repo.add(
          name: 'Xtream',
          url: 'https://panel.example.com',
          isAdult: false,
          type: PlaylistType.xtream,
          credentials: const PlaylistCredentials(
            username: 'alice',
            password: specialPassword,
          ),
        );

        final cleared = await repo.clearLogin(xtream.id);
        expect(cleared.hasCredentials, isFalse);
        expect(
          (await repo.entries(xtream.id, allowDownload: false))
              .map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );

        final callsBefore = remote.calls;
        await expectLater(
          () => repo.refresh(xtream.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Add a login with Edit login to refresh this playlist.',
            ),
          ),
        );

        await cacheFile(xtream.id).delete();
        await expectLater(
          () => repo.entries(xtream.id),
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              'Add a login with Edit login to refresh this playlist.',
            ),
          ),
        );
        expect(remote.calls, callsBefore);
      });

      test(
          'concurrent refresh finishing after updateAccess or clearLogin is discarded',
          () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'userA',
            password: 'pwA',
          ),
          userAgent: 'UA1',
        );

        // 1) refresh with login A vs updateAccess with login B.
        final refreshStarted = Completer<void>();
        final refreshGate = Completer<String>();
        final updateGate = Completer<String>();
        remote.onFetch = (_) {
          if (remote.lastBasicAuth?.username == 'userA') {
            refreshStarted.complete();
            return refreshGate.future;
          }
          return updateGate.future;
        };

        final refreshFuture = repo.refresh(added.id);
        await refreshStarted.future;

        final updateFuture = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userB',
            password: 'pwB',
          ),
          userAgent: 'UA2',
        );

        updateGate.complete(_updatedM3u);
        await updateFuture;

        refreshGate.complete(_movieOnlyM3u);
        await refreshFuture;

        expect(repo.playlists().single.channelCount, 2);
        expect(repo.playlists().single.userAgent, 'UA2');
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userB', password: 'pwB'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );

        // 2) refresh with login B vs clearLogin.
        final refreshStarted2 = Completer<void>();
        final refreshGate2 = Completer<String>();
        remote.onFetch = (_) {
          refreshStarted2.complete();
          return refreshGate2.future;
        };
        final refreshFuture2 = repo.refresh(added.id);
        await refreshStarted2.future;

        await repo.clearLogin(added.id);
        refreshGate2.complete(_movieOnlyM3u);
        await refreshFuture2;

        expect(repo.playlists().single.hasCredentials, isFalse);
        expect(await repo.credentials(added.id), isNull);
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );

        // 3) refresh with UA2 vs UA-only updateAccess to UA3.
        final refreshStarted3 = Completer<void>();
        final refreshGate3 = Completer<String>();
        final uaGate = Completer<String>();
        remote.onFetch = (_) {
          if (remote.lastUserAgent == 'UA2') {
            refreshStarted3.complete();
            return refreshGate3.future;
          }
          return uaGate.future;
        };

        final refreshFuture3 = repo.refresh(added.id);
        await refreshStarted3.future;

        final uaFuture = repo.updateAccess(added.id, userAgent: 'UA3');

        uaGate.complete(_validM3u);
        await uaFuture;

        refreshGate3.complete(_movieOnlyM3u);
        await refreshFuture3;

        expect(repo.playlists().single.userAgent, 'UA3');
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );
      });

      test(
          'public m3u playlist never touches secure storage on refresh, entries, or UA update',
          () async {
        final repo = makeRepo();
        final publicPlaylist = await repo.add(
          name: 'Public List',
          url: 'https://example.com/public.m3u',
          isAdult: false,
          userAgent: 'UA1',
        );

        remote.body = _updatedM3u;
        await repo.refresh(publicPlaylist.id);

        await cacheFile(publicPlaylist.id).delete();
        final loaded = await repo.entries(publicPlaylist.id);
        expect(loaded.map((e) => e.name), ['Beta TV', 'Gamma TV']);

        final updated = await repo.updateAccess(
          publicPlaylist.id,
          userAgent: 'UA2',
        );
        expect(updated.userAgent, 'UA2');
        expect(updated.hasCredentials, isFalse);
        expect(credentialStore.readCount, 0);
      });

      test(
          'refresh started after updateAccess began and finishing first does not drop the edit',
          () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'userA',
            password: 'pwA',
          ),
          userAgent: 'UA1',
        );

        final updateStarted = Completer<void>();
        final updateGate = Completer<String>();
        final refreshStarted = Completer<void>();
        final refreshGate = Completer<String>();
        remote.onFetch = (_) {
          if (remote.lastBasicAuth?.username == 'userB') {
            updateStarted.complete();
            return updateGate.future;
          }
          refreshStarted.complete();
          return refreshGate.future;
        };

        final updateFuture = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userB',
            password: 'pwB',
          ),
          userAgent: 'UA2',
        );
        await updateStarted.future;

        final refreshFuture = repo.refresh(added.id);
        await refreshStarted.future;

        refreshGate.complete(_movieOnlyM3u);
        final refreshed = await refreshFuture;
        expect(refreshed.channelCount, 0);

        updateGate.complete(_updatedM3u);
        final updated = await updateFuture;

        expect(updated.hasCredentials, isTrue);
        expect(updated.userAgent, 'UA2');
        expect(updated.channelCount, 2);
        expect(repo.playlists().single, updated);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userB', password: 'pwB'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );
      });

      test(
          'stale refresh is discarded after an edit even when the access values are unchanged',
          () async {
        final repo = makeRepo();
        const login = PlaylistCredentials(username: 'userA', password: 'pwA');
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: login,
          userAgent: 'UA1',
        );

        final refreshStarted = Completer<void>();
        final refreshGate = Completer<String>();
        var calls = 0;
        remote.onFetch = (_) {
          calls++;
          if (calls == 1) {
            refreshStarted.complete();
            return refreshGate.future;
          }
          return Future<String>.value(_updatedM3u);
        };

        final refreshFuture = repo.refresh(added.id);
        await refreshStarted.future;

        // Same login and User-Agent as before: only the revision changes.
        await repo.updateAccess(added.id, credentials: login, userAgent: 'UA1');

        refreshGate.complete(_movieOnlyM3u);
        await refreshFuture;

        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );
        expect(repo.playlists().single.channelCount, 2);
      });

      test('overlapping updateAccess calls keep the one that began later',
          () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'userA',
            password: 'pwA',
          ),
          userAgent: 'UA1',
        );

        // Case 1: later updateAccess finishes download first, earlier finishes second.
        final firstStarted = Completer<void>();
        final firstGate = Completer<String>();
        final secondStarted = Completer<void>();
        final secondGate = Completer<String>();
        remote.onFetch = (_) {
          if (remote.lastBasicAuth?.username == 'userB') {
            firstStarted.complete();
            return firstGate.future;
          }
          secondStarted.complete();
          return secondGate.future;
        };

        final firstUpdate = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userB',
            password: 'pwB',
          ),
          userAgent: 'UA2',
        );
        await firstStarted.future;

        final secondUpdate = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userC',
            password: 'pwC',
          ),
          userAgent: 'UA3',
        );
        await secondStarted.future;

        secondGate.complete(_updatedM3u);
        final secondSaved = await secondUpdate;
        expect(secondSaved.userAgent, 'UA3');

        firstGate.complete(_movieOnlyM3u);
        await expectLater(
          firstUpdate,
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              "Another change to this playlist's login was made first. Please try again.",
            ),
          ),
        );

        expect(repo.playlists().single, secondSaved);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userC', password: 'pwC'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );

        // Case 2: earlier updateAccess finishes download before later one, still superseded.
        final thirdStarted = Completer<void>();
        final thirdGate = Completer<String>();
        final fourthStarted = Completer<void>();
        final fourthGate = Completer<String>();
        remote.onFetch = (_) {
          if (remote.lastBasicAuth?.username == 'userD') {
            thirdStarted.complete();
            return thirdGate.future;
          }
          fourthStarted.complete();
          return fourthGate.future;
        };

        final thirdUpdate = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userD',
            password: 'pwD',
          ),
          userAgent: 'UA4',
        );
        await thirdStarted.future;

        final fourthUpdate = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userE',
            password: 'pwE',
          ),
          userAgent: 'UA5',
        );
        await fourthStarted.future;

        thirdGate.complete(_movieOnlyM3u);
        await expectLater(
          thirdUpdate,
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              "Another change to this playlist's login was made first. Please try again.",
            ),
          ),
        );
        // State is still secondSaved while fourthUpdate is in flight.
        expect(repo.playlists().single.userAgent, 'UA3');
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userC', password: 'pwC'),
        );

        fourthGate.complete(_validM3u);
        final fourthSaved = await fourthUpdate;
        expect(fourthSaved.userAgent, 'UA5');
        expect(repo.playlists().single, fourthSaved);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userE', password: 'pwE'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );
      });

      test(
          'clearLogin overlapping with updateAccess keeps whichever began later',
          () async {
        final repo = makeRepo();
        final added = await repo.add(
          name: 'Auth',
          url: 'https://example.com/list.m3u',
          isAdult: false,
          credentials: const PlaylistCredentials(
            username: 'userA',
            password: 'pwA',
          ),
          userAgent: 'UA1',
        );

        // 1) updateAccess begins, then clearLogin begins while download is in flight -> clearLogin wins.
        final updateStarted = Completer<void>();
        final updateGate = Completer<String>();
        remote.onFetch = (_) {
          updateStarted.complete();
          return updateGate.future;
        };

        final updateFuture = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userB',
            password: 'pwB',
          ),
          userAgent: 'UA2',
        );
        await updateStarted.future;

        final cleared = await repo.clearLogin(added.id);
        expect(cleared.hasCredentials, isFalse);

        updateGate.complete(_movieOnlyM3u);
        await expectLater(
          updateFuture,
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              "Another change to this playlist's login was made first. Please try again.",
            ),
          ),
        );
        expect(repo.playlists().single.hasCredentials, isFalse);
        expect(repo.playlists().single.userAgent, 'UA1');
        expect(await repo.credentials(added.id), isNull);
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Alpha TV', 'Space Movie'],
        );

        // 2) clearLogin begins, immediately followed by updateAccess -> updateAccess wins.
        final updateStarted2 = Completer<void>();
        final updateGate2 = Completer<String>();
        remote.onFetch = (_) {
          updateStarted2.complete();
          return updateGate2.future;
        };

        final clearFuture = repo.clearLogin(added.id);
        final updateFuture2 = repo.updateAccess(
          added.id,
          credentials: const PlaylistCredentials(
            username: 'userC',
            password: 'pwC',
          ),
          userAgent: 'UA3',
        );
        await updateStarted2.future;

        await expectLater(
          clearFuture,
          throwsA(
            isA<PlaylistException>().having(
              (e) => e.message,
              'message',
              "Another change to this playlist's login was made first. Please try again.",
            ),
          ),
        );

        updateGate2.complete(_updatedM3u);
        final saved = await updateFuture2;
        expect(saved.hasCredentials, isTrue);
        expect(saved.userAgent, 'UA3');
        expect(repo.playlists().single, saved);
        expect(
          await repo.credentials(added.id),
          const PlaylistCredentials(username: 'userC', password: 'pwC'),
        );
        expect(
          (await repo.entries(added.id)).map((e) => e.name),
          ['Beta TV', 'Gamma TV'],
        );
      });
    });
  });
}
