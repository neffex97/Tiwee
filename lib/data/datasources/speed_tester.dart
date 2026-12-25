import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// The speed could not be measured.
class SpeedTestException implements Exception {
  const SpeedTestException({this.refused = false});

  /// The server answered but would not send data, for instance after too many
  /// tests; otherwise it could not be reached.
  final bool refused;
}

/// Measures the download speed by fetching test data from [endpoint].
class SpeedTester {
  SpeedTester({
    Dio? dio,
    this.endpoint = 'https://speed.cloudflare.com/__down?bytes=25000000',
    this.duration = const Duration(seconds: 10),
    this.warmUp = const Duration(seconds: 2),
    this.tick = const Duration(milliseconds: 200),
    this.connections = 3,
    this.maxBytes = 250000000,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 10),
             ),
           );

  final Dio _dio;
  final String endpoint;

  /// How long to measure, from the first byte.
  final Duration duration;

  /// The start left out of the result: a connection needs time to get going.
  final Duration warmUp;
  final Duration tick;
  final int connections;

  /// Ends the test early on a fast connection, to save data.
  final int maxBytes;

  /// The current speed in bytes per second, every [tick]. The last value is the
  /// result: the average after [warmUp]. Ends with a [SpeedTestException] when
  /// nothing could be measured. Cancelling ends the downloads.
  Stream<double> measure() {
    final run = _Run(this);
    return run.controller.stream;
  }
}

class _Run {
  _Run(this._tester) {
    controller = StreamController<double>(onListen: _start, onCancel: _stop);
  }

  final SpeedTester _tester;
  late final StreamController<double> controller;
  final CancelToken _cancel = CancelToken();
  final Set<StreamSubscription<Uint8List>> _downloads = {};
  final Stopwatch _watch = Stopwatch();

  /// Totals of the last second, for the current speed.
  final Queue<({int bytes, Duration at})> _recent = Queue();
  Timer? _ticker;
  Timer? _silence;
  int _bytes = 0;
  ({int bytes, Duration at})? _warm;
  int _working = 0;
  bool _done = false;
  bool _refused = false;

  void _start() {
    // Counts from the request; the ticker takes over from the first byte.
    _silence = Timer(_tester.duration, _finish);
    _working = _tester.connections;
    for (var i = 0; i < _tester.connections; i++) {
      unawaited(_download());
    }
  }

  /// Fetches the test data again and again. One connection that fails leaves
  /// the measuring to the others.
  Future<void> _download() async {
    try {
      while (!_done) {
        final before = _bytes;
        final response = await _tester._dio.get<ResponseBody>(
          _tester.endpoint,
          cancelToken: _cancel,
          options: Options(responseType: ResponseType.stream),
        );
        if (_done) return;
        final finished = Completer<void>();
        final download = response.data!.stream.listen(
          _onData,
          onError: finished.completeError,
          onDone: finished.complete,
          cancelOnError: true,
        );
        _downloads.add(download);
        await finished.future;
        _downloads.remove(download);
        // An empty answer would be asked for again without end.
        if (_bytes == before) break;
      }
    } catch (error) {
      // The worker is counted out below.
      _refused |=
          error is DioException && error.type == DioExceptionType.badResponse;
    }
    _working--;
    if (_working == 0) _finish();
  }

  void _onData(Uint8List data) {
    if (_done) return;
    if (!_watch.isRunning) {
      _watch.start();
      _silence?.cancel();
      _ticker = Timer.periodic(_tester.tick, (_) => _onTick());
    }
    _bytes += data.length;
    if (_bytes >= _tester.maxBytes) _finish();
  }

  void _onTick() {
    final now = (bytes: _bytes, at: _watch.elapsed);
    if (_warm == null && now.at >= _tester.warmUp) _warm = now;
    if (now.at >= _tester.duration) {
      _finish();
      return;
    }
    _recent.addLast(now);
    while (now.at - _recent.first.at > const Duration(seconds: 1)) {
      _recent.removeFirst();
    }
    final since = _recent.length > 1
        ? _recent.first
        : (bytes: 0, at: Duration.zero);
    controller.add(_speed(since, now));
  }

  double _speed(
    ({int bytes, Duration at}) from,
    ({int bytes, Duration at}) to,
  ) {
    final micros = (to.at - from.at).inMicroseconds;
    return micros <= 0 ? 0 : (to.bytes - from.bytes) * 1e6 / micros;
  }

  void _finish() {
    if (_done) return;
    final end = (bytes: _bytes, at: _watch.elapsed);
    var result = _speed(_warm ?? (bytes: 0, at: Duration.zero), end);
    // Everything may have arrived before the warm-up was over.
    if (result == 0) result = _speed((bytes: 0, at: Duration.zero), end);
    _stop();
    if (result > 0) {
      controller.add(result);
    } else {
      controller.addError(SpeedTestException(refused: _refused));
    }
    unawaited(controller.close());
  }

  void _stop() {
    _done = true;
    _ticker?.cancel();
    _silence?.cancel();
    _watch.stop();
    for (final download in _downloads) {
      unawaited(download.cancel());
    }
    _downloads.clear();
    if (!_cancel.isCancelled) _cancel.cancel();
  }
}
