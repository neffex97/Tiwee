/// Run with `flutter test benchmark/catalog_benchmark.dart`.
/// These are computer timings, not phone timings. Compare versions on the
/// same computer using the same benchmark file.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/catalog_assembler.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/repositories/channel_repository_impl.dart';

const _playable = 8000;
final _results = <String>[];

String _row(String name, String median, String fastest, String slowest) =>
    '${name.padRight(34)}${median.padLeft(13)}'
    '${fastest.padLeft(13)}${slowest.padLeft(13)}';

Future<void> _median(
  String name,
  Future<void> Function() body, {
  int runs = 7,
}) async {
  await body();
  final times = <int>[];
  for (var i = 0; i < runs; i++) {
    final watch = Stopwatch()..start();
    await body();
    watch.stop();
    times.add(watch.elapsedMicroseconds);
  }
  times.sort();
  String ms(num us) => (us / 1000).toStringAsFixed(1);
  final middle = (times[(runs - 1) ~/ 2] + times[runs ~/ 2]) / 2;
  _results.add(_row(name, ms(middle), ms(times.first), ms(times.last)));
}

/// Only a quarter of the channels have streams. Some have several qualities.
class _Downloads {
  _Downloads() {
    final random = Random(1);
    const countries = ['GB', 'US', 'FR', 'DE', 'BR', 'ES'];
    const names = ['Atlas News', 'Arena Sports', 'Music TV', 'World TV'];
    const categories = ['news', 'sports', 'music', 'general'];
    final regions = List.generate(
      32000,
      (_) => countries[random.nextInt(countries.length)],
    );
    String id(int i) => 'Station$i.${regions[i].toLowerCase()}';
    String name(int i) => i == 3 ? 'BBC One' : '${names[i % 4]} $i';

    channels = utf8.encode(
      jsonEncode([
        for (var i = 0; i < regions.length; i++)
          {
            'id': id(i),
            'name': name(i),
            'alt_names': [if (i % 5 == 0) 'TV $i'],
            'network': i.isEven ? 'Regional TV' : null,
            'owners': ['Media Group ${random.nextInt(500)}'],
            'country': regions[i],
            'subdivision': null,
            'city': null,
            'broadcast_area': ['c/${regions[i]}'],
            'languages': ['eng'],
            'categories': [categories[i % 4]],
            'is_nsfw': i >= _playable && i % 100 == 0,
            'launched': i % 3 == 0 ? '2005-04-01' : null,
            'closed': i >= _playable && i % 10 == 0 ? '2021-08-31' : null,
            'replaced_by': null,
            'website': 'https://station$i.example.org/',
          },
      ]),
    );
    streams = utf8.encode(
      jsonEncode([
        for (var i = 0; i < 18700; i++)
          {
            'channel': id(i % _playable),
            'feed': null,
            'title': name(i % _playable),
            'url': 'https://live.example.org/hls/station$i/master.m3u8',
            'quality': const ['1080p', '720p', '480p'][i ~/ _playable],
            'user_agent': i % 20 == 0 ? 'Mozilla/5.0' : null,
            'referrer': null,
          },
      ]),
    );
    logos = utf8.encode(
      jsonEncode([
        for (var i = 0; i < 36000; i++)
          {
            'channel': id(i % regions.length),
            'feed': null,
            'tags': [if (i.isEven) 'horizontal'],
            'width': 512,
            'height': 288,
            'format': 'PNG',
            'in_use': i < regions.length,
            'url': 'https://images.example.org/logos/station$i.png',
          },
      ]),
    );
  }

  late final Uint8List channels;
  late final Uint8List streams;
  late final Uint8List logos;

  Future<AssembledCatalog> build() => assembleCatalogInBackground(
    channelsJson: channels,
    streamsJson: streams,
    logosJson: logos,
  );
}

class _FakeRemote extends IptvRemoteDataSource {
  _FakeRemote(this.data, {this.delay = Duration.zero, this.failLogos = false});

  final _Downloads data;
  final Duration delay;
  final bool failLogos;

  @override
  Future<Uint8List> getChannelsBytes() =>
      Future.delayed(delay, () => data.channels);

  @override
  Future<Uint8List> getStreamsBytes() =>
      Future.delayed(delay, () => data.streams);

  @override
  Future<Uint8List> getLogosBytes() async {
    await Future<void>.delayed(delay);
    if (failLogos) throw ApiException('Logos unavailable');
    return data.logos;
  }
}

class _NoChannels implements Exception {}

void main() {
  late _Downloads data;
  late AssembledCatalog saved;
  final directories = <Directory>[];

  setUpAll(() async {
    data = _Downloads();
    saved = await data.build();
  });

  Future<Directory> temporaryDirectory() async {
    final directory = await Directory.systemTemp.createTemp('tiwee_bench_');
    directories.add(directory);
    return directory;
  }

  tearDown(() async {
    for (final directory in directories) {
      await directory.delete(recursive: true);
    }
    directories.clear();
  });

  tearDownAll(() {
    debugPrint(
      [
        '',
        _row('Catalog (ms)', 'Median', 'Fastest', 'Slowest'),
        ..._results,
      ].join('\n'),
    );
  });

  test('build catalog', () async {
    await _median('Build from downloads', () async {
      final catalog = await data.build();
      expect(catalog.channels, hasLength(_playable));
    });
  });

  test('decode saved catalog', () async {
    await _median('Decode saved list', () async {
      final channels = await decodeCatalogInBackground(saved.cachePayload);
      expect(channels, hasLength(_playable));
    });
  });

  test('search all channels', () async {
    const hits = {'a': 4000, 'news': 2000, 'bbc one': 1, 'zzzz': 0};
    for (final entry in hits.entries) {
      await _median('Search "${entry.key}"', () async {
        final count = saved.channels.where((c) => c.matches(entry.key)).length;
        expect(count, entry.value);
      });
    }
  });

  Future<void> savedStart(String name, {required bool expired}) async {
    final directory = await temporaryDirectory();
    final cache = Directory('${directory.path}/tiwee');
    await cache.create();
    await File('${cache.path}/catalog.json').writeAsString(saved.cachePayload);
    final remote = _FakeRemote(
      data,
      delay: expired ? const Duration(seconds: 2) : Duration.zero,
    );
    await _median(name, () async {
      final repository = ChannelRepository(
        remoteDataSource: remote,
        cacheStore: CatalogCacheStore(
          directoryProvider: () async => directory,
          maxAge: expired ? Duration.zero : const Duration(hours: 12),
        ),
      );
      expect(await repository.getChannels(), hasLength(_playable));
    }, runs: expired ? 3 : 7);
  }

  test('start with fresh cache', () {
    return savedStart('Fresh cache', expired: false);
  });

  test('start with expired cache', () {
    return savedStart('Expired cache (2 s downloads)', expired: true);
  });

  test('first start without logos', () async {
    const name = 'Empty cache, logos failed';
    final remote = _FakeRemote(data, failLogos: true);
    final empty = [await temporaryDirectory(), await temporaryDirectory()];
    // Both attempts start empty even when the warm-up saves a catalog.
    try {
      await _median(name, () async {
        final directory = empty.removeLast();
        final repository = ChannelRepository(
          remoteDataSource: remote,
          cacheStore: CatalogCacheStore(
            directoryProvider: () async => directory,
          ),
        );
        final int count;
        try {
          count = (await repository.getChannels()).length;
        } catch (_) {
          if (empty.isNotEmpty) return; // Warm-up on older versions.
          throw _NoChannels();
        }
        expect(count, _playable);
      }, runs: 1);
    } on _NoChannels {
      _results.add(_row(name, 'no channels', '-', '-'));
    }
  });
}
