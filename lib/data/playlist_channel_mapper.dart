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
///
/// [userAgent] is the playlist's own, for entries that do not name one. It is
/// not part of the id, so changing it keeps saved channels. Pass [identity]
/// when [playlistEntryIdentity] is already at hand.
ChannelEntity entryToChannel(
  String playlistId,
  PlaylistEntry entry, {
  int occurrence = 0,
  String? userAgent,
  String? identity,
}) {
  final hash = _fnv1a64(
    '${identity ?? playlistEntryIdentity(entry)}\u0000$occurrence',
  );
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
        userAgent: entry.userAgent ?? userAgent,
        referrer: entry.referrer,
      ),
    ],
  );
}

/// What makes two playlist rows the same channel: URL without the login, name,
/// group and the playback headers. Used both for channel ids and for numbering exact
/// duplicates, so a favourite keeps resolving to the same row when a provider
/// reorders rows that differ in any of these.
String playlistEntryIdentity(PlaylistEntry entry) => [
      _withoutLogin(entry.url),
      entry.name,
      entry.group ?? '',
      entry.userAgent ?? '',
      entry.referrer ?? '',
    ].join('\u0000');

final RegExp _userInfo = RegExp('^([^/?#]*//)[^/?#]*@');

/// `/live/<user>/<password>/<number>`, or the same without `live` directly
/// after the host: the addresses of Xtream servers.
final RegExp _xtreamLogin = RegExp(
  '^([^/?#]*//[^/?#]*/(?:(?:[^?#]*/)?live/)?)[^/?#]+/[^/?#]+/'
  r'(?=\d+(?:\.\w+)?(?:$|[?#]))',
);

final RegExp _loginParameter = RegExp(
  '([?&])(?:username|user|password|pass|token|auth|hash|signature|sig|'
  'expires|expiry|exp)=[^&#]*',
  caseSensitive: false,
);

/// [url] without the parts that change with the provider login, so that saved
/// channels survive a new password or a renewed token.
String _withoutLogin(String url) {
  var result = url;
  if (result.contains('@')) {
    result = result.replaceFirstMapped(_userInfo, (match) => match[1]!);
  }
  result = result.replaceFirstMapped(_xtreamLogin, (match) => match[1]!);
  if (result.contains('?')) {
    result = result.replaceAllMapped(_loginParameter, (match) => match[1]!);
  }
  return result;
}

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
