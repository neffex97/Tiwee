import 'package:tiwee/domain/entities/playlist_credentials.dart';

/// Parses [raw] as an http/https Xtream server base, returning
/// `scheme://host[:port][/path]` or `null` when invalid.
///
/// Drops userinfo, query, and fragment, and strips any trailing `/` or
/// `/get.php` from the path.
String? normalizeXtreamServer(String raw) {
  final uri = _parseXtreamBase(raw);
  return uri?.toString();
}

/// Builds the Xtream Codes M3U fetch URL for [server] and [credentials].
///
/// Throws [FormatException] when [server] is not a valid http/https server URL.
String xtreamPlaylistUrl(String server, PlaylistCredentials credentials) {
  final base = _parseXtreamBase(server);
  if (base == null) {
    throw const FormatException('Please enter a valid http or https server.');
  }
  final basePath = base.path;
  final requestPath = '$basePath/get.php';
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: requestPath,
    queryParameters: <String, String>{
      'username': credentials.username,
      'password': credentials.password,
      'type': 'm3u_plus',
      'output': 'm3u8',
    },
  ).toString();
}

/// Extracts `user[:password]@` userinfo from [url] if present.
///
/// Returns the URL without userinfo and the percent-decoded credentials, or
/// the original [url] and `null` when no userinfo is present. If userinfo
/// decodes with an empty username, returns the stripped URL and `null`.
///
/// Throws [FormatException] if userinfo contains invalid percent-encoding.
({String url, PlaylistCredentials? credentials}) splitUserInfo(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isEmpty) {
    return (url: url, credentials: null);
  }

  final rawUserInfo = uri.userInfo;
  final colonIndex = rawUserInfo.indexOf(':');
  final rawUser =
      colonIndex == -1 ? rawUserInfo : rawUserInfo.substring(0, colonIndex);
  final rawPassword =
      colonIndex == -1 ? '' : rawUserInfo.substring(colonIndex + 1);

  final String username;
  final String password;
  try {
    username = Uri.decodeComponent(rawUser);
    password = Uri.decodeComponent(rawPassword);
  } catch (_) {
    throw const FormatException('Malformed login in address.');
  }

  final strippedUrl = uri.replace(userInfo: '').toString();
  if (username.isEmpty) {
    return (url: strippedUrl, credentials: null);
  }

  return (
    url: strippedUrl,
    credentials: PlaylistCredentials(
      username: username,
      password: password,
    ),
  );
}

Uri? _parseXtreamBase(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;

  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') || uri.host.isEmpty) {
    return null;
  }

  var path = _stripTrailingSlashes(uri.path);
  if (path.endsWith('/get.php')) {
    path = _stripTrailingSlashes(
      path.substring(0, path.length - '/get.php'.length),
    );
  }

  return Uri(
    scheme: scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path.isEmpty ? null : path,
  );
}

String _stripTrailingSlashes(String path) {
  var result = path;
  while (result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}
