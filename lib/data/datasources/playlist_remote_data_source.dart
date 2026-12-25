import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';

/// Maximum playlist download size (64 MiB).
const int kMaxPlaylistBytes = 64 * 1024 * 1024;

/// Remote data source for downloading user-provided M3U/M3U8 playlists.
///
/// Only handles transport and UTF-8 decoding. Never includes the URL or
/// credentials in any error message because playlist URLs frequently embed
/// secrets.
class PlaylistRemoteDataSource {
  PlaylistRemoteDataSource({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 120),
            ),
          );

  static const int _maxRedirects = 5;
  static const Set<int> _redirectStatuses = {301, 302, 303, 307, 308};

  final Dio _dio;

  /// Downloads and UTF-8 decodes the playlist at [url].
  ///
  /// When [basicAuth] is supplied, sends HTTP Basic auth on the initial origin
  /// and drops it if redirected to another origin. Refuses `https` to `http`
  /// downgrades while credentials are attached (via [basicAuth] or
  /// [credentialedUrl]), and refuses cross-origin redirects when
  /// [credentialedUrl] is true.
  ///
  /// Throws [ApiException] for non-HTTP(S) URLs, transport failures, bad
  /// HTTP statuses, unsafe or excessive redirects, empty responses, or
  /// payloads exceeding [kMaxPlaylistBytes].
  Future<String> fetch(
    String url, {
    PlaylistCredentials? basicAuth,
    String? userAgent,
    bool credentialedUrl = false,
  }) async {
    final initialUri = Uri.tryParse(url);
    if (initialUri == null || !_isHttpUri(initialUri)) {
      throw ApiException('Please enter a valid http or https URL.');
    }
    if (initialUri.userInfo.isNotEmpty) {
      throw ApiException(
        'Enter the login in the username and password fields instead of the address.',
      );
    }

    final trimmedUserAgent = userAgent?.trim();
    final effectiveUserAgent =
        trimmedUserAgent != null && trimmedUserAgent.isNotEmpty
        ? trimmedUserAgent
        : null;
    final authHeader = basicAuth == null
        ? null
        : 'Basic ${base64.encode(utf8.encode('${basicAuth.username}:${basicAuth.password}'))}';

    var currentUri = initialUri;
    var requestUrl = url;
    var hasAuthHeader = authHeader != null;

    for (var redirects = 0; ; redirects++) {
      final cancelToken = CancelToken();
      var tooLarge = false;
      final headers = <String, dynamic>{
        'User-Agent': ?effectiveUserAgent,
        if (hasAuthHeader && authHeader != null) 'Authorization': authHeader,
      };

      try {
        final response = await _dio.get<List<int>>(
          requestUrl,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.bytes,
            followRedirects: false,
            validateStatus: (status) =>
                status != null && status >= 200 && status < 400,
            headers: headers.isEmpty ? null : headers,
          ),
          onReceiveProgress: (received, total) {
            if (received > kMaxPlaylistBytes ||
                (total > 0 && total > kMaxPlaylistBytes)) {
              tooLarge = true;
              if (!cancelToken.isCancelled) {
                cancelToken.cancel();
              }
            }
          },
        );

        final statusCode = response.statusCode ?? 0;
        if (statusCode >= 300 && statusCode < 400) {
          final location = _locationHeader(response.headers)?.trim();
          if (!_redirectStatuses.contains(statusCode) ||
              location == null ||
              location.isEmpty) {
            throw ApiException(
              'The server rejected the playlist request.',
              response.statusCode,
            );
          }

          if (redirects >= _maxRedirects) {
            throw ApiException(
              'Too many redirects while loading the playlist.',
            );
          }

          final nextUri = _resolveRedirectTarget(currentUri, location);
          if (nextUri == null || !_isHttpUri(nextUri)) {
            throw ApiException('Please enter a valid http or https URL.');
          }
          if (nextUri.userInfo.isNotEmpty) {
            throw ApiException(
              'Enter the login in the username and password fields instead of the address.',
            );
          }

          if ((hasAuthHeader || credentialedUrl) &&
              currentUri.scheme.toLowerCase() == 'https' &&
              nextUri.scheme.toLowerCase() == 'http') {
            throw ApiException(
              'The playlist server redirected to an insecure address.',
            );
          }

          if (!_sameOrigin(currentUri, nextUri)) {
            if (credentialedUrl) {
              throw ApiException(
                'The playlist server redirected to a different address. '
                'Enter that address as the server instead.',
              );
            }
            hasAuthHeader = false;
          }

          currentUri = nextUri;
          requestUrl = nextUri.toString();
          continue;
        }

        final data = response.data;
        if (data == null || data.isEmpty) {
          throw ApiException(
            'The playlist returned an empty response.',
            response.statusCode,
          );
        }

        if (data.length > kMaxPlaylistBytes) {
          throw ApiException(
            'The playlist is larger than 64 MiB.',
            response.statusCode,
          );
        }

        return await _decodeUtf8InBackground(data);
      } on DioException catch (error) {
        if (tooLarge) {
          throw ApiException(
            'The playlist is larger than 64 MiB.',
            error.response?.statusCode,
          );
        }
        throw ApiException(_describe(error), error.response?.statusCode);
      }
    }
  }

  static bool _isHttpUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  static String? _locationHeader(Headers headers) {
    for (final entry in headers.map.entries) {
      if (entry.key.toLowerCase() == 'location' && entry.value.isNotEmpty) {
        return entry.value.first;
      }
    }
    return null;
  }

  static Uri? _resolveRedirectTarget(Uri currentUri, String location) {
    final parsed = Uri.tryParse(location);
    if (parsed == null) return null;
    try {
      return currentUri.resolveUri(parsed);
    } catch (_) {
      return null;
    }
  }

  static int _effectivePort(Uri uri) {
    if (uri.hasPort) return uri.port;
    return uri.scheme.toLowerCase() == 'https' ? 443 : 80;
  }

  static bool _sameOrigin(Uri a, Uri b) {
    return a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
        a.host.toLowerCase() == b.host.toLowerCase() &&
        _effectivePort(a) == _effectivePort(b);
  }

  static Future<String> _decodeUtf8InBackground(List<int> data) {
    final bytes = data is Uint8List ? data : Uint8List.fromList(data);
    final transferable = TransferableTypedData.fromList(<Uint8List>[bytes]);
    return Isolate.run(
      () => utf8.decode(
        transferable.materialize().asUint8List(),
        allowMalformed: true,
      ),
    );
  }

  /// Turns transport failures into user-facing messages from [DioExceptionType]
  /// alone so credentials in URLs or underlying socket errors never surface.
  static String _describe(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'The connection timed out while loading the playlist.';
      case DioExceptionType.connectionError:
        return 'No internet connection.';
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        if (statusCode == 401 || statusCode == 403) {
          return 'The provider rejected the login. Check your username and password.';
        }
        return 'The server rejected the playlist request.';
      case DioExceptionType.cancel:
        return 'The playlist request was cancelled.';
      case DioExceptionType.badCertificate:
        return 'Could not verify the playlist server certificate.';
      case DioExceptionType.unknown:
        return 'Could not load the playlist.';

      default:
        return 'Could not load the playlist.';
    }
  }
}
