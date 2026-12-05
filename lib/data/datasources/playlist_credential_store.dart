import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';

/// Persists per-playlist logins outside `SharedPreferences`.
abstract class PlaylistCredentialStore {
  Future<PlaylistCredentials?> read(String playlistId);
  Future<void> write(String playlistId, PlaylistCredentials credentials);
  Future<void> delete(String playlistId);
}

/// Keychain / Keystore backed implementation of [PlaylistCredentialStore].
class SecurePlaylistCredentialStore implements PlaylistCredentialStore {
  SecurePlaylistCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? _defaultStorage;

  static const FlutterSecureStorage _defaultStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  final FlutterSecureStorage _storage;

  static String _keyFor(String playlistId) => 'playlist_login_$playlistId';

  @override
  Future<PlaylistCredentials?> read(String playlistId) async {
    try {
      final raw = await _storage.read(key: _keyFor(playlistId));
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      if (decoded['username'] is! String || decoded['password'] is! String) {
        return null;
      }
      return PlaylistCredentials.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(
    String playlistId,
    PlaylistCredentials credentials,
  ) async {
    final encoded = jsonEncode(credentials.toJson());
    try {
      await _storage.write(key: _keyFor(playlistId), value: encoded);
    } catch (_) {
      throw StateError('Could not save the login securely.');
    }
  }

  @override
  Future<void> delete(String playlistId) async {
    try {
      await _storage.delete(key: _keyFor(playlistId));
    } catch (_) {
      throw StateError('Could not remove the saved login.');
    }
  }
}

/// In-memory [PlaylistCredentialStore] fake for unit and widget tests.
class InMemoryPlaylistCredentialStore implements PlaylistCredentialStore {
  InMemoryPlaylistCredentialStore([
    Map<String, PlaylistCredentials>? initial,
  ]) : _store = Map<String, PlaylistCredentials>.of(initial ?? const {});

  final Map<String, PlaylistCredentials> _store;

  int readCount = 0;
  bool failWrites = false;
  bool persistBeforeFailing = false;
  bool failDeletes = false;
  bool deleteThenFail = false;

  @override
  Future<PlaylistCredentials?> read(String playlistId) async {
    readCount++;
    return _store[playlistId];
  }

  @override
  Future<void> write(
    String playlistId,
    PlaylistCredentials credentials,
  ) async {
    if (failWrites) {
      if (persistBeforeFailing) {
        _store[playlistId] = credentials;
      }
      throw StateError('Could not save the login securely.');
    }
    _store[playlistId] = credentials;
  }

  @override
  Future<void> delete(String playlistId) async {
    if (deleteThenFail) {
      _store.remove(playlistId);
      throw StateError('Could not remove the saved login.');
    }
    if (failDeletes) {
      throw StateError('Could not remove the saved login.');
    }
    _store.remove(playlistId);
  }
}
