import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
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
        if (playlistRepository != null)
          playlistRepositoryProvider.overrideWithValue(playlistRepository),
      ],
      child: MaterialApp(
        home: wrapInScaffold ? Scaffold(body: child) : child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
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
  })  : _playlists = List<Playlist>.of(initialPlaylists ?? const []),
        _entries = {
          for (final entry in (initialEntries ?? const {}).entries)
            entry.key: List<PlaylistEntry>.of(entry.value),
        };

  final List<Playlist> _playlists;
  final Map<String, List<PlaylistEntry>> _entries;

  final Set<String> failingEntryIds = <String>{};
  final Set<String> failingRefreshIds = <String>{};
  final Map<String, Exception> entryErrors = <String, Exception>{};
  final Map<String, Exception> refreshErrors = <String, Exception>{};
  final List<RecordedEntriesCall> entriesCalls = <RecordedEntriesCall>[];
  final List<({String name, String url, bool isAdult})> addCalls =
      <({String name, String url, bool isAdult})>[];
  final List<({String id, String name})> renameCalls =
      <({String id, String name})>[];
  final List<String> removeCalls = <String>[];
  final List<String> refreshCalls = <String>[];
  Map<String, List<PlaylistEntry>> refreshedEntries =
      <String, List<PlaylistEntry>>{};
  Exception? addError;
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
  }) async {
    addCalls.add((name: name, url: url, isAdult: isAdult));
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
    final playlist = Playlist(
      id: id,
      name: normalizedName,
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
}) async {
  final prefs = await mockPreferences(values);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (channelRepository != null)
        channelRepositoryProvider.overrideWithValue(channelRepository),
      if (playlistRepository != null)
        playlistRepositoryProvider.overrideWithValue(playlistRepository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}
