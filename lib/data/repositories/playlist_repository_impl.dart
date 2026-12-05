import 'dart:async';

import 'package:tiwee/data/datasources/catalog_cache_store.dart';
import 'package:tiwee/data/datasources/playlist_credential_store.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/data/datasources/preferences_store.dart';
import 'package:tiwee/data/m3u_parser.dart';
import 'package:tiwee/data/playlist_cache_codec.dart';
import 'package:tiwee/data/xtream_url.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

/// Persists user playlists in [PreferencesStore], logins in
/// [PlaylistCredentialStore], and parsed entries in per-playlist files via
/// [CatalogCacheStore].
class PlaylistRepository implements IPlaylistRepository {
  PlaylistRepository({
    required PlaylistRemoteDataSource remote,
    required PreferencesStore preferences,
    required PlaylistCredentialStore credentialStore,
    CatalogCacheStore? cacheStore,
    String Function()? idGenerator,
    DateTime Function()? clock,
  })  : _remote = remote,
        _preferences = preferences,
        _credentialStore = credentialStore,
        _cacheStore = cacheStore ?? CatalogCacheStore(),
        _idGenerator = idGenerator ?? _defaultIdGenerator,
        _clock = clock ?? DateTime.now;

  final PlaylistRemoteDataSource _remote;
  final PreferencesStore _preferences;
  final PlaylistCredentialStore _credentialStore;
  final CatalogCacheStore _cacheStore;
  final String Function() _idGenerator;
  final DateTime Function() _clock;

  /// Serializes only short metadata/cache commits so slow network downloads
  /// never block rename, remove, or parallel refreshes.
  Future<void> _commitQueue = Future<void>.value();

  final Map<String, int> _started = <String, int>{};
  final Map<String, int> _committed = <String, int>{};
  final Map<String, int> _accessStarted = <String, int>{};

  /// Advances on every committed login/User-Agent change so a refresh that
  /// began before the change can never publish its (older) result after it,
  /// even when the new access values equal the old ones.
  final Map<String, int> _accessRevision = <String, int>{};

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
    PlaylistType type = PlaylistType.m3u,
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    final normalizedUserAgent = _normalizeUserAgent(userAgent);
    final String storedUrl;
    final PlaylistCredentials? effectiveCredentials;

    if (type == PlaylistType.xtream) {
      effectiveCredentials = _validateXtreamCredentials(credentials);
      final normalizedBase = normalizeXtreamServer(url);
      if (normalizedBase == null) {
        throw const PlaylistException(
          'Enter an http or https server address.',
        );
      }
      storedUrl = normalizedBase;
    } else {
      final ({String url, PlaylistCredentials? credentials}) split;
      try {
        split = splitUserInfo(url.trim());
      } on FormatException catch (error) {
        throw PlaylistException(error.message);
      }
      storedUrl = split.url;
      if (credentials != null) {
        effectiveCredentials = _validateM3uCredentials(credentials);
      } else if (split.credentials != null) {
        final trimmedUser = split.credentials!.username.trim();
        effectiveCredentials = trimmedUser.isEmpty
            ? null
            : PlaylistCredentials(
                username: trimmedUser,
                password: split.credentials!.password,
              );
      } else {
        effectiveCredentials = null;
      }
    }

    final request = _buildFetchRequest(
      url: storedUrl,
      type: type,
      credentials: effectiveCredentials,
    );
    final downloaded = await _downloadAndParse(
      request.fetchUrl,
      type: type,
      basicAuth: request.basicAuth,
      userAgent: normalizedUserAgent,
      credentialedUrl: request.credentialedUrl,
    );

    return _enqueueCommit(() async {
      final id = _idGenerator();
      final now = _clock();
      final host = Uri.tryParse(storedUrl)?.host ?? '';
      final playlist = Playlist(
        id: id,
        name: _normalizeName(name, host),
        url: storedUrl,
        type: type,
        isAdult: isAdult,
        addedAt: now,
        updatedAt: now,
        channelCount: downloaded.liveCount,
        userAgent: normalizedUserAgent,
        hasCredentials: effectiveCredentials != null,
      );

      final cacheFile = _cacheFileName(id);
      final wrote = await _cacheStore.tryWrite(cacheFile, downloaded.encoded);
      if (!wrote) {
        throw const PlaylistException(
          'Could not save the playlist on this device.',
        );
      }

      if (effectiveCredentials != null) {
        try {
          await _credentialStore.write(id, effectiveCredentials);
        } catch (error) {
          try {
            await _credentialStore.delete(id);
          } catch (_) {}
          await _cacheStore.delete(cacheFile);
          if (error is StateError) {
            throw const PlaylistException(
              'Could not save the login securely on this device.',
            );
          }
          rethrow;
        }
      }

      final current = _preferences.playlists();
      try {
        await _savePlaylists(<Playlist>[...current, playlist]);
      } catch (_) {
        await _cacheStore.delete(cacheFile);
        if (effectiveCredentials != null) {
          try {
            await _credentialStore.delete(id);
          } catch (_) {}
        }
        rethrow;
      }

      return playlist;
    });
  }

  @override
  Future<PlaylistCredentials?> credentials(String id) {
    return _credentialStore.read(id);
  }

  @override
  Future<Playlist> updateAccess(
    String id, {
    PlaylistCredentials? credentials,
    String? userAgent,
  }) async {
    final accessGen = (_accessStarted[id] ?? 0) + 1;
    _accessStarted[id] = accessGen;

    final target = _findPlaylist(id);
    if (target == null) {
      throw const PlaylistException('This playlist was removed.');
    }

    final normalizedUserAgent = _normalizeUserAgent(userAgent);
    final PlaylistCredentials? effectiveCredentials;

    if (target.type == PlaylistType.xtream) {
      effectiveCredentials = _validateXtreamCredentials(credentials);
    } else if (credentials == null) {
      if (target.hasCredentials) {
        throw const PlaylistException(
          'Use Remove login to delete the saved login.',
        );
      }
      effectiveCredentials = null;
    } else {
      effectiveCredentials = _validateM3uCredentials(credentials);
    }

    final request = _buildFetchRequest(
      url: target.url,
      type: target.type,
      credentials: effectiveCredentials,
    );
    final downloaded = await _downloadAndParse(
      request.fetchUrl,
      type: target.type,
      basicAuth: request.basicAuth,
      userAgent: normalizedUserAgent,
      credentialedUrl: request.credentialedUrl,
    );

    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final index = current.indexWhere((playlist) => playlist.id == id);
      if (index == -1) {
        throw const PlaylistException('This playlist was removed.');
      }

      if (_accessStarted[id] != accessGen) {
        throw const PlaylistException(
          "Another change to this playlist's login was made first. Please try again.",
        );
      }

      final previousPlaylist = current[index];
      final previousCredentials = previousPlaylist.hasCredentials
          ? await _credentialStore.read(id)
          : null;
      final cacheFile = _cacheFileName(id);
      final previousCache = await _cacheStore.read(cacheFile);

      final wrote = await _cacheStore.tryWrite(cacheFile, downloaded.encoded);
      if (!wrote) {
        throw const PlaylistException(
          'Could not save the playlist on this device.',
        );
      }

      if (effectiveCredentials != null) {
        try {
          await _credentialStore.write(id, effectiveCredentials);
        } catch (error) {
          await _restoreCache(cacheFile, previousCache);
          await _restoreCredentials(id, previousCredentials);
          if (error is StateError) {
            throw const PlaylistException(
              'Could not save the login securely on this device.',
            );
          }
          rethrow;
        }
      }

      final updatedPlaylist = previousPlaylist.copyWith(
        userAgent: normalizedUserAgent,
        clearUserAgent: normalizedUserAgent == null,
        hasCredentials: effectiveCredentials != null,
        updatedAt: _clock(),
        channelCount: downloaded.liveCount,
      );
      final updatedList = List<Playlist>.of(current);
      updatedList[index] = updatedPlaylist;

      try {
        await _savePlaylists(updatedList);
      } catch (_) {
        await _restoreCache(cacheFile, previousCache);
        if (effectiveCredentials != null) {
          await _restoreCredentials(id, previousCredentials);
        }
        rethrow;
      }

      _accessRevision[id] = (_accessRevision[id] ?? 0) + 1;
      return updatedPlaylist;
    });
  }

  @override
  Future<Playlist> clearLogin(String id) {
    final accessGen = (_accessStarted[id] ?? 0) + 1;
    _accessStarted[id] = accessGen;

    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final index = current.indexWhere((playlist) => playlist.id == id);
      if (index == -1) {
        throw const PlaylistException('This playlist was removed.');
      }

      if (_accessStarted[id] != accessGen) {
        throw const PlaylistException(
          "Another change to this playlist's login was made first. Please try again.",
        );
      }

      final updatedPlaylist = current[index].copyWith(hasCredentials: false);
      final updatedList = List<Playlist>.of(current);
      updatedList[index] = updatedPlaylist;

      await _savePlaylists(updatedList);

      try {
        await _credentialStore.delete(id);
      } catch (error) {
        if (error is StateError) {
          final remaining = await _credentialStore.read(id);
          if (remaining != null) {
            try {
              await _savePlaylists(current);
            } catch (_) {}
            throw const PlaylistException(
              'Could not remove the saved login from this device.',
            );
          }
          _accessRevision[id] = (_accessRevision[id] ?? 0) + 1;
          return updatedPlaylist;
        }
        try {
          await _savePlaylists(current);
        } catch (_) {}
        rethrow;
      }

      _accessRevision[id] = (_accessRevision[id] ?? 0) + 1;
      return updatedPlaylist;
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

      try {
        await _credentialStore.delete(id);
      } catch (error) {
        if (error is StateError) {
          throw const PlaylistException(
            'The playlist was removed, but its saved login could not be deleted from this device.',
          );
        }
        rethrow;
      }
    });
  }

  @override
  Future<Playlist> refresh(String id) async {
    final target = _findPlaylist(id);
    if (target == null) {
      throw const PlaylistException('This playlist was removed.');
    }

    final outcome = await _downloadAndCommit(target);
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

    final outcome = await _downloadAndCommit(target);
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

  Future<_CommitOutcome> _downloadAndCommit(Playlist target) async {
    final id = target.id;
    final gen = (_started[id] ?? 0) + 1;
    _started[id] = gen;
    final startRevision = _accessRevision[id] ?? 0;

    if (target.type == PlaylistType.xtream && !target.hasCredentials) {
      throw const PlaylistException(
        'Add a login with Edit login to refresh this playlist.',
      );
    }

    PlaylistCredentials? snapshotCredentials;
    if (target.hasCredentials) {
      snapshotCredentials = await _credentialStore.read(id);
      if (snapshotCredentials == null) {
        throw const PlaylistException(
          'The saved login for this playlist is missing. Choose Edit login to enter it again.',
        );
      }
    }

    final request = _buildFetchRequest(
      url: target.url,
      type: target.type,
      credentials: snapshotCredentials,
    );

    final downloaded = await _downloadAndParse(
      request.fetchUrl,
      type: target.type,
      basicAuth: request.basicAuth,
      userAgent: target.userAgent,
      credentialedUrl: request.credentialedUrl,
    );

    return _enqueueCommit(() async {
      final current = _preferences.playlists();
      final index = current.indexWhere((playlist) => playlist.id == id);
      if (index == -1) {
        throw const PlaylistException('This playlist was removed.');
      }

      final latest = current[index];
      final committedGen = _committed[id] ?? 0;
      if (gen <= committedGen || (_accessRevision[id] ?? 0) != startRevision) {
        return _CommitOutcome(playlist: latest, entries: null);
      }

      final latestCredentials =
          latest.hasCredentials ? await _credentialStore.read(id) : null;
      if (latest.url != target.url ||
          latest.type != target.type ||
          latest.userAgent != target.userAgent ||
          latest.hasCredentials != target.hasCredentials ||
          latestCredentials != snapshotCredentials) {
        return _CommitOutcome(playlist: latest, entries: null);
      }

      final cacheFile = _cacheFileName(id);
      final previous = await _cacheStore.read(cacheFile);

      final wrote = await _cacheStore.tryWrite(cacheFile, downloaded.encoded);
      if (!wrote) {
        throw const PlaylistException(
          'Could not save the playlist on this device.',
        );
      }

      final updatedPlaylist = latest.copyWith(
        updatedAt: _clock(),
        channelCount: downloaded.liveCount,
      );
      final updatedList = List<Playlist>.of(current);
      updatedList[index] = updatedPlaylist;

      try {
        await _savePlaylists(updatedList);
      } catch (_) {
        await _restoreCache(cacheFile, previous);
        rethrow;
      }

      _committed[id] = gen;
      return _CommitOutcome(
        playlist: updatedPlaylist,
        entries: downloaded.entries,
      );
    });
  }

  Future<_DownloadedPlaylist> _downloadAndParse(
    String url, {
    required PlaylistType type,
    required PlaylistCredentials? basicAuth,
    required String? userAgent,
    required bool credentialedUrl,
  }) async {
    final raw = await _remote.fetch(
      url,
      basicAuth: basicAuth,
      userAgent: userAgent,
      credentialedUrl: credentialedUrl,
    );

    if (looksLikeHlsManifest(raw)) {
      throw PlaylistException(
        type == PlaylistType.xtream
            ? 'The server did not return a playlist. Check the server address, username and password.'
            : 'This looks like a single stream, not a playlist of channels.',
      );
    }
    if (!looksLikeM3u(raw)) {
      throw PlaylistException(
        type == PlaylistType.xtream
            ? 'The server did not return a playlist. Check the server address, username and password.'
            : 'This does not look like an M3U playlist.',
      );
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

  Future<void> _restoreCache(String cacheFile, CachedPayload? previous) async {
    if (previous != null) {
      await _cacheStore.tryWrite(cacheFile, previous.contents);
    } else {
      await _cacheStore.delete(cacheFile);
    }
  }

  Future<void> _restoreCredentials(
    String id,
    PlaylistCredentials? previous,
  ) async {
    try {
      if (previous == null) {
        await _credentialStore.delete(id);
      } else {
        await _credentialStore.write(id, previous);
      }
    } catch (_) {}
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

  static PlaylistCredentials _validateM3uCredentials(
    PlaylistCredentials credentials,
  ) {
    final username = credentials.username.trim();
    if (username.isEmpty) {
      throw const PlaylistException('Enter the username too.');
    }
    return PlaylistCredentials(
      username: username,
      password: credentials.password,
    );
  }

  static PlaylistCredentials _validateXtreamCredentials(
    PlaylistCredentials? credentials,
  ) {
    if (credentials == null) {
      throw const PlaylistException('Enter the username and password.');
    }
    final username = credentials.username.trim();
    if (username.isEmpty || credentials.password.isEmpty) {
      throw const PlaylistException('Enter the username and password.');
    }
    return PlaylistCredentials(
      username: username,
      password: credentials.password,
    );
  }

  static ({
    String fetchUrl,
    PlaylistCredentials? basicAuth,
    bool credentialedUrl,
  }) _buildFetchRequest({
    required String url,
    required PlaylistType type,
    required PlaylistCredentials? credentials,
  }) {
    if (type == PlaylistType.xtream) {
      if (credentials == null) {
        throw const PlaylistException('Enter the username and password.');
      }
      try {
        return (
          fetchUrl: xtreamPlaylistUrl(url, credentials),
          basicAuth: null,
          credentialedUrl: true,
        );
      } on FormatException {
        throw const PlaylistException(
          'Enter an http or https server address.',
        );
      }
    }
    return (
      fetchUrl: url,
      basicAuth: credentials,
      credentialedUrl: false,
    );
  }

  static String? _normalizeUserAgent(String? userAgent) {
    final trimmed = userAgent?.trim();
    return trimmed != null && trimmed.isNotEmpty ? trimmed : null;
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
