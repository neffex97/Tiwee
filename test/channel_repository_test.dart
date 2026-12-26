import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/repositories/channel_repository_impl.dart';

const String _channelsJson = '''
[
  {"id":"Alpha.us","name":"Alpha TV","alt_names":["Kanal Bir"],"country":"US",
   "categories":["news"],"is_nsfw":false},
  {"id":"Beta.fr","name":"Beta","alt_names":[],"country":"fr",
   "categories":["movies","news"],"is_nsfw":false},
  {"id":"Adult.us","name":"Adult Channel","alt_names":[],"country":"US",
   "categories":["xxx"],"is_nsfw":true}
]
''';

const String _streamsJson = '''
[
  {"channel":"Alpha.us","url":"https://a/live.m3u8","title":"Alpha"},
  {"channel":"Beta.fr","url":"https://b/live.m3u8","title":"Beta"},
  {"channel":"Adult.us","url":"https://x/live.m3u8","title":"Adult"}
]
''';

const String _logosJson = '[{"channel":"Alpha.us","url":"https://a/logo"}]';

const String _countriesJson = '''
[{"name":"United States","code":"US","flag":"🇺🇸","languages":["eng"]}]
''';

class _FakeRemote extends IptvRemoteDataSource {
  int channelCalls = 0;
  int countryCalls = 0;
  int streamCalls = 0;
  int logoCalls = 0;
  bool offline = false;
  bool failStreams = false;
  bool failLogos = false;
  String channels = _channelsJson;
  String streams = _streamsJson;
  String logos = _logosJson;
  String countries = _countriesJson;
  final started = Completer<void>();
  Completer<void>? channelGate;
  Completer<void>? logoGate;

  List<int> get calls => [channelCalls, streamCalls, logoCalls];

  Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));

  void _guard() {
    if (offline) throw ApiException('No internet connection.');
  }

  @override
  Future<Uint8List> getChannelsBytes() async {
    channelCalls++;
    _guard();
    if (!started.isCompleted) started.complete();
    await channelGate?.future;
    return _bytes(channels);
  }

  @override
  Future<Uint8List> getStreamsBytes() async {
    streamCalls++;
    _guard();
    if (failStreams) throw ApiException('Streams unavailable');
    return _bytes(streams);
  }

  @override
  Future<Uint8List> getLogosBytes() async {
    logoCalls++;
    _guard();
    if (failLogos) throw ApiException('Logos unavailable');
    await logoGate?.future;
    return _bytes(logos);
  }

  @override
  Future<String> getCountriesJson() async {
    countryCalls++;
    _guard();
    return countries;
  }
}

class _SlowStore extends CatalogCacheStore {
  _SlowStore(Directory directory) : super(directoryProvider: () async => directory);

  final started = Completer<void>();
  final resume = Completer<void>();

  @override
  Future<CachedPayload?> read(String name) async {
    final cached = await super.read(name);
    started.complete();
    await resume.future;
    return cached;
  }
}

void main() {
  late Directory tempDir;
  late _FakeRemote remote;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tiwee_test');
    remote = _FakeRemote();
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  CatalogCacheStore store({Duration maxAge = const Duration(hours: 12)}) {
    return CatalogCacheStore(
      maxAge: maxAge,
      directoryProvider: () async => tempDir,
    );
  }

  ChannelRepository repository({CatalogCacheStore? cacheStore}) {
    return ChannelRepository(
      remoteDataSource: remote,
      cacheStore: cacheStore ?? store(),
    );
  }

  group('ChannelRepository', () {
    test('hides nsfw channels unless they are asked for', () async {
      final repo = repository();

      expect(
        (await repo.getChannels()).map((channel) => channel.id),
        ['Alpha.us', 'Beta.fr'],
      );
      expect(await repo.getChannels(includeNsfw: true), hasLength(3));
    });

    test('downloads once for concurrent readers', () async {
      final repo = repository();

      await Future.wait([
        repo.getChannels(),
        repo.getChannelsByCategory('news'),
        repo.getChannelsByCountry('US'),
      ]);

      expect(remote.channelCalls, 1);
    });

    test('matches countries regardless of case', () async {
      final repo = repository();

      expect(
        (await repo.getChannelsByCountry('FR')).single.id,
        'Beta.fr',
        reason: 'the API mixes upper and lower case country codes',
      );
    });

    test('matches search terms against names and alternative names', () async {
      final channels = await repository().getChannels();

      expect(
        channels.where((channel) => channel.matches('kanal')).single.id,
        'Alpha.us',
      );
      expect(channels.where((channel) => channel.matches('alpha t')), isNotEmpty);
      expect(channels.where((channel) => channel.matches('nothing')), isEmpty);
    });

    test('serves a fresh disk cache without touching the network', () async {
      final cacheStore = store();
      await repository(cacheStore: cacheStore).getChannels();
      expect(remote.channelCalls, 1);

      // A new repository instance stands in for a fresh app launch.
      final channels =
          await repository(cacheStore: cacheStore).getChannels();

      expect(remote.channelCalls, 1, reason: 'the cache should have served it');
      expect(channels.map((channel) => channel.id), ['Alpha.us', 'Beta.fr']);
    });

    test('serves expired channels before refreshing', () async {
      await repository(cacheStore: store()).getChannels();

      final repo = repository(cacheStore: store(maxAge: Duration.zero));
      final channels = await repo.getChannels();

      expect(channels.map((channel) => channel.id), ['Alpha.us', 'Beta.fr']);
      expect(repo.needsRefresh, isTrue);
      expect(remote.calls, [1, 1, 1]);

      remote.channels = _channelsJson.replaceFirst('Alpha TV', 'New');
      await repo.refresh();
      expect(repo.needsRefresh, isFalse);
      expect((await repo.getChannels()).first.name, 'New');
    });

    for (final failure in ['offline', '[]', 'invalid', '[{}]']) {
      test('keeps memory and disk after failed refresh ($failure)', () async {
        final repo = repository();
        final saved = await repo.getChannels();
        remote
          ..offline = failure == 'offline'
          ..channels = failure;

        await expectLater(repo.refresh(), throwsA(isA<ApiException>()));
        remote.offline = true;
        expect(await repo.getChannels(), saved);
        expect(await repository().getChannels(), saved);
        expect(remote.channelCalls, 2);
      });
    }

    for (final failure in ['offline', '[]', 'invalid']) {
      test('retries only failed streams ($failure)', () async {
        final repo = repository();
        remote
          ..failStreams = failure == 'offline'
          ..streams = failure;

        await expectLater(repo.getChannels(), throwsA(isA<ApiException>()));
        remote
          ..failStreams = false
          ..streams = _streamsJson;
        expect(await repo.getChannels(), hasLength(2));
        expect(remote.calls, [1, 2, 1]);
      });
    }

    test('retries only missing files across recovery attempts', () async {
      final repo = repository();
      remote.failStreams = true;
      await expectLater(
        repo.refresh(reuseRecent: true),
        throwsA(isA<ApiException>()),
      );
      remote.failStreams = false;
      await repo.refresh(reuseRecent: true);
      expect(remote.calls, [1, 2, 1]);
    });

    test('forgets files from a failed manual refresh', () async {
      final repo = repository();
      remote.failStreams = true;
      await expectLater(repo.refresh(), throwsA(isA<ApiException>()));
      remote.failStreams = false;
      await repo.refresh(reuseRecent: true);
      expect(remote.calls, [2, 2, 2]);
    });

    test('does not reuse files beyond their maximum age', () async {
      final repo = ChannelRepository(
        remoteDataSource: remote,
        cacheStore: store(),
        payloadMaxAge: Duration.zero,
      );
      remote.failStreams = true;
      await expectLater(repo.getChannels(), throwsA(isA<ApiException>()));
      remote.failStreams = false;
      await repo.getChannels();
      expect(remote.calls, [2, 2, 2]);
    });

    for (final failure in ['offline', 'invalid']) {
      test('shows channels and recovers only logos ($failure)', () async {
        final repo = repository();
        remote
          ..failLogos = failure == 'offline'
          ..logos = failure;
        expect((await repo.getChannels()).first.logo, isNull);
        expect(repo.needsRefresh, isTrue);
        expect((await store().read('catalog.json'))!.isFresh, isFalse);

        remote
          ..failLogos = false
          ..logos = _logosJson;
        await repo.refresh(reuseRecent: true);
        expect(remote.calls, [1, 1, 2]);
        expect((await repo.getChannels()).first.logo, 'https://a/logo');
        expect(repo.needsRefresh, isFalse);
        expect((await store().read('catalog.json'))!.isFresh, isTrue);
      });
    }

    for (final recovering in [false, true]) {
      test('manual refresh gets all files (recovering: $recovering)', () async {
        final repo = repository();
        remote.failLogos = true;
        await repo.getChannels();
        remote
          ..failLogos = false
          ..channels = _channelsJson.replaceFirst('Alpha TV', 'New');
        final gate = Completer<void>();
        remote.logoGate = gate;
        final recovery = recovering ? repo.refresh(reuseRecent: true) : null;
        final first = repo.refresh();
        final second = repo.refresh();
        gate.complete();
        await recovery;
        await Future.wait([first, second]);

        expect(remote.calls, [2, 2, if (recovering) 3 else 2]);
        expect((await repo.getChannels()).first.name, 'New');
      });
    }

    test('keeps known logos when a refresh misses artwork', () async {
      final repo = repository();
      await repo.getChannels();
      remote.failLogos = true;
      await repo.refresh();
      expect((await repo.getChannels()).first.logo, 'https://a/logo');
      expect(repo.needsRefresh, isFalse);
      expect((await store().read('catalog.json'))!.isFresh, isFalse);
    });

    test('abandons a stalled logo request after one recovery', () async {
      final repo = ChannelRepository(
        remoteDataSource: remote,
        cacheStore: store(),
        logoPatience: const Duration(milliseconds: 2),
        refreshLogoPatience: const Duration(milliseconds: 2),
      );
      final stalled = Completer<void>();
      remote.logoGate = stalled;
      expect((await repo.getChannels()).first.logo, isNull);
      expect(repo.needsRefresh, isTrue);
      await repo.refresh(reuseRecent: true);
      expect(repo.needsRefresh, isFalse);
      expect(remote.calls, [1, 1, 1]);

      remote.logoGate = null;
      await repo.refresh();
      expect(remote.calls, [2, 2, 2]);
      expect((await repo.getChannels()).first.logo, 'https://a/logo');
      stalled.completeError(ApiException('Late failure'));
    });

    test('refresh joins a first download', () async {
      final repo = repository();
      final gate = Completer<void>();
      remote.channelGate = gate;
      final loading = repo.getChannels();
      await remote.started.future;
      final refresh = repo.refresh();
      gate.complete();
      await loading;
      await refresh;
      expect(remote.calls, [1, 1, 1]);
    });

    test('late disk data cannot replace a completed refresh', () async {
      await repository().getChannels();
      final cache = _SlowStore(tempDir);
      final repo = repository(cacheStore: cache);
      final loading = repo.getChannels();
      await cache.started.future;
      remote.channels = _channelsJson.replaceFirst('Alpha TV', 'New');
      await repo.refresh();
      cache.resume.complete();
      expect((await loading).first.name, 'New');
      expect((await repo.getChannels()).first.name, 'New');
      expect(remote.channelCalls, 2);
    });

    test('reports the failure when there is nothing cached', () async {
      remote.offline = true;

      await expectLater(
        repository().getChannels(),
        throwsA(isA<ApiException>()),
      );
    });

    test('refresh downloads the catalog again', () async {
      final cacheStore = store();
      final repo = repository(cacheStore: cacheStore);
      await repo.getChannels();

      await repo.refresh();
      expect(remote.channelCalls, 2);
      await repo.getChannels();

      expect(remote.channelCalls, 2);
    });
  });

  group('CountryRepository', () {
    test('serves stale countries and replaces them only on success', () async {
      CountryRepository countries() => CountryRepository(
            remoteDataSource: remote,
            cacheStore: store(),
          );

      await countries().getCountries();
      await store().expire('countries.json');
      final repo = countries();
      expect((await repo.getCountries()).single.code, 'US');
      expect(remote.countryCalls, 1);
      expect(repo.needsRefresh, isTrue);

      remote.countries = '[]';
      await expectLater(repo.refresh(), throwsA(isA<ApiException>()));
      expect((await repo.getCountries()).single.code, 'US');
      expect((await countries().getCountries()).single.code, 'US');
      expect(repo.needsRefresh, isTrue);

      remote.countries = _countriesJson.replaceFirst('United States', 'USA');
      await repo.refresh();
      expect(repo.needsRefresh, isFalse);
      expect((await repo.getCountries()).single.name, 'USA');
      expect((await countries().getCountries()).single.name, 'USA');
      expect(remote.countryCalls, 3);
    });

    test('caches countries across instances', () async {
      final cacheStore = store();
      final first = CountryRepository(
        remoteDataSource: remote,
        cacheStore: cacheStore,
      );
      expect((await first.getCountries()).single.code, 'US');

      final second = CountryRepository(
        remoteDataSource: remote,
        cacheStore: cacheStore,
      );
      expect(await second.getCountryByCode('us'), isNotNull);
      expect(remote.countryCalls, 1);
    });

    test('survives an offline start with a stale cache', () async {
      await CountryRepository(
        remoteDataSource: remote,
        cacheStore: store(),
      ).getCountries();

      remote.offline = true;
      final countries = await CountryRepository(
        remoteDataSource: remote,
        cacheStore: store(maxAge: Duration.zero),
      ).getCountries();

      expect(countries.single.name, 'United States');
    });
  });
}
