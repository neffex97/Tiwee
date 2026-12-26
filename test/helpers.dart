import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/playlist_credential_store.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

/// In-memory preferences for tests.
Future<SharedPreferences> mockPreferences([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Sizes the test viewport, and resets it when the test ends.
///
/// This has to go through tester.view: MediaQuery is built from the view's
/// physicalSize, which binding.setSurfaceSize does not touch. Using that
/// instead left every "portrait" test running at the default 800x600
/// landscape surface, so orientation-dependent layouts were never exercised.
void setViewSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Pumps [child] inside a scope with preferences wired up.
///
/// Widgets read favourites and parental settings synchronously, so the
/// preferences override is required almost everywhere.
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  Size? surfaceSize,
  SharedPreferences? preferences,
  IPlaylistRepository? playlistRepository,
  PlaylistCredentialStore? playlistCredentialStore,
  IChannelRepository? channelRepository,
  ICountryRepository? countryRepository,
  bool wrapInScaffold = true,
}) async {
  final prefs = preferences ?? await mockPreferences();

  if (surfaceSize != null) {
    setViewSize(tester, surfaceSize);
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        playlistCredentialStoreProvider.overrideWithValue(
          playlistCredentialStore ?? InMemoryPlaylistCredentialStore(),
        ),
        if (playlistRepository != null)
          playlistRepositoryProvider.overrideWithValue(playlistRepository),
        if (channelRepository != null)
          channelRepositoryProvider.overrideWithValue(channelRepository),
        if (countryRepository != null)
          countryRepositoryProvider.overrideWithValue(countryRepository),
      ],
      child: MaterialApp(
        home: wrapInScaffold ? Scaffold(body: child) : child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

/// Opens a destination from Home: `all` and `settings` through their hub
/// shortcut (`home-shortcut-<name>`), `saved`, `playlists` and `add` through
/// the drawer, scrolling to the entry first.
///
/// Does not pump after the last tap, so callers control the frames that follow.
Future<void> openFromHome(WidgetTester tester, String name) async {
  final drawerEntry = const {
    'saved': 'saved',
    'playlists': 'playlists',
    'add': 'addPlaylist',
  }[name];
  if (drawerEntry != null) {
    await tester.tap(find.byKey(const Key('top-bar-menu')));
    await tester.pumpAndSettle();
  }
  final target = find.byKey(
    Key(drawerEntry == null ? 'home-shortcut-$name' : 'menu-item-$drawerEntry'),
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
}

/// Captures platform-channel calls (such as `SystemNavigator.pop`) for the
/// rest of the test instead of sending them to the engine.
List<MethodCall> recordPlatformCalls(WidgetTester tester) {
  final platformCalls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      platformCalls.add(call);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return platformCalls;
}

/// Records every request to keep the screen on (true) or let it sleep (false)
/// for the rest of the test.
List<bool> recordWakelock(WidgetTester tester) {
  const channel =
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
      '.toggle';
  final requests = <bool>[];
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMessageHandler(channel, (message) async {
      // The message ends with its only field: 1 is true and 2 is false.
      requests.add(message!.getUint8(message.lengthInBytes - 1) == 1);
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
  addTearDown(() => messenger.setMockMessageHandler(channel, null));
  return requests;
}

/// A channel with one stream, for catalog fakes.
ChannelEntity fakeChannel(String id, String country) => ChannelEntity(
      id: id,
      name: id,
      altNames: const [],
      country: country,
      categories: const ['general'],
      isNsfw: false,
      streams: const [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
    );

/// [IChannelRepository] answering every query with the same [channels].
class FakeChannelRepository implements IChannelRepository {
  FakeChannelRepository(this.channels);

  final List<ChannelEntity> channels;

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      channels;

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      channels;

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      channels;

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

/// [ICountryRepository] knowing only the United States.
class FakeCountryRepository implements ICountryRepository {
  @override
  Future<List<CountryEntity>> getCountries() async => const [
        CountryEntity(name: 'United States', code: 'US', flag: '🇺🇸'),
      ];

  @override
  Future<CountryEntity?> getCountryByCode(String countryCode) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

/// Controllable remote data source for playlist repository and provider tests.
class FakePlaylistDataSource extends PlaylistRemoteDataSource {
  FakePlaylistDataSource({
    this.body = '',
    Map<String, String>? responses,
    this.error,
  }) : responses = responses ?? <String, String>{};

  String body;
  final Map<String, String> responses;
  Exception? error;
  int calls = 0;
  String? lastUrl;
  PlaylistCredentials? lastBasicAuth;
  String? lastUserAgent;
  bool? lastCredentialedUrl;

  /// Optional handler for deterministic async control in concurrency tests.
  Future<String> Function(String url)? onFetch;

  @override
  Future<String> fetch(
    String url, {
    PlaylistCredentials? basicAuth,
    String? userAgent,
    bool credentialedUrl = false,
  }) async {
    calls++;
    lastUrl = url;
    lastBasicAuth = basicAuth;
    lastUserAgent = userAgent;
    lastCredentialedUrl = credentialedUrl;
    final handler = onFetch;
    if (handler != null) {
      return handler(url);
    }
    final failure = error;
    if (failure != null) throw failure;
    return responses[url] ?? body;
  }
}

/// Recorded `entries` invocation on [FakePlaylistRepository].
class RecordedEntriesCall {
  const RecordedEntriesCall(this.id, {required this.allowDownload});

  final String id;
  final bool allowDownload;
}

/// In-memory [IPlaylistRepository] fake for provider and widget tests.
class FakePlaylistRepository implements IPlaylistRepository {
  FakePlaylistRepository({
    List<Playlist>? initialPlaylists,
    Map<String, List<PlaylistEntry>>? initialEntries,
    Map<String, PlaylistCredentials>? initialCredentials,
  })  : _playlists = List<Playlist>.of(initialPlaylists ?? const []),
        _entries = {
          for (final entry in (initialEntries ?? const {}).entries)
            entry.key: List<PlaylistEntry>.of(entry.value),
        },
        _credentials = Map<String, PlaylistCredentials>.of(
          initialCredentials ?? const {},
        );

  final List<Playlist> _playlists;
  final Map<String, List<PlaylistEntry>> _entries;
  final Map<String, PlaylistCredentials> _credentials;

  final Set<String> failingEntryIds = <String>{};
  final Set<String> failingRefreshIds = <String>{};
  final Map<String, Exception> entryErrors = <String, Exception>{};
  final Map<String, Exception> refreshErrors = <String, Exception>{};
  final Map<String, Exception> updateAccessErrors = <String, Exception>{};
  final List<RecordedEntriesCall> entriesCalls = <RecordedEntriesCall>[];
  final List<
      ({
        String name,
        String url,
        bool isAdult,
        PlaylistType type,
        PlaylistCredentials? credentials,
        String? userAgent,
      })> addCalls = <({
    String name,
    String url,
    bool isAdult,
    PlaylistType type,
    PlaylistCredentials? credentials,
    String? userAgent,
  })>[];
  final List<
      ({
        String id,
        PlaylistCredentials? credentials,
        String? userAgent,
      })> updateAccessCalls = <({
    String id,
    PlaylistCredentials? credentials,
    String? userAgent,
  })>[];
  final List<String> clearLoginCalls = <String>[];
  final List<({String id, String name})> renameCalls =
      <({String id, String name})>[];
  final List<String> removeCalls = <String>[];
  final List<String> refreshCalls = <String>[];
  Map<String, List<PlaylistEntry>> refreshedEntries =
      <String, List<PlaylistEntry>>{};
  Exception? addError;
  Exception? updateAccessError;
  Exception? clearLoginError;
  Exception? removeError;
  Future<Playlist> Function({
    required String name,
    required String url,
    required bool isAdult,
  })? onAdd;
  int _nextId = 1;

  /// Replaces a playlist's entries, as a provider reordering its rows would.
  void setEntries(String id, List<PlaylistEntry> entries) =>
      _entries[id] = List<PlaylistEntry>.of(entries);

  @override
  List<Playlist> playlists() => List<Playlist>.unmodifiable(_playlists);

  @override
  Future<Playlist> add({
    required String name,
    required String url,
    required bool isAdult,
    PlaylistType type = PlaylistType.m3u,
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    addCalls.add(
      (
        name: name,
        url: url,
        isAdult: isAdult,
        type: type,
        credentials: credentials,
        userAgent: userAgent,
      ),
    );
    final handler = onAdd;
    if (handler != null) {
      return handler(name: name, url: url, isAdult: isAdult);
    }
    final failure = addError;
    if (failure != null) throw failure;

    final id = 'added_${_nextId++}';
    final now = DateTime.utc(2026, 12, 5, 12);
    final trimmedName = name.trim();
    final host = Uri.tryParse(url)?.host ?? '';
    final normalizedName = trimmedName.isNotEmpty
        ? trimmedName
        : (host.isNotEmpty ? host : 'Playlist');
    final trimmedUa = userAgent?.trim();
    final normalizedUa =
        trimmedUa != null && trimmedUa.isNotEmpty ? trimmedUa : null;
    if (credentials != null) {
      _credentials[id] = credentials;
    }
    final playlist = Playlist(
      id: id,
      name: normalizedName,
      url: url,
      type: type,
      isAdult: isAdult,
      addedAt: now,
      updatedAt: now,
      channelCount: 1,
      userAgent: normalizedUa,
      hasCredentials: credentials != null,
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
  Future<PlaylistCredentials?> credentials(String id) async => _credentials[id];

  @override
  Future<Playlist> updateAccess(
    String id, {
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    updateAccessCalls.add(
      (
        id: id,
        credentials: credentials,
        userAgent: userAgent,
      ),
    );
    final failure = updateAccessErrors[id] ?? updateAccessError;
    if (failure != null) throw failure;

    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1) {
      throw const PlaylistException('This playlist was removed.');
    }
    final target = _playlists[index];

    if (target.type == PlaylistType.xtream &&
        (credentials == null ||
            credentials.username.trim().isEmpty ||
            credentials.password.isEmpty)) {
      throw const PlaylistException('Enter the username and password.');
    }
    if (target.type == PlaylistType.m3u &&
        credentials == null &&
        target.hasCredentials) {
      throw const PlaylistException(
        'Use Remove login to delete the saved login.',
      );
    }
    if (credentials != null && credentials.username.trim().isEmpty) {
      throw const PlaylistException('Enter the username too.');
    }

    final effectiveCredentials = credentials == null
        ? null
        : PlaylistCredentials(
            username: credentials.username.trim(),
            password: credentials.password,
          );
    if (effectiveCredentials != null) {
      _credentials[id] = effectiveCredentials;
    }
    if (refreshedEntries.containsKey(id)) {
      _entries[id] = List<PlaylistEntry>.of(refreshedEntries[id]!);
    }
    final trimmedUa = userAgent?.trim();
    final normalizedUa =
        trimmedUa != null && trimmedUa.isNotEmpty ? trimmedUa : null;
    final updated = target.copyWith(
      userAgent: normalizedUa,
      clearUserAgent: normalizedUa == null,
      hasCredentials: effectiveCredentials != null,
      updatedAt: DateTime.utc(2026, 12, 5, 13),
      channelCount: (_entries[id] ?? const <PlaylistEntry>[])
          .where((entry) => entry.kind == MediaKind.live)
          .length,
    );
    _playlists[index] = updated;
    return updated;
  }

  @override
  Future<Playlist> clearLogin(String id) async {
    clearLoginCalls.add(id);
    final failure = clearLoginError;
    if (failure != null) throw failure;
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1) {
      throw const PlaylistException('This playlist was removed.');
    }
    _credentials.remove(id);
    final updated = _playlists[index].copyWith(hasCredentials: false);
    _playlists[index] = updated;
    return updated;
  }

  @override
  Future<void> rename(String id, String name) async {
    renameCalls.add((id: id, name: name));
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index == -1) throw const PlaylistException('Missing');
    final trimmed = name.trim();
    final target = _playlists[index];
    final normalized = trimmed.isNotEmpty
        ? trimmed
        : (target.host.isNotEmpty ? target.host : 'Playlist');
    _playlists[index] = target.copyWith(name: normalized);
  }

  @override
  Future<void> remove(String id) async {
    removeCalls.add(id);
    _playlists.removeWhere((playlist) => playlist.id == id);
    _entries.remove(id);
    _credentials.remove(id);
    final failure = removeError;
    if (failure != null) throw failure;
  }

  @override
  Future<Playlist> refresh(String id) async {
    refreshCalls.add(id);
    final customError = refreshErrors[id];
    if (customError != null) {
      throw customError;
    }
    if (failingRefreshIds.contains(id)) {
      throw const PlaylistException('Could not refresh playlist.');
    }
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
    entriesCalls.add(RecordedEntriesCall(id, allowDownload: allowDownload));
    final customError = entryErrors[id];
    if (customError != null) {
      throw customError;
    }
    if (failingEntryIds.contains(id)) {
      throw const PlaylistException('Could not load playlist cache.');
    }
    return List<PlaylistEntry>.unmodifiable(
      _entries[id] ?? const <PlaylistEntry>[],
    );
  }
}

/// A container with preferences wired up, for testing providers directly.
///
/// Pass [channelRepository] or [playlistRepository] to fake those layers.
Future<ProviderContainer> testContainer({
  Map<String, Object> values = const {},
  IChannelRepository? channelRepository,
  IPlaylistRepository? playlistRepository,
  PlaylistCredentialStore? playlistCredentialStore,
  PlaylistRemoteDataSource? playlistRemoteDataSource,
  CatalogCacheStore? catalogCacheStore,
}) async {
  final prefs = await mockPreferences(values);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      playlistCredentialStoreProvider.overrideWithValue(
        playlistCredentialStore ?? InMemoryPlaylistCredentialStore(),
      ),
      if (playlistRemoteDataSource != null)
        playlistRemoteDataSourceProvider
            .overrideWithValue(playlistRemoteDataSource),
      if (catalogCacheStore != null)
        playlistStoreProvider.overrideWithValue(catalogCacheStore),
      if (channelRepository != null)
        channelRepositoryProvider.overrideWithValue(channelRepository),
      if (playlistRepository != null)
        playlistRepositoryProvider.overrideWithValue(playlistRepository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}
