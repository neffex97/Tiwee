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
import 'package:tiwee/domain/entities/playlist_credentials.dart';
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

    test('refuses initial request URL with userinfo without sending request',
        () async {
      var requests = 0;
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await expectLater(
        () => dataSource.fetch('https://u:p@h/l.m3u'),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'Enter the login in the username and password fields instead of the address.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  isNot(contains('u:p')),
                  isNot(contains('l.m3u')),
                ),
              ),
        ),
      );
      expect(requests, 0);
    });

    test('refuses redirect target with userinfo without making second request',
        () async {
      var requests = 0;
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['https://u:p@other/x.m3u'],
            },
          );
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await expectLater(
        () => dataSource.fetch('https://example.com/list.m3u'),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'Enter the login in the username and password fields instead of the address.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  isNot(contains('u:p')),
                  isNot(contains('other')),
                  isNot(contains('x.m3u')),
                ),
              ),
        ),
      );
      expect(requests, 1);
    });

    test('connection error message never leaks credentials or host', () async {
      const secretUrl = 'http://host/list.m3u?password=secret';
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

    test('sends exact Basic Authorization and User-Agent headers', () async {
      final capturedHeaders = <Map<String, dynamic>>[];
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          capturedHeaders.add(Map<String, dynamic>.from(options.headers));
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);
      const creds = PlaylistCredentials(username: 'u@x', password: 'p:w/ü');

      await dataSource.fetch(
        'https://example.com/list.m3u',
        basicAuth: creds,
        userAgent: '  Tiwee/2.0  ',
      );

      expect(capturedHeaders, hasLength(1));
      final expectedAuth = 'Basic ${base64.encode(utf8.encode('u@x:p:w/ü'))}';
      expect(capturedHeaders.single['Authorization'], expectedAuth);
      expect(capturedHeaders.single['User-Agent'], 'Tiwee/2.0');
    });

    test('omits Authorization when basicAuth is null', () async {
      late Map<String, dynamic> headers;
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          headers = Map<String, dynamic>.from(options.headers);
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      await dataSource.fetch(
        'https://example.com/list.m3u',
        userAgent: '   ',
      );

      expect(headers.containsKey('Authorization'), isFalse);
      expect(headers.containsKey('User-Agent'), isFalse);
    });

    test('keeps Authorization on same-origin redirect', () async {
      final seen = <({Uri uri, Object? auth, Object? ua})>[];
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          seen.add(
            (
              uri: options.uri,
              auth: options.headers['Authorization'],
              ua: options.headers['User-Agent'],
            ),
          );
          if (seen.length == 1) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['https://example.com:443/v2/list.m3u'],
              },
            );
          }
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);
      const creds = PlaylistCredentials(username: 'u', password: 'p');

      final body = await dataSource.fetch(
        'https://example.com/list.m3u',
        basicAuth: creds,
        userAgent: 'Tiwee/1.0',
      );

      expect(body, '#EXTM3U\n');
      expect(seen, hasLength(2));
      expect(seen[0].auth, 'Basic ${base64.encode(utf8.encode('u:p'))}');
      expect(seen[1].auth, seen[0].auth);
      expect(seen[1].ua, 'Tiwee/1.0');
    });

    test('drops Authorization on cross-origin redirect and never re-attaches',
        () async {
      final seen = <({Uri uri, Object? auth})>[];
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          seen.add(
            (
              uri: options.uri,
              auth: options.headers['Authorization'],
            ),
          );
          if (seen.length == 1) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['https://cdn.other.com/list.m3u'],
              },
            );
          }
          if (seen.length == 2) {
            return ResponseBody.fromString(
              '',
              307,
              headers: {
                'location': ['https://example.com/final.m3u'],
              },
            );
          }
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      final body = await dataSource.fetch(
        'https://example.com/list.m3u',
        basicAuth: const PlaylistCredentials(username: 'u', password: 'secret'),
      );

      expect(body, '#EXTM3U\n');
      expect(seen, hasLength(3));
      expect(seen[0].auth, isNotNull);
      expect(seen[1].auth, isNull);
      expect(seen[2].auth, isNull);
    });

    test(
        'refuses https to http redirect with basicAuth for same and different host without second request',
        () async {
      for (final target in [
        'http://example.com/list.m3u',
        'http://other.com/list.m3u',
      ]) {
        var requests = 0;
        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
            requests++;
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': [target],
              },
            );
          });
        final dataSource = PlaylistRemoteDataSource(dio: dio);

        await expectLater(
          () => dataSource.fetch(
            'https://example.com/list.m3u',
            basicAuth: const PlaylistCredentials(
              username: 'alice',
              password: 'secret',
            ),
          ),
          throwsA(
            isA<ApiException>()
                .having(
                  (e) => e.message,
                  'message',
                  'The playlist server redirected to an insecure address.',
                )
                .having(
                  (e) => e.toString(),
                  'toString',
                  allOf(
                    isNot(contains('example.com')),
                    isNot(contains('other.com')),
                    isNot(contains('alice')),
                    isNot(contains('secret')),
                  ),
                ),
          ),
        );
        expect(requests, 1);
      }
    });

    test('allows https to http redirect when no credentials are attached',
        () async {
      var requests = 0;
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          if (requests == 1) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['http://example.com/list.m3u'],
              },
            );
          }
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final dataSource = PlaylistRemoteDataSource(dio: dio);

      final body = await dataSource.fetch('https://example.com/list.m3u');
      expect(body, '#EXTM3U\n');
      expect(requests, 2);
    });

    test('credentialedUrl enforces downgrade and cross-origin rules', () async {
      // 1. https -> http refused without making second request.
      var requests = 0;
      final downgradeDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['http://panel.example.com/get.php'],
            },
          );
        });
      await expectLater(
        () => PlaylistRemoteDataSource(dio: downgradeDio).fetch(
          'https://panel.example.com/get.php?username=u&password=secret',
          credentialedUrl: true,
        ),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'The playlist server redirected to an insecure address.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  isNot(contains('panel.example.com')),
                  isNot(contains('secret')),
                ),
              ),
        ),
      );
      expect(requests, 1);

      // 2. Cross-origin refused without making second request.
      requests = 0;
      final crossOriginDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['https://other.example.com/get.php'],
            },
          );
        });
      await expectLater(
        () => PlaylistRemoteDataSource(dio: crossOriginDio).fetch(
          'https://panel.example.com/get.php?username=u&password=secret',
          credentialedUrl: true,
        ),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'The playlist server redirected to a different address. '
                    'Enter that address as the server instead.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  isNot(contains('panel.example.com')),
                  isNot(contains('other.example.com')),
                  isNot(contains('secret')),
                ),
              ),
        ),
      );
      expect(requests, 1);

      // 3. Same-origin redirect is followed.
      requests = 0;
      final sameOriginDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requests++;
          if (requests == 1) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['/v2/get.php?username=u&password=secret'],
              },
            );
          }
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      final body = await PlaylistRemoteDataSource(dio: sameOriginDio).fetch(
        'https://panel.example.com/get.php?username=u&password=secret',
        credentialedUrl: true,
      );
      expect(body, '#EXTM3U\n');
      expect(requests, 2);
    });

    test('follows 5 redirects and fails on 6th redirect', () async {
      var hops = 0;
      final fiveHopsDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          hops++;
          if (hops <= 5) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['/hop/$hops'],
              },
            );
          }
          return ResponseBody.fromString('#EXTM3U\n', 200);
        });
      expect(
        await PlaylistRemoteDataSource(dio: fiveHopsDio)
            .fetch('https://example.com/start'),
        '#EXTM3U\n',
      );
      expect(hops, 6);

      var sixHops = 0;
      final sixHopsDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          sixHops++;
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['/hop/$sixHops'],
            },
          );
        });
      await expectLater(
        () => PlaylistRemoteDataSource(dio: sixHopsDio).fetch(
          'https://example.com/start',
          basicAuth:
              const PlaylistCredentials(username: 'u', password: 'secret'),
        ),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'Too many redirects while loading the playlist.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  isNot(contains('example.com')),
                  isNot(contains('secret')),
                ),
              ),
        ),
      );
    });

    test('rejects non-http redirect targets and 3xx without Location',
        () async {
      final ftpRedirectDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['ftp://other.example.com/list.m3u'],
            },
          ),
        );
      await expectLater(
        () => PlaylistRemoteDataSource(dio: ftpRedirectDio)
            .fetch('https://example.com/list.m3u'),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'Please enter a valid http or https URL.',
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains('other.example.com')),
              ),
        ),
      );

      final missingLocationDio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => ResponseBody.fromString('', 302),
        );
      await expectLater(
        () => PlaylistRemoteDataSource(dio: missingLocationDio)
            .fetch('https://example.com/list.m3u'),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'The server rejected the playlist request.',
              )
              .having((e) => e.statusCode, 'statusCode', 302),
        ),
      );
    });

    test('maps 401 and 403 to login rejection message with statusCode',
        () async {
      for (final code in [401, 403]) {
        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter(
            (_) async => ResponseBody.fromString('Unauthorized', code),
          );
        final dataSource = PlaylistRemoteDataSource(dio: dio);

        await expectLater(
          () => dataSource.fetch(
            'https://example.com/list.m3u',
            basicAuth: const PlaylistCredentials(
              username: 'alice',
              password: 'secret',
            ),
          ),
          throwsA(
            isA<ApiException>()
                .having(
                  (e) => e.message,
                  'message',
                  'The provider rejected the login. Check your username and password.',
                )
                .having((e) => e.statusCode, 'statusCode', code)
                .having(
                  (e) => e.toString(),
                  'toString',
                  allOf(
                    isNot(contains('example.com')),
                    isNot(contains('alice')),
                    isNot(contains('secret')),
                  ),
                ),
          ),
        );
      }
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
