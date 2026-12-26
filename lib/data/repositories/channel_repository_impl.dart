import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tiwee/core/utils/single_flight.dart';
import 'package:tiwee/data/catalog_assembler.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';

/// Implementation of channel repository
/// Follows Interface Segregation and Dependency Inversion principles
class ChannelRepository implements IChannelRepository {
  ChannelRepository({
    required this._remoteDataSource,
    CatalogCacheStore? cacheStore,
    this.logoPatience = _kLogoPatience,
    this.refreshLogoPatience = _kRefreshLogoPatience,
    this.payloadMaxAge = _kPayloadMaxAge,
  }) : _cacheStore = cacheStore ?? CatalogCacheStore();

  static const String _cacheFileName = 'catalog.json';

  final IptvRemoteDataSource _remoteDataSource;
  final CatalogCacheStore _cacheStore;

  /// How long channels that are ready wait for their logos.
  static const Duration _kLogoPatience = Duration(seconds: 3);

  /// The same for a refresh, which has channels on screen already.
  static const Duration _kRefreshLogoPatience = Duration(seconds: 30);

  /// How long a file that did arrive is kept for the next attempt.
  static const Duration _kPayloadMaxAge = Duration(minutes: 10);

  final Duration logoPatience;
  final Duration refreshLogoPatience;
  final Duration payloadMaxAge;
  final _payloads = <String, ({DateTime startedAt, Future<Uint8List> bytes})>{};
  final SingleFlight<void> _downloading = SingleFlight();
  bool _reusingFiles = false;
  List<ChannelEntity>? _channels;
  bool _needsRefresh = false;

  @override
  bool get needsRefresh => _needsRefresh;

  /// Shared so concurrent readers — the menu and a category page opened right
  /// away — trigger a single download.
  final SingleFlight<List<ChannelEntity>> _loading = SingleFlight();

  Future<List<ChannelEntity>> _loadCatalog() {
    final loaded = _channels;
    if (loaded != null) return Future.value(loaded);

    return _loading.run(_fetchCatalog);
  }

  Future<List<ChannelEntity>> _fetchCatalog() async {
    final cached = await _cacheStore.read(_cacheFileName);

    final channels = cached == null
        ? null
        : await decodeCatalogInBackground(cached.contents);
    if (_channels != null) return _channels!;
    if (cached != null && channels != null && channels.isNotEmpty) {
      _channels = channels;
      _needsRefresh = !cached.isFresh;
      return channels;
    }

    await _downloading.run(() => _download(logoPatience, isFirstLoad: true));
    return _channels!;
  }

  Future<Uint8List> _payload(String name, Future<Uint8List> Function() fetch) {
    final now = DateTime.now();
    final saved = _payloads[name];
    if (saved != null && now.difference(saved.startedAt) < payloadMaxAge) {
      return saved.bytes;
    }

    final bytes = Future<Uint8List>.sync(fetch);
    _payloads[name] = (startedAt: now, bytes: bytes);
    // Logos may fail before the other files arrive, or after we gave up.
    bytes
        .then<void>(
          (_) {},
          onError: (Object error) {
            if (identical(_payloads[name]?.bytes, bytes)) {
              _payloads.remove(name);
            }
          },
        )
        .ignore();
    return bytes;
  }

  @override
  Future<void> refresh({bool reuseRecent = false}) async {
    while (true) {
      final flight = _downloading.run(() async {
        if (!reuseRecent) _payloads.clear();
        try {
          await _download(refreshLogoPatience, isFirstLoad: false);
          _payloads.clear();
        } catch (_) {
          if (!reuseRecent) _payloads.clear();
          rethrow;
        }
      });

      if (reuseRecent || !_reusingFiles) return flight;
      // A manual refresh needs a full download after this recovery finishes.
      try {
        await flight;
      } catch (_) {
        // Only the result of the full download matters to this caller.
      }
    }
  }

  Future<void> _download(
    Duration logoPatience, {
    required bool isFirstLoad,
  }) async {
    _reusingFiles = _payloads.isNotEmpty;
    final channels = _payload('channels', _remoteDataSource.getChannelsBytes);
    final streams = _payload('streams', _remoteDataSource.getStreamsBytes);
    final logos = _payload('logos', _remoteDataSource.getLogosBytes);
    final requiredFiles = await Future.wait([channels, streams]);

    Uint8List? artwork;
    try {
      artwork = await logos.timeout(logoPatience);
    } on TimeoutException {
      if (!isFirstLoad && identical(_payloads['logos']?.bytes, logos)) {
        _payloads.remove('logos');
      }
    } catch (_) {
      // Artwork is optional.
    }

    final AssembledCatalog assembled;
    try {
      assembled = await assembleCatalogInBackground(
        channelsJson: requiredFiles[0],
        streamsJson: requiredFiles[1],
        logosJson: artwork,
        knownLogos: {
          for (final channel in _channels ?? const <ChannelEntity>[])
            if (channel.logo != null) channel.id: channel.logo!,
        },
      );
      if (assembled.channels.isEmpty) {
        throw ApiException('The channel list arrived empty.');
      }
    } on MalformedPayloadException catch (error) {
      _payloads.remove(error.name);
      throw ApiException('Could not read ${error.name}.json.');
    } catch (_) {
      _payloads.clear();
      rethrow;
    }

    if (!assembled.hasLogos && artwork != null) {
      _payloads.remove('logos');
    }
    _channels = assembled.channels;
    _needsRefresh = !assembled.hasLogos && isFirstLoad;
    await _cacheStore.tryWrite(_cacheFileName, assembled.cachePayload);
    if (!assembled.hasLogos) await _cacheStore.expire(_cacheFileName);
    if (isFirstLoad && assembled.hasLogos) _payloads.clear();
  }

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    final channels = await _loadCatalog();

    if (includeNsfw) return channels;
    return channels.where((channel) => !channel.isNsfw).toList();
  }

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async {
    final channels = await getChannels();

    return channels
        .where((channel) => channel.categories.contains(categoryId))
        .toList();
  }

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async {
    final channels = await getChannels();
    final code = countryCode.toUpperCase();

    return channels
        .where((channel) => channel.country.toUpperCase() == code)
        .toList();
  }

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async {
    final channels = await _loadCatalog();

    for (final channel in channels) {
      if (channel.id == channelId) return channel;
    }
    return null;
  }
}

/// Implementation of category repository
class CategoryRepository implements ICategoryRepository {
  CategoryRepository({
    required IptvRemoteDataSource remoteDataSource,
    CatalogCacheStore? cacheStore,
  }) : _list = _SavedList(
         cacheStore: cacheStore ?? CatalogCacheStore(),
         fileName: 'categories.json',
         fetch: remoteDataSource.getCategoriesJson,
         parse: (json) =>
             parseCategories(json).map((model) => model.toEntity()).toList(),
       );

  final _SavedList<CategoryEntity> _list;

  @override
  bool get needsRefresh => _list.needsRefresh;

  @override
  Future<void> refresh({bool reuseRecent = false}) => _list.refresh();

  @override
  Future<List<CategoryEntity>> getCategories() => _list.load();

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async {
    final categories = await getCategories();

    for (final category in categories) {
      if (category.id == categoryId) return category;
    }
    return null;
  }
}

/// Implementation of country repository
class CountryRepository implements ICountryRepository {
  CountryRepository({
    required IptvRemoteDataSource remoteDataSource,
    CatalogCacheStore? cacheStore,
  }) : _list = _SavedList(
         cacheStore: cacheStore ?? CatalogCacheStore(),
         fileName: 'countries.json',
         fetch: remoteDataSource.getCountriesJson,
         parse: (json) =>
             parseCountries(json).map((model) => model.toEntity()).toList(),
       );

  final _SavedList<CountryEntity> _list;

  @override
  bool get needsRefresh => _list.needsRefresh;

  @override
  Future<void> refresh({bool reuseRecent = false}) => _list.refresh();

  @override
  Future<List<CountryEntity>> getCountries() => _list.load();

  @override
  Future<CountryEntity?> getCountryByCode(String countryCode) async {
    final countries = await getCountries();
    final code = countryCode.toUpperCase();

    for (final country in countries) {
      if (country.code.toUpperCase() == code) return country;
    }
    return null;
  }
}

/// A small JSON list that is kept in memory and on disk.
class _SavedList<T> {
  _SavedList({
    required this.cacheStore,
    required this.fileName,
    required this.fetch,
    required this.parse,
  });

  final CatalogCacheStore cacheStore;
  final String fileName;
  final Future<String> Function() fetch;
  final List<T> Function(String) parse;
  final SingleFlight<List<T>> _loading = SingleFlight();
  final SingleFlight<void> _downloading = SingleFlight();
  List<T>? _items;
  bool needsRefresh = false;

  Future<List<T>> load() {
    final loaded = _items;
    if (loaded != null) return Future.value(loaded);

    return _loading.run(() async {
      final cached = await cacheStore.read(fileName);
      if (_items != null) return _items!;
      if (cached != null) {
        final parsed = _tryParse(cached.contents, parse);
        if (parsed != null && parsed.isNotEmpty) {
          needsRefresh = !cached.isFresh;
          _items = parsed;
          return parsed;
        }
      }

      await refresh();
      return _items!;
    });
  }

  Future<void> refresh() {
    return _downloading.run(() async {
      final json = await fetch();
      final parsed = parse(json);
      if (parsed.isEmpty) {
        throw ApiException('The list in $fileName arrived empty.');
      }

      _items = parsed;
      needsRefresh = false;
      await cacheStore.tryWrite(fileName, json);
    });
  }
}

List<T>? _tryParse<T>(String json, List<T> Function(String json) parse) {
  try {
    return parse(json);
  } catch (error) {
    debugPrint('Tiwee: discarding unreadable cache ($error)');
    return null;
  }
}
