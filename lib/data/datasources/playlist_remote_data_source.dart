import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';

/// Maximum playlist download size (64 MiB).
const int kMaxPlaylistBytes = 64 * 1024 * 1024;

/// Remote data source for downloading user-provided M3U/M3U8 playlists.
///
/// Only handles transport and UTF-8 decoding. Never includes the URL in any
/// error message because playlist URLs frequently embed credentials.
class PlaylistRemoteDataSource {
  PlaylistRemoteDataSource({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 120),
              ),
            );

  final Dio _dio;

  /// Downloads and UTF-8 decodes the playlist at [url].
  ///
  /// Throws [ApiException] for non-HTTP(S) URLs, transport failures, bad
  /// HTTP statuses, empty responses, or payloads exceeding [kMaxPlaylistBytes].
  Future<String> fetch(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !_isHttpUri(uri)) {
      throw ApiException('Please enter a valid http or https URL.');
    }

    final cancelToken = CancelToken();
    var tooLarge = false;

    try {
      final response = await _dio.get<List<int>>(
        url,
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.bytes),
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

      return _decodeUtf8InBackground(data);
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

  static bool _isHttpUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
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
        return 'The server rejected the playlist request.';
      case DioExceptionType.cancel:
        return 'The playlist request was cancelled.';
      case DioExceptionType.badCertificate:
        return 'Could not verify the playlist server certificate.';
      case DioExceptionType.unknown:
        return 'Could not load the playlist.';
    }
  }
}
