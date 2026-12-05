import 'dart:convert';
import 'dart:isolate';

import 'package:tiwee/domain/entities/playlist_entity.dart';

/// Current layout of the per-playlist disk cache. Bump when the encoded shape
/// changes so stale files are discarded instead of mis-parsed.
const int kPlaylistCacheVersion = 1;

/// Encodes [entries] on a background isolate so large playlists do not jank
/// the UI.
Future<String> encodePlaylistEntriesInBackground(List<PlaylistEntry> entries) {
  return Isolate.run(() => encodePlaylistEntries(entries));
}

/// Decodes a cached playlist payload on a background isolate.
Future<List<PlaylistEntry>> decodePlaylistEntriesInBackground(String payload) {
  return Isolate.run(() => decodePlaylistEntries(payload));
}

/// Encodes [entries] into a versioned JSON payload for on-disk caching.
String encodePlaylistEntries(List<PlaylistEntry> entries) {
  return jsonEncode(<String, dynamic>{
    'v': kPlaylistCacheVersion,
    'e': <Map<String, dynamic>>[
      for (final entry in entries)
        <String, dynamic>{
          'n': entry.name,
          'u': entry.url,
          'k': entry.kind.name,
          if (entry.group != null) 'g': entry.group,
          if (entry.logo != null) 'l': entry.logo,
          if (entry.tvgId != null) 't': entry.tvgId,
          if (entry.country != null) 'c': entry.country,
          if (entry.userAgent != null) 'ua': entry.userAgent,
          if (entry.referrer != null) 'r': entry.referrer,
        },
    ],
  });
}

/// Reverses [encodePlaylistEntries]. Returns an empty list for payloads written
/// by a different cache version or for anything that fails to parse.
List<PlaylistEntry> decodePlaylistEntries(String payload) {
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) return const <PlaylistEntry>[];
    if (decoded['v'] != kPlaylistCacheVersion) return const <PlaylistEntry>[];

    final rawEntries = decoded['e'];
    if (rawEntries is! List<dynamic>) return const <PlaylistEntry>[];

    final kindsByName = MediaKind.values.asNameMap();
    final result = <PlaylistEntry>[];

    for (final raw in rawEntries) {
      if (raw is! Map<String, dynamic>) return const <PlaylistEntry>[];

      final name = raw['n'];
      final url = raw['u'];
      final rawKind = raw['k'];
      if (name is! String || url is! String || rawKind is! String) {
        return const <PlaylistEntry>[];
      }

      final kind = kindsByName[rawKind];
      if (kind == null) return const <PlaylistEntry>[];

      result.add(
        PlaylistEntry(
          name: name,
          url: url,
          kind: kind,
          group: raw['g'] as String?,
          logo: raw['l'] as String?,
          tvgId: raw['t'] as String?,
          country: raw['c'] as String?,
          userAgent: raw['ua'] as String?,
          referrer: raw['r'] as String?,
        ),
      );
    }

    return result;
  } catch (_) {
    return const <PlaylistEntry>[];
  }
}
