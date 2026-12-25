/// A length for streams that have none, long enough never to be reached.
const Duration _never = Duration(days: 7);

final RegExp _playlist = RegExp(
  r'\.(m3u8|mpd|isml?)(/|$)',
  caseSensitive: false,
);

/// The length to give the player for [url], or null where it needs none.
///
/// On Android the player stays silent about a stream that is ready but has no
/// length, unless it comes with a playlist (HLS, DASH, Smooth Streaming). A
/// plain live stream, such as the .ts addresses of many providers, would load
/// for ever. A file that does have a length keeps its own.
Duration? endlessStreamDuration(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    return null;
  }
  return _playlist.hasMatch(uri.path) ? null : _never;
}
