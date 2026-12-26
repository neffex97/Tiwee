import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/datasources/playlist_credential_store.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/datasources/speed_tester.dart';
import 'package:tiwee/data/datasources/update_checker.dart';
import 'package:tiwee/data/playlist_channel_mapper.dart';
import 'package:tiwee/data/repositories/channel_repository_impl.dart';
import 'package:tiwee/data/repositories/playlist_repository_impl.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/entities/parental_settings.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

// ============================================================================
// Data Source Providers
// ============================================================================

/// Provides the remote data source singleton
final iptvRemoteDataSourceProvider = Provider<IptvRemoteDataSource>((ref) {
  return IptvRemoteDataSource();
});

/// Set up in `main` so preferences can be read synchronously while building.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

/// Provides persisted user settings (favourites, parental control)
final preferencesStoreProvider = Provider<PreferencesStore>((ref) {
  return PreferencesStore(ref.watch(sharedPreferencesProvider));
});

/// Provides the GitHub release lookup behind "Check for update"
final updateCheckerProvider = Provider<UpdateChecker>((ref) {
  return UpdateChecker();
});

/// Provides the download speed measurement behind Settings > Speed test
final speedTesterProvider = Provider<SpeedTester>((ref) {
  return SpeedTester();
});

/// The running app's version name, e.g. `1.0.0`.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
});

/// Provides the shared on-disk cache for API payloads
final catalogCacheStoreProvider = Provider<CatalogCacheStore>((ref) {
  return CatalogCacheStore();
});

/// Provides the on-disk store for the channels of user-added playlists.
///
/// Not in the cache directory: the system may empty that at any time, and the
/// saved channels of a playlist would disappear with it.
final playlistStoreProvider = Provider<CatalogCacheStore>((ref) {
  return CatalogCacheStore(directoryProvider: getApplicationSupportDirectory);
});

/// Provides the remote data source for user-added playlists.
final playlistRemoteDataSourceProvider =
    Provider<PlaylistRemoteDataSource>((ref) {
  return PlaylistRemoteDataSource();
});

/// Provides the secure credential store for user-added playlist logins.
final playlistCredentialStoreProvider =
    Provider<PlaylistCredentialStore>((ref) {
  return SecurePlaylistCredentialStore();
});

// ============================================================================
// Repository Providers
// ============================================================================

/// Provides the channel repository
final channelRepositoryProvider = Provider<IChannelRepository>((ref) {
  return ChannelRepository(
    remoteDataSource: ref.watch(iptvRemoteDataSourceProvider),
    cacheStore: ref.watch(catalogCacheStoreProvider),
  );
});

/// Provides the category repository
final categoryRepositoryProvider = Provider<ICategoryRepository>((ref) {
  return CategoryRepository(
    remoteDataSource: ref.watch(iptvRemoteDataSourceProvider),
    cacheStore: ref.watch(catalogCacheStoreProvider),
  );
});

/// Provides the country repository
final countryRepositoryProvider = Provider<ICountryRepository>((ref) {
  return CountryRepository(
    remoteDataSource: ref.watch(iptvRemoteDataSourceProvider),
    cacheStore: ref.watch(catalogCacheStoreProvider),
  );
});

/// Provides the user playlists repository.
final playlistRepositoryProvider = Provider<IPlaylistRepository>((ref) {
  return PlaylistRepository(
    remote: ref.watch(playlistRemoteDataSourceProvider),
    preferences: ref.watch(preferencesStoreProvider),
    credentialStore: ref.watch(playlistCredentialStoreProvider),
    cacheStore: ref.watch(playlistStoreProvider),
  );
});

// ============================================================================
// Async Notifiers / Providers
// ============================================================================

/// Handles loading and exposing the full channel catalog.
class ChannelsNotifier extends AsyncNotifier<List<ChannelEntity>> {
  @override
  Future<List<ChannelEntity>> build() async {
    final repository = ref.watch(channelRepositoryProvider);
    // Re-reads when the parental switch flips; the catalog itself stays cached
    // in the repository, so this only re-filters.
    final allowAdult = ref.watch(
      parentalSettingsProvider.select((it) => it.allowAdultChannels),
    );
    return repository.getChannels(includeNsfw: allowAdult);
  }
}

// The data source retries each file. Riverpod's retries kept .future pending
// on the splash screen. Derived lists also receive the original exception.
final channelsProvider =
    AsyncNotifierProvider<ChannelsNotifier, List<ChannelEntity>>(
  ChannelsNotifier.new,
  retry: (_, _) => null,
);

/// Handles loading of all categories.
class CategoriesNotifier extends AsyncNotifier<List<CategoryEntity>> {
  @override
  Future<List<CategoryEntity>> build() async {
    final repository = ref.watch(categoryRepositoryProvider);
    return repository.getCategories();
  }
}

final categoriesProvider =
    AsyncNotifierProvider<CategoriesNotifier, List<CategoryEntity>>(
  CategoriesNotifier.new,
  retry: (_, _) => null,
);

/// Handles loading of all countries.
class CountriesNotifier extends AsyncNotifier<List<CountryEntity>> {
  @override
  Future<List<CountryEntity>> build() async {
    final repository = ref.watch(countryRepositoryProvider);
    return repository.getCountries();
  }
}

final countriesProvider =
    AsyncNotifierProvider<CountriesNotifier, List<CountryEntity>>(
  CountriesNotifier.new,
  retry: (_, _) => null,
);

/// Groups channels by category for quick lookups.
class ChannelsByCategoryNotifier
    extends AsyncNotifier<Map<String, List<ChannelEntity>>> {
  @override
  Future<Map<String, List<ChannelEntity>>> build() async {
    final channels = await ref.watch(channelsProvider.future);

    final categoryMap = <String, List<ChannelEntity>>{};

    for (final channel in channels) {
      for (final categoryId in channel.categories) {
        categoryMap.putIfAbsent(categoryId, () => []).add(channel);
      }
    }

    return categoryMap;
  }
}

final channelsByCategoryProvider = AsyncNotifierProvider<
    ChannelsByCategoryNotifier, Map<String, List<ChannelEntity>>>(
  ChannelsByCategoryNotifier.new,
  retry: (_, _) => null,
);

/// Groups channels by country for quick lookups.
class ChannelsByCountryNotifier
    extends AsyncNotifier<Map<String, List<ChannelEntity>>> {
  @override
  Future<Map<String, List<ChannelEntity>>> build() async {
    final channels = await ref.watch(channelsProvider.future);

    final countryMap = <String, List<ChannelEntity>>{};

    for (final channel in channels) {
      if (channel.country.isNotEmpty) {
        countryMap
            .putIfAbsent(channel.country.toUpperCase(), () => [])
            .add(channel);
      }
    }

    return countryMap;
  }
}

final channelsByCountryProvider = AsyncNotifierProvider<
    ChannelsByCountryNotifier, Map<String, List<ChannelEntity>>>(
  ChannelsByCountryNotifier.new,
  retry: (_, _) => null,
);

/// Loads channels scoped to a single category.
///
/// Derived from [channelsProvider], not the repository: that keeps the
/// parental filter in exactly one place and makes this list react to the
/// switch. Reading the repository directly used to take its default of
/// includeNsfw: false, so adult channels stayed hidden here even when the
/// user had turned them on.
final channelsForCategoryProvider = FutureProvider.autoDispose
    .family<List<ChannelEntity>, String>(
  (ref, categoryId) async {
    final channels = await ref.watch(channelsProvider.future);

    return channels
        .where((channel) => channel.categories.contains(categoryId))
        .toList();
  },
  retry: (_, _) => null,
);

/// Loads channels scoped to a single country.
///
/// Derived from [channelsProvider] for the same reason as
/// [channelsForCategoryProvider].
final channelsForCountryProvider = FutureProvider.autoDispose
    .family<List<ChannelEntity>, String>(
  (ref, countryCode) async {
    final channels = await ref.watch(channelsProvider.future);
    final code = countryCode.toUpperCase();

    return channels
        .where((channel) => channel.country.toUpperCase() == code)
        .toList();
  },
  retry: (_, _) => null,
);

// ============================================================================
// Favourites
// ============================================================================

/// Ids of the channels the user saved, oldest first.
class FavouritesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    // LinkedHashSet: insertion order is the order they were saved in.
    return ref.watch(preferencesStoreProvider).favouriteIds().toSet();
  }

  /// Adds or removes [channelId]; returns true when it is now a favourite.
  bool toggle(String channelId) {
    final updated = Set<String>.of(state);
    final added = updated.add(channelId);
    if (!added) updated.remove(channelId);

    state = updated;
    ref.read(preferencesStoreProvider).saveFavouriteIds(updated).ignore();
    return added;
  }

  /// Removes every id matching [test] and persists the change.
  void removeWhere(bool Function(String id) test) {
    final updated = Set<String>.of(state)..removeWhere(test);
    if (updated.length == state.length) return;

    state = updated;
    ref.read(preferencesStoreProvider).saveFavouriteIds(updated).ignore();
  }

  void clear() {
    state = {};
    ref.read(preferencesStoreProvider).saveFavouriteIds(const []).ignore();
  }
}

final favouritesProvider =
    NotifierProvider<FavouritesNotifier, Set<String>>(FavouritesNotifier.new);

/// Whether a single channel is saved, without rebuilding on unrelated changes.
final isFavouriteProvider = Provider.autoDispose.family<bool, String>(
  (ref, channelId) =>
      ref.watch(favouritesProvider.select((ids) => ids.contains(channelId))),
);

/// The saved channels, oldest first.
final favouriteChannelsProvider =
    Provider.autoDispose<AsyncValue<List<ChannelEntity>>>(
  (ref) => _resolveChannels(ref, ref.watch(favouritesProvider)),
);

/// The channels behind [ids], in that order, resolved against the catalog and
/// cached playlists.
///
/// Ids that no longer exist upstream, or belong to hidden/failed playlists,
/// are skipped rather than shown as blanks.
AsyncValue<List<ChannelEntity>> _resolveChannels(
  Ref ref,
  Iterable<String> ids,
) {
  // With no ids there is nothing to resolve, so don't make the empty
  // state wait on (or fail with) a catalog load.
  if (ids.isEmpty) return const AsyncData(<ChannelEntity>[]);

  final visiblePlaylistIds =
      ref.watch(visiblePlaylistsProvider).map((p) => p.id).toSet();

  final playlistIds = <String>{};
  var hasCatalogIds = false;
  for (final id in ids) {
    final playlistId = playlistIdOfChannel(id);
    if (playlistId != null) {
      if (visiblePlaylistIds.contains(playlistId)) {
        playlistIds.add(playlistId);
      }
    } else {
      hasCatalogIds = true;
    }
  }

  final catalogAsync = hasCatalogIds ? ref.watch(channelsProvider) : null;
  final playlistAsyncs = <String, AsyncValue<List<ChannelEntity>>>{
    for (final playlistId in playlistIds)
      playlistId: ref.watch(cachedPlaylistChannelsProvider(playlistId)),
  };

  if (catalogAsync != null && catalogAsync.hasError) {
    return AsyncError<List<ChannelEntity>>(
      catalogAsync.error!,
      catalogAsync.stackTrace ?? StackTrace.current,
    );
  }

  final catalogLoading = catalogAsync != null && !catalogAsync.hasValue;
  final anyPlaylistLoading = playlistAsyncs.values.any(
    (async) => !async.hasValue && !async.hasError,
  );
  if (catalogLoading || anyPlaylistLoading) {
    return const AsyncLoading<List<ChannelEntity>>();
  }

  final catalogById = catalogAsync?.value == null
      ? const <String, ChannelEntity>{}
      : {for (final channel in catalogAsync!.value!) channel.id: channel};

  final playlistById = <String, Map<String, ChannelEntity>>{
    for (final entry in playlistAsyncs.entries)
      entry.key: entry.value.hasValue
          ? {for (final channel in entry.value.value!) channel.id: channel}
          : const <String, ChannelEntity>{},
  };

  final resolved = <ChannelEntity>[];
  for (final id in ids) {
    final playlistId = playlistIdOfChannel(id);
    final channel = playlistId == null
        ? catalogById[id]
        : (playlistById[playlistId] ?? const <String, ChannelEntity>{})[id];
    if (channel != null) {
      resolved.add(channel);
    }
  }

  return AsyncData<List<ChannelEntity>>(resolved);
}

// ============================================================================
// Recently watched
// ============================================================================

/// How many watched channels are remembered.
const int kMaxRecentChannels = 20;

/// Ids of the channels watched last, newest first. Kept on the device only.
class RecentChannelIdsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => ref.watch(preferencesStoreProvider).recentChannelIds();

  /// Puts [channelId] at the front.
  void add(String channelId) => _save(
        [channelId, ...state.where((id) => id != channelId)]
            .take(kMaxRecentChannels)
            .toList(),
      );

  /// Forgets every id matching [test].
  void removeWhere(bool Function(String id) test) =>
      _save(state.where((id) => !test(id)).toList());

  void clear() => _save(const []);

  void _save(List<String> ids) {
    state = ids;
    ref.read(preferencesStoreProvider).saveRecentChannelIds(ids).ignore();
  }
}

final recentChannelIdsProvider =
    NotifierProvider<RecentChannelIdsNotifier, List<String>>(
  RecentChannelIdsNotifier.new,
);

/// The channels watched last, newest first.
final recentChannelsProvider =
    Provider.autoDispose<AsyncValue<List<ChannelEntity>>>(
  (ref) => _resolveChannels(ref, ref.watch(recentChannelIdsProvider)),
);

// ============================================================================
// Custom Playlists
// ============================================================================

/// Manages user-added M3U playlists and synchronises related state.
class PlaylistsNotifier extends Notifier<List<Playlist>> {
  @override
  List<Playlist> build() {
    return ref.watch(playlistRepositoryProvider).playlists();
  }

  Future<Playlist> add({
    required String name,
    required String url,
    bool isAdult = false,
    PlaylistType type = PlaylistType.m3u,
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    final repository = ref.read(playlistRepositoryProvider);
    final playlist = await repository.add(
      name: name,
      url: url,
      isAdult: isAdult,
      type: type,
      credentials: credentials,
      userAgent: userAgent,
    );
    state = repository.playlists();
    return playlist;
  }

  Future<PlaylistCredentials?> credentials(String id) {
    return ref.read(playlistRepositoryProvider).credentials(id);
  }

  Future<Playlist> updateAccess(
    String id, {
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    final repository = ref.read(playlistRepositoryProvider);
    final playlist = await repository.updateAccess(
      id,
      credentials: credentials,
      userAgent: userAgent,
    );
    state = repository.playlists();
    ref.container
      ..invalidate(playlistChannelsProvider(id))
      ..invalidate(cachedPlaylistChannelsProvider(id));
    return playlist;
  }

  Future<Playlist> clearLogin(String id) async {
    final repository = ref.read(playlistRepositoryProvider);
    final playlist = await repository.clearLogin(id);
    state = repository.playlists();
    return playlist;
  }

  Future<void> rename(String id, String name) async {
    final repository = ref.read(playlistRepositoryProvider);
    await repository.rename(id, name);
    state = repository.playlists();
  }

  Future<void> remove(String id) async {
    final repository = ref.read(playlistRepositoryProvider);
    PlaylistException? credentialDeleteError;
    try {
      await repository.remove(id);
    } on PlaylistException catch (error) {
      if (error.message !=
          'The playlist was removed, but its saved login could not be deleted from this device.') {
        rethrow;
      }
      credentialDeleteError = error;
    }
    state = repository.playlists();
    bool isFromPlaylist(String channelId) =>
        playlistIdOfChannel(channelId) == id;
    ref.read(favouritesProvider.notifier).removeWhere(isFromPlaylist);
    ref.read(recentChannelIdsProvider.notifier).removeWhere(isFromPlaylist);
    // Use container.invalidate because playlistChannelsProvider watches
    // visiblePlaylistsProvider (downstream of playlistsProvider), so
    // ref.invalidate would trigger Riverpod 3's dependency-cycle guard.
    ref.container
      ..invalidate(playlistChannelsProvider(id))
      ..invalidate(cachedPlaylistChannelsProvider(id));
    if (credentialDeleteError != null) {
      throw credentialDeleteError;
    }
  }

  Future<void> refresh(String id) async {
    final repository = ref.read(playlistRepositoryProvider);
    await repository.refresh(id);
    state = repository.playlists();
    ref.container
      ..invalidate(playlistChannelsProvider(id))
      ..invalidate(cachedPlaylistChannelsProvider(id));
  }
}

final playlistsProvider =
    NotifierProvider<PlaylistsNotifier, List<Playlist>>(PlaylistsNotifier.new);

/// Saved playlists filtered by the parental adult-content switch.
final visiblePlaylistsProvider = Provider<List<Playlist>>((ref) {
  final playlists = ref.watch(playlistsProvider);
  final allowAdult = ref.watch(
    parentalSettingsProvider.select((it) => it.allowAdultChannels),
  );
  if (allowAdult) return playlists;
  return playlists.where((playlist) => !playlist.isAdult).toList();
});

/// Whether [playlistId] exists and is currently visible under parental rules.
final playlistVisibleProvider = Provider.autoDispose.family<bool, String>(
  (ref, playlistId) => ref.watch(
    visiblePlaylistsProvider.select(
      (list) => list.any((playlist) => playlist.id == playlistId),
    ),
  ),
);

Future<List<ChannelEntity>> _loadPlaylistChannels(
  Ref ref,
  String playlistId, {
  required bool allowDownload,
}) async {
  final visible = ref.watch(
    visiblePlaylistsProvider.select(
      (list) => list.any((playlist) => playlist.id == playlistId),
    ),
  );
  if (!visible) return const <ChannelEntity>[];

  final userAgent = ref.watch(
    visiblePlaylistsProvider.select(
      (list) => list
          .where((playlist) => playlist.id == playlistId)
          .firstOrNull
          ?.userAgent,
    ),
  );
  final repository = ref.watch(playlistRepositoryProvider);
  final List<PlaylistEntry> entries;
  if (allowDownload) {
    entries = await repository.entries(playlistId);
  } else {
    try {
      entries = await repository.entries(playlistId, allowDownload: false);
    } catch (_) {
      return const <ChannelEntity>[];
    }
  }

  final counts = <String, int>{};
  final channels = <ChannelEntity>[];
  for (final entry in entries) {
    if (entry.kind != MediaKind.live) continue;
    final key = playlistEntryIdentity(entry);
    final occurrence = counts[key] ?? 0;
    counts[key] = occurrence + 1;
    channels.add(
      entryToChannel(
        playlistId,
        entry,
        occurrence: occurrence,
        userAgent: userAgent,
        identity: key,
      ),
    );
  }
  return channels;
}

/// Live channels of a single playlist, reacting to parental visibility.
final playlistChannelsProvider =
    FutureProvider.autoDispose.family<List<ChannelEntity>, String>(
  (ref, playlistId) {
    return _loadPlaylistChannels(ref, playlistId, allowDownload: true);
  },
  // Playlist errors are surfaced to the UI immediately for manual retry rather
  // than hammering a potentially credentialed/broken URL with Riverpod's
  // default 10-attempt backoff.
  retry: (_, _) => null,
);

/// Cache-only live channels of a playlist, for the saved and recent lists.
final cachedPlaylistChannelsProvider =
    FutureProvider.autoDispose.family<List<ChannelEntity>, String>(
  (ref, playlistId) {
    return _loadPlaylistChannels(ref, playlistId, allowDownload: false);
  },
  retry: (_, _) => null,
);

// ============================================================================
// Appearance
// ============================================================================

/// The active dark palette, persisted across launches.
class ThemePaletteNotifier extends Notifier<ThemePalette> {
  @override
  ThemePalette build() => ref.watch(preferencesStoreProvider).themePalette();

  void select(ThemePalette palette) {
    state = palette;
    ref.read(preferencesStoreProvider).saveThemePalette(palette).ignore();
  }

  void toggle() => select(
        state == ThemePalette.dark ? ThemePalette.amoled : ThemePalette.dark,
      );
}

final themePaletteProvider =
    NotifierProvider<ThemePaletteNotifier, ThemePalette>(
  ThemePaletteNotifier.new,
);

class PlayerQualityNotifier extends Notifier<int> {
  @override
  int build() => ref.watch(preferencesStoreProvider).maxPlaybackHeight();

  void select(int maxHeight) {
    state = maxHeight < 0 ? 0 : maxHeight;
    ref.read(preferencesStoreProvider).saveMaxPlaybackHeight(state).ignore();
  }
}

final playerQualityProvider =
    NotifierProvider<PlayerQualityNotifier, int>(PlayerQualityNotifier.new);

// ============================================================================
// Parental control
// ============================================================================

class ParentalSettingsNotifier extends Notifier<ParentalSettings> {
  @override
  ParentalSettings build() {
    final store = ref.watch(preferencesStoreProvider);
    return ParentalSettings(
      allowAdultChannels: store.allowAdultChannels(),
      pin: store.parentalPin(),
    );
  }

  void setAllowAdultChannels({required bool allow}) {
    state = state.copyWith(allowAdultChannels: allow);
    ref
        .read(preferencesStoreProvider)
        .saveAllowAdultChannels(allow: allow)
        .ignore();
  }

  void setPin(String? pin) {
    state = pin == null ? state.withoutPin() : state.copyWith(pin: pin);
    ref.read(preferencesStoreProvider).saveParentalPin(pin).ignore();
  }
}

final parentalSettingsProvider =
    NotifierProvider<ParentalSettingsNotifier, ParentalSettings>(
  ParentalSettingsNotifier.new,
);

/// The current query of the all-channels search field.
class ChannelQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  // ignore: use_setters_to_change_properties
  void update(String query) => state = query;
}

final channelQueryProvider =
    NotifierProvider.autoDispose<ChannelQueryNotifier, String>(
  ChannelQueryNotifier.new,
);

/// The catalog narrowed by [channelQueryProvider].
///
/// Filtering the already-loaded catalog synchronously keeps typing smooth — an
/// async search would drop back to a loading state on every keystroke.
final filteredChannelsProvider =
    Provider.autoDispose<AsyncValue<List<ChannelEntity>>>((ref) {
  final channels = ref.watch(channelsProvider);
  final query = ref.watch(channelQueryProvider).trim().toLowerCase();

  if (query.isEmpty) return channels;

  return channels.whenData(
    (list) => list.where((channel) => channel.matches(query)).toList(),
  );
});

// ============================================================================
// Refresh
// ============================================================================

enum _CatalogUpdate { refresh, retry, stale }

/// Updates each catalog list independently.
class CatalogRefresher {
  CatalogRefresher(this._ref);

  final Ref _ref;

  /// Downloads the catalog again. What is on screen stays until new data is
  /// here; a failure is thrown and leaves it as it was.
  Future<void> refresh() => _update(_CatalogUpdate.refresh);

  /// Loads again only what failed to load. Lists that are already here are
  /// not downloaded again.
  Future<void> retry() => _update(_CatalogUpdate.retry);

  /// Renews expired or incomplete lists in the background.
  Future<void> refreshStale() => _update(_CatalogUpdate.stale);

  Future<void> _update(_CatalogUpdate mode) async {
    await Future.wait([
      _updateList(mode, channelsProvider, channelRepositoryProvider),
      _updateList(mode, categoriesProvider, categoryRepositoryProvider),
      _updateList(mode, countriesProvider, countryRepositoryProvider),
    ]);
  }

  Future<void> _updateList<T>(
    _CatalogUpdate mode,
    AsyncNotifierProvider<AsyncNotifier<T>, T> provider,
    Provider<ICatalogSource> repository,
  ) async {
    switch (mode) {
      case _CatalogUpdate.refresh:
        if (_ref.exists(provider) && _ref.read(provider).hasValue) {
          await _ref.read(repository).refresh();
        }
      case _CatalogUpdate.retry:
        if (!_ref.exists(provider) || !_ref.read(provider).hasError) return;
      case _CatalogUpdate.stale:
        final existed = _ref.exists(provider);
        try {
          await _ref.read(provider.future);
          final source = _ref.read(repository);
          if (!source.needsRefresh) return;
          await source.refresh(reuseRecent: true);
          _ref.invalidate(provider);
        } catch (error) {
          // Let the first page to request a failed preload try again.
          if (!existed) _ref.invalidate(provider);
          debugPrint('Tiwee: background refresh failed ($error)');
        }
        return;
    }

    _ref.invalidate(provider);
    await _ref.read(provider.future);
  }

  /// Reports a failed pull-to-refresh to the caller.
  Future<bool> refreshQuietly() async {
    try {
      await refresh();
      return true;
    } catch (error) {
      debugPrint('Tiwee: refresh failed ($error)');
      return false;
    }
  }

  /// A successful retry may still have missing logos.
  Future<void> retryQuietly() async {
    try {
      await retry();
      await refreshStale();
    } catch (error) {
      debugPrint('Tiwee: retry failed ($error)');
    }
  }
}

final catalogRefresherProvider = Provider<CatalogRefresher>(
  CatalogRefresher.new,
);
