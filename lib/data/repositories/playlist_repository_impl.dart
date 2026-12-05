import 'dart:async';

import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/m3u_parser.dart';
import 'package:tiwee/data/playlist_cache_codec.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

/// Persists user playlists in [PreferencesStore] and their parsed entries in
/// per-playlist files via [CatalogCacheStore].
class PlaylistRepository implements IPlaylistRepository {
  PlaylistRepository({
    required PlaylistRemoteDataSource remote,
    required PreferencesStore preferences,
    CatalogCacheStore? cacheStore,
    String Function()? idGenerator,
    DateTime Function()? clock,
  })  : _remote = remote,
        _preferences = preferences,
        _cacheStore = cacheStore ?? CatalogCacheStore(),
        _idGenerator = idGenerator ?? _defaultIdGenerator,
        _clock = clock ?? DateTime.now;

  final PlaylistRemoteDataSource _remote;
  final PreferencesStore _preferences;
  final CatalogCacheStore _cacheStore;
  final String Function() _idGenerator;
  final DateTime Function() _clock;

  /// Serializes only short metadata/cache commits so slow network downloads
  /// never block rename, remove, or parallel refreshes.
  Future<void> _commitQueue = Future<void>.value();

  final Map<String, int> _started = <String, int>{};
  final Map<String, int> _committed = <String, int>{};

  static String _defaultIdGenerator() =>
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  static String _cacheFileName(String id) => 'playlist_$id.json';

  @override
  List<Playlist> playlists() => _preferences.playlists();

  @override
  Future<Playlist> add({
    required String name,
    required String url,
    required bool isAdult,
  }) async {
    final downloaded = await _downloadAndParse(url);

    return _enqueueCommit(() async {
      final id = _idGenerator();
      final now = _clock();
      final host = Uri.tryParse(url)?.host ?? '';
      final playlist = Playlist(
        id: id,
        name: _normalizeName(name, host),
        url: url,
        isAdult: isAdult,
        addedAt: now,
        updatedAt: now,
        channelCount: downloaded.liveCount,
      );

      final cacheFile = _cacheFileName(id);
      final wrote = await _cacheStore.tryWrite(cacheFile, downloaded.encoded);
      if (!wrote) {
        throw const PlaylistException(
          'Could not save the playlist on this device.',
        );
      }

      final current = _preferences.playlists();
      try {
        await _savePlaylists(<Playlist>[...current, playlist]);
      } catch (_) {
        await _cacheStore.delete(cacheFile);
        rethrow;
      }

      return playlist;
    });
  }

  @override
  Future<void> rename(String id, String name) {
    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final index = current.indexWhere((playlist) => playlist.id == id);
      if (index == -1) {
        throw const PlaylistException('This playlist was removed.');
      }

      final target = current[index];
      final updated = List<Playlist>.of(current);
      updated[index] = target.copyWith(
        name: _normalizeName(name, target.host),
      );

      await _savePlaylists(updated);
    });
  }

  @override
  Future<void> remove(String id) {
    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final updated = current
          .where((playlist) => playlist.id != id)
          .toList(growable: false);

      if (updated.length != current.length) {
        await _savePlaylists(updated);
      }

      await _cacheStore.delete(_cacheFileName(id));
    });
  }

  @override
  Future<Playlist> refresh(String id) async {
    final target = _findPlaylist(id);
    if (target == null) {
      throw const PlaylistException('This playlist was removed.');
    }

    final outcome = await _downloadAndCommit(id, target.url);
    return outcome.playlist;
  }

  @override
  Future<List<PlaylistEntry>> entries(
    String id, {
    bool allowDownload = true,
  }) async {
    final cached = await _cacheStore.read(_cacheFileName(id));
    if (cached != null) {
      final decoded = await decodePlaylistEntriesInBackground(cached.contents);
      if (decoded.isNotEmpty) return decoded;
    }

    if (!allowDownload) return const <PlaylistEntry>[];

    final target = _findPlaylist(id);
    if (target == null) {
      throw const PlaylistException('This playlist was removed.');
    }

    final outcome = await _downloadAndCommit(id, target.url);
    if (outcome.entries != null) {
      return outcome.entries!;
    }

    // Our download was superseded by a newer commit; return the stored entries.
    final latest = await _cacheStore.read(_cacheFileName(id));
    if (latest == null) return const <PlaylistEntry>[];
    return decodePlaylistEntriesInBackground(latest.contents);
  }

  Playlist? _findPlaylist(String id) {
    for (final playlist in _preferences.playlists()) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  Future<_CommitOutcome> _downloadAndCommit(String id, String url) async {
    final gen = (_started[id] ?? 0) + 1;
    _started[id] = gen;

    final downloaded = await _downloadAndParse(url);

    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final index = current.indexWhere((playlist) => playlist.id == id);
      if (index == -1) {
        throw const PlaylistException('This playlist was removed.');
      }

      final committedGen = _committed[id] ?? 0;
      if (gen <= committedGen) {
        return _CommitOutcome(playlist: current[index], entries: null);
      }

      final cacheFile = _cacheFileName(id);
      final previous = await _cacheStore.read(cacheFile);

      final wrote = await _cacheStore.tryWrite(cacheFile, downloaded.encoded);
      if (!wrote) {
        throw const PlaylistException(
          'Could not save the playlist on this device.',
        );
      }

      final updatedPlaylist = current[index].copyWith(
        updatedAt: _clock(),
        channelCount: downloaded.liveCount,
      );
      final updatedList = List<Playlist>.of(current);
      updatedList[index] = updatedPlaylist;

      try {
        await _savePlaylists(updatedList);
      } catch (_) {
        if (previous != null) {
          await _cacheStore.tryWrite(cacheFile, previous.contents);
        } else {
          await _cacheStore.delete(cacheFile);
        }
        rethrow;
      }

      _committed[id] = gen;
      return _CommitOutcome(
        playlist: updatedPlaylist,
        entries: downloaded.entries,
      );
    });
  }

  Future<_DownloadedPlaylist> _downloadAndParse(String url) async {
    final raw = await _remote.fetch(url);

    if (looksLikeHlsManifest(raw)) {
      throw const PlaylistException(
        'This looks like a single stream, not a playlist of channels.',
      );
    }
    if (!looksLikeM3u(raw)) {
      throw const PlaylistException('This does not look like an M3U playlist.');
    }

    final parsed = await parseM3uInBackground(raw);
    if (parsed.isEmpty) {
      throw const PlaylistException('No channels found in this playlist.');
    }

    final encoded = await encodePlaylistEntriesInBackground(parsed);
    final liveCount =
        parsed.where((entry) => entry.kind == MediaKind.live).length;

    return _DownloadedPlaylist(
      entries: parsed,
      encoded: encoded,
      liveCount: liveCount,
    );
  }

  Future<void> _savePlaylists(List<Playlist> playlists) async {
    try {
      await _preferences.savePlaylists(playlists);
    } catch (error) {
      if (error is StateError) {
        throw PlaylistException(error.message);
      }
      rethrow;
    }
  }

  Future<T> _enqueueCommit<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _commitQueue = _commitQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static String _normalizeName(String name, String fallbackHost) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return fallbackHost.isNotEmpty ? fallbackHost : 'Playlist';
  }
}

class _DownloadedPlaylist {
  const _DownloadedPlaylist({
    required this.entries,
    required this.encoded,
    required this.liveCount,
  });

  final List<PlaylistEntry> entries;
  final String encoded;
  final int liveCount;
}

class _CommitOutcome {
  const _CommitOutcome({required this.playlist, required this.entries});

  final Playlist playlist;
  final List<PlaylistEntry>? entries;
}
