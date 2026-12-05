import 'dart:convert';

import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';

const String _playlistIdPrefix = 'pl:';
const String _ungroupedLabel = 'Ungrouped';

// 64-bit FNV-1a offset basis (0xcbf29ce484222325) split so it compiles under
// Dart's signed 64-bit integer literals.
const int _fnvOffsetBasis = (0xcbf29ce4 << 32) | 0x84222325;
const int _fnvPrime = 0x100000001b3;

/// Converts a live [PlaylistEntry] into a [ChannelEntity] compatible with the
/// existing grid, favourites, and player.
ChannelEntity entryToChannel(
  String playlistId,
  PlaylistEntry entry, {
  int occurrence = 0,
}) {
  final hash = _fnv1a64('${playlistEntryIdentity(entry)}\u0000$occurrence');
  final group = entry.group;
  final categories = group != null && group.isNotEmpty
      ? <String>[group]
      : const <String>[_ungroupedLabel];

  return ChannelEntity(
    id: '$_playlistIdPrefix$playlistId:$hash',
    name: entry.name,
    altNames: const <String>[],
    country: entry.country ?? '',
    categories: categories,
    isNsfw: false,
    logo: entry.logo,
    streams: <StreamEntity>[
      StreamEntity(
        url: entry.url,
        title: entry.name,
        userAgent: entry.userAgent,
        referrer: entry.referrer,
      ),
    ],
  );
}

/// What makes two playlist rows the same channel: URL, name, group and the
/// playback headers. Used both for channel ids and for numbering exact
/// duplicates, so a favourite keeps resolving to the same row when a provider
/// reorders rows that differ in any of these.
String playlistEntryIdentity(PlaylistEntry entry) => [
      entry.url,
      entry.name,
      entry.group ?? '',
      entry.userAgent ?? '',
      entry.referrer ?? '',
    ].join('\u0000');

/// Whether [id] identifies a channel imported from a user playlist.
bool isPlaylistChannelId(String id) => playlistIdOfChannel(id) != null;

/// Extracts the owning playlist id from a `pl:<playlistId>:<hash>` channel id,
/// or returns `null` for built-in catalog ids.
String? playlistIdOfChannel(String id) {
  if (!id.startsWith(_playlistIdPrefix)) return null;
  final secondColon = id.indexOf(':', _playlistIdPrefix.length);
  if (secondColon <= _playlistIdPrefix.length) return null;
  return id.substring(_playlistIdPrefix.length, secondColon);
}

String _fnv1a64(String input) {
  var hash = _fnvOffsetBasis;
  for (final byte in utf8.encode(input)) {
    hash ^= byte;
    hash *= _fnvPrime;
  }
  final high = (hash >>> 32).toRadixString(16).padLeft(8, '0');
  final low = (hash & 0xffffffff).toRadixString(16).padLeft(8, '0');
  return '$high$low';
}
