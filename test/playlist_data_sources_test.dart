import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/playlist_cache_codec.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';

import 'helpers.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _OptimisticFailingPrefs extends Fake implements SharedPreferences {
  final Map<String, Object> _store = <String, Object>{};
  bool failPlaylistsWrite = false;
  bool throwOnPlaylistsWrite = false;

  @override
  String? getString(String key) => _store[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    _store[key] = value;
    if (key == 'custom_playlists') {
      if (throwOnPlaylistsWrite) throw Exception('write error');
      if (failPlaylistsWrite) return false;
    }
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _store.remove(key);
    return true;
  }
}

void main() {
  group('PlaylistRemoteDataSource', () {
    test('rejects non-http(s) URLs with ApiException without leaking the URL',
        () async {
      final dataSource = PlaylistRemoteDataSource();
      const url = 'ftp://user:secret@example.com/list.m3u?token=abc';

      await expectLater(
        () => dataSource.fetch(url),
        throwsA(
          isA<ApiException>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              isNot(contains('secret')),
              isNot(contains('example.com')),
              isNot(contains('ftp://')),
            ),
          ),
        ),
      );
    });

    test('connection error message never leaks credentials or host', () async {
      const secretUrl = 'http://u:secret@host/list.m3u?password=secret';
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            message: 'Failed connecting to $secretUrl',
          );
        });

      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await expectLater(
        () => dataSource.fetch(secretUrl),
        throwsA(
          isA<ApiException>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              isNot(contains('secret')),
              isNot(contains('host')),
            ),
          ),
        ),
      );
    });

    test('throws ApiException on empty body', () async {
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => ResponseBody.fromBytes(const <int>[], 200),
        );
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await expectLater(
        () => dataSource.fetch('https://example.com/empty.m3u'),
        throwsA(isA<ApiException>()),
      );
    });

    test('throws ApiException on body larger than 64 MiB', () async {
      const overCap = 64 * 1024 * 1024 + 1;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response<List<int>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: Uint8List(overCap),
                ),
              );
            },
          ),
        );
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await expectLater(
        () => dataSource.fetch('https://example.com/huge.m3u'),
        throwsA(isA<ApiException>()),
      );
    });

    test('decodes valid and malformed UTF-8 bytes without failing', () async {
      final payload = <int>[
        ...utf8.encode('#EXTM3U\n#EXTINF:-1,Caf'),
        0xFF,
        ...utf8.encode(' TV\nhttp://stream.example.com/live\n'),
      ];
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => ResponseBody.fromBytes(payload, 200),
        );
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      final result = await dataSource.fetch('https://example.com/list.m3u');
      expect(result, startsWith('#EXTM3U'));
      expect(result, contains('\uFFFD'));
    });
  });

  group('playlist_cache_codec', () {
    test('round-trips entries including userAgent, referrer, and kind',
        () async {
      const entries = <PlaylistEntry>[
        PlaylistEntry(
          name: 'Alpha Live',
          url: 'https://example.com/live.m3u8',
          kind: MediaKind.live,
          group: 'News',
          logo: 'https://example.com/logo.png',
          tvgId: 'alpha.us',
          country: 'US',
          userAgent: 'Tiwee/1.0',
          referrer: 'https://ref.example.com',
        ),
        PlaylistEntry(
          name: 'Space Movie',
          url: 'https://example.com/movie/space.mp4',
          kind: MediaKind.movie,
        ),
        PlaylistEntry(
          name: 'Show Ep 1',
          url: 'https://example.com/series/show/ep1.m3u8',
          kind: MediaKind.series,
          group: 'Drama',
        ),
      ];

      final encoded = encodePlaylistEntries(entries);
      expect(decodePlaylistEntries(encoded), entries);

      final bgEncoded = await encodePlaylistEntriesInBackground(entries);
      final bgDecoded = await decodePlaylistEntriesInBackground(bgEncoded);
      expect(bgDecoded, entries);
    });

    test('returns empty list for unsupported version or invalid JSON', () {
      expect(decodePlaylistEntries('{"v":99,"e":[]}'), isEmpty);
      expect(decodePlaylistEntries('not json'), isEmpty);
    });
  });

  group('PreferencesStore playlists', () {
    test('round-trips playlists and returns empty for corrupt JSON', () async {
      final prefs = await mockPreferences();
      final store = PreferencesStore(prefs);

      final items = <Playlist>[
        Playlist(
          id: 'p1',
          name: 'First',
          url: 'https://example.com/1.m3u',
          addedAt: DateTime.utc(2026, 12, 5, 10),
          updatedAt: DateTime.utc(2026, 12, 5, 11),
          channelCount: 12,
        ),
        Playlist(
          id: 'p2',
          name: 'Second',
          url: 'https://example.com/2.m3u',
          isAdult: true,
          addedAt: DateTime.utc(2026, 12, 5, 12),
        ),
      ];

      await store.savePlaylists(items);
      expect(store.playlists(), items);

      await prefs.setString('custom_playlists', '{not-valid-json');
      expect(store.playlists(), isEmpty);
    });

    test(
        'savePlaylists rolls back in-memory value and throws StateError when write fails',
        () async {
      final prefs = _OptimisticFailingPrefs();
      final store = PreferencesStore(prefs);
      final first = Playlist(
        id: 'p1',
        name: 'First',
        url: 'https://example.com/1.m3u',
        addedAt: DateTime.utc(2026, 12, 5),
      );
      final second = Playlist(
        id: 'p2',
        name: 'Second',
        url: 'https://example.com/2.m3u',
        addedAt: DateTime.utc(2026, 12, 5, 1),
      );

      // Failure when nothing was previously stored rolls back to empty.
      prefs.failPlaylistsWrite = true;
      await expectLater(
        () => store.savePlaylists([first]),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not save playlists.',
          ),
        ),
      );
      expect(store.playlists(), isEmpty);

      // Seed a previous list, then fail with false and with a thrown exception.
      prefs.failPlaylistsWrite = false;
      await store.savePlaylists([first]);
      expect(store.playlists(), [first]);

      prefs.failPlaylistsWrite = true;
      await expectLater(
        () => store.savePlaylists([first, second]),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not save playlists.',
          ),
        ),
      );
      expect(store.playlists(), [first]);

      prefs
        ..failPlaylistsWrite = false
        ..throwOnPlaylistsWrite = true;
      await expectLater(
        () => store.savePlaylists([first, second]),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Could not save playlists.',
          ),
        ),
      );
      expect(store.playlists(), [first]);
    });
  });

  group('CatalogCacheStore.tryWrite', () {
    test('returns true on success and false when directory provider throws',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('tiwee_cache_test');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final store = CatalogCacheStore(directoryProvider: () async => tempDir);
      expect(await store.tryWrite('playlist_p1.json', 'payload'), isTrue);
      expect((await store.read('playlist_p1.json'))?.contents, 'payload');

      final brokenStore = CatalogCacheStore(
        directoryProvider: () async =>
            throw const FileSystemException('no dir'),
      );
      expect(await brokenStore.tryWrite('playlist_p1.json', 'x'), isFalse);
    });

    test('preserves existing file when writing temp file fails', () async {
      final tempDir = await Directory.systemTemp.createTemp('tiwee_cache_test');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final store = CatalogCacheStore(directoryProvider: () async => tempDir);
      final cacheDir = Directory('${tempDir.path}/tiwee')
        ..createSync(recursive: true);
      final target = File('${cacheDir.path}/playlist_p1.json')
        ..writeAsStringSync('old');
      Directory('${target.path}.tmp').createSync();

      expect(await store.tryWrite('playlist_p1.json', 'new'), isFalse);
      expect(target.readAsStringSync(), 'old');
      expect((await store.read('playlist_p1.json'))?.contents, 'old');
    });

    test('overwrites existing file atomically and leaves no .tmp file behind',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('tiwee_cache_test');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final store = CatalogCacheStore(directoryProvider: () async => tempDir);
      expect(await store.tryWrite('playlist_p1.json', 'old'), isTrue);
      expect(await store.tryWrite('playlist_p1.json', 'new'), isTrue);

      expect((await store.read('playlist_p1.json'))?.contents, 'new');
      expect(
        File('${tempDir.path}/tiwee/playlist_p1.json.tmp').existsSync(),
        isFalse,
      );
    });
  });
}
