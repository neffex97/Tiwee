import 'package:tiwee/domain/entities/playlist_entity.dart';

/// User-facing failure raised by playlist validation or storage operations.
///
/// Messages never include the playlist URL because it may embed credentials.
class PlaylistException implements Exception {
  const PlaylistException(this.message);

  final String message;

  @override
  String toString() => 'PlaylistException: $message';
}

/// Contract for managing user-added playlists and their cached entries.
abstract class IPlaylistRepository {
  /// Returns all saved playlists in insertion order.
  List<Playlist> playlists();

  /// Downloads, validates, caches, and saves a new playlist.
  Future<Playlist> add({
    required String name,
    required String url,
    required bool isAdult,
  });

  /// Renames an existing playlist and persists the change.
  Future<void> rename(String id, String name);

  /// Deletes the playlist and its cached entries.
  Future<void> remove(String id);

  /// Re-downloads and replaces the cached entries for [id].
  Future<Playlist> refresh(String id);

  /// Returns all parsed entries (live, movie, series) for [id].
  ///
  /// When [allowDownload] is true and the cache is missing or unreadable,
  /// re-fetches from the playlist URL.
  Future<List<PlaylistEntry>> entries(String id, {bool allowDownload = true});
}
