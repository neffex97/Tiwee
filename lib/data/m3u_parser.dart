import 'dart:isolate';

import 'package:tiwee/domain/entities/playlist_entity.dart';

final RegExp _lineSplitPattern = RegExp(r'\r?\n');
final RegExp _attrPattern = RegExp('([A-Za-z0-9_-]+)="([^"]*)"');
const List<String> _vodFileExtensions = <String>[
  '.mp4',
  '.mkv',
  '.avi',
  '.mov',
  '.m4v',
  '.wmv',
  '.flv',
];

const String _utf8Bom = '\uFEFF';
const String _extInfPrefix = '#EXTINF:';
const String _extVlcOptPrefix = '#EXTVLCOPT:';

/// Returns true when [source] looks like an M3U channel playlist.
bool looksLikeM3u(String source) {
  final cleaned = _stripBom(source);
  final trimmed = cleaned.trimLeft();
  if (trimmed.isEmpty) return false;
  if (trimmed.startsWith('#EXTM3U')) return true;

  for (final rawLine in cleaned.split(_lineSplitPattern)) {
    if (rawLine.trimLeft().startsWith(_extInfPrefix)) return true;
  }
  return false;
}

/// Returns true when [source] is an HLS media or master manifest rather than
/// a channel list, so individual segments are never imported as channels.
bool looksLikeHlsManifest(String source) {
  final cleaned = _stripBom(source);
  for (final rawLine in cleaned.split(_lineSplitPattern)) {
    final trimmed = rawLine.trimLeft();
    if (trimmed.startsWith('#EXT-X-TARGETDURATION') ||
        trimmed.startsWith('#EXT-X-STREAM-INF') ||
        trimmed.startsWith('#EXT-X-MEDIA-SEQUENCE')) {
      return true;
    }
  }
  return false;
}

/// Runs [parseM3u] off the UI isolate so multi-megabyte lists stay smooth.
Future<List<PlaylistEntry>> parseM3uInBackground(String source) {
  return Isolate.run(() => parseM3u(source));
}

/// Parses an M3U/M3U8 playlist string into [PlaylistEntry] items.
///
/// Pure and defensive: malformed or orphan lines and non-HTTP(S) URLs are
/// skipped without throwing.
List<PlaylistEntry> parseM3u(String source) {
  final cleaned = _stripBom(source);
  if (cleaned.trim().isEmpty) return const <PlaylistEntry>[];

  final entries = <PlaylistEntry>[];
  _ExtInfMeta? pendingInf;
  String? pendingUserAgent;
  String? pendingReferrer;

  for (final rawLine in cleaned.split(_lineSplitPattern)) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#')) {
      if (line.startsWith(_extInfPrefix)) {
        pendingInf = _parseExtInf(line);
        pendingUserAgent = null;
        pendingReferrer = null;
      } else if (line.startsWith(_extVlcOptPrefix) && pendingInf != null) {
        final option = line.substring(_extVlcOptPrefix.length);
        final equalsIndex = option.indexOf('=');
        if (equalsIndex > 0) {
          final key = option.substring(0, equalsIndex).trim().toLowerCase();
          final value = option.substring(equalsIndex + 1).trim();
          if (value.isNotEmpty) {
            if (key == 'http-user-agent') {
              pendingUserAgent = value;
            } else if (key == 'http-referrer') {
              pendingReferrer = value;
            }
          }
        }
      }
      continue;
    }

    final inf = pendingInf;
    final userAgent = pendingUserAgent;
    final referrer = pendingReferrer;
    pendingInf = null;
    pendingUserAgent = null;
    pendingReferrer = null;

    if (inf == null) continue;

    final uri = Uri.tryParse(line);
    if (uri == null || !_isHttpUri(uri)) continue;

    final name = _resolveName(inf);
    if (name == null) continue;

    entries.add(
      PlaylistEntry(
        name: name,
        url: line,
        kind: _inferKind(uri),
        group: inf.group,
        logo: inf.logo,
        tvgId: inf.tvgId,
        country: inf.country,
        userAgent: userAgent,
        referrer: referrer,
      ),
    );
  }

  return entries;
}

String _stripBom(String source) {
  return source.startsWith(_utf8Bom) ? source.substring(1) : source;
}

bool _isHttpUri(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

/// The display name is the text after the delimiter, verbatim. An entry
/// without one is skipped: guessing a name from the URL could expose
/// credentials embedded in its path.
String? _resolveName(_ExtInfMeta inf) => inf.name.isEmpty ? null : inf.name;

MediaKind _inferKind(Uri uri) {
  final path = uri.path.toLowerCase();
  if (path.contains('/movie/')) return MediaKind.movie;
  if (path.contains('/series/')) return MediaKind.series;

  if (_vodFileExtensions.any(path.endsWith)) {
    return MediaKind.movie;
  }

  return MediaKind.live;
}

_ExtInfMeta? _parseExtInf(String line) {
  var inQuotes = false;
  var splitIndex = -1;
  for (var i = _extInfPrefix.length; i < line.length; i++) {
    final codeUnit = line.codeUnitAt(i);
    if (codeUnit == 0x22) {
      inQuotes = !inQuotes;
    } else if (codeUnit == 0x2c && !inQuotes) {
      splitIndex = i;
      break;
    }
  }

  if (splitIndex == -1) {
    // A stray quote makes the delimiter look quoted. It follows the last
    // attribute, so take the first comma after the last quote, or the last
    // comma of all when the name has quotes too.
    splitIndex = line.indexOf(',', line.lastIndexOf('"') + 1);
    if (splitIndex == -1) splitIndex = line.lastIndexOf(',');
  }
  if (splitIndex == -1) return null;

  final attrSection = line.substring(_extInfPrefix.length, splitIndex);
  final displayName = line.substring(splitIndex + 1).trim();

  String? group;
  String? logo;
  String? tvgId;
  String? country;

  for (final match in _attrPattern.allMatches(attrSection)) {
    final key = match.group(1)!.toLowerCase();
    final value = match.group(2)!.trim();
    if (value.isEmpty) continue;

    switch (key) {
      case 'group-title':
        group = value;
      case 'tvg-logo':
        logo = value;
      case 'tvg-id':
        tvgId = value;
      case 'tvg-country':
        country = value;
    }
  }

  return _ExtInfMeta(
    name: displayName,
    group: group,
    logo: logo,
    tvgId: tvgId,
    country: country,
  );
}

class _ExtInfMeta {
  const _ExtInfMeta({
    required this.name,
    this.group,
    this.logo,
    this.tvgId,
    this.country,
  });

  final String name;
  final String? group;
  final String? logo;
  final String? tvgId;
  final String? country;
}
