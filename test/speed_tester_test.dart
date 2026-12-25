import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/datasources/speed_tester.dart';

/// Answers every request with 10 kB each 10 ms, until [bytes] are sent.
Future<HttpServer> _serve({
  int status = 200,
  int bytes = 1 << 30,
  void Function(HttpRequest request)? onRequest,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    onRequest?.call(request);
    final response = request.response
      ..statusCode = status
      ..bufferOutput = false;
    try {
      for (var sent = 0; status == 200 && sent < bytes; sent += 10000) {
        response.add(List.filled(10000, 0));
        await response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await response.close();
    } catch (_) {
      // The client hung up.
    }
  });
  addTearDown(() => server.close(force: true));
  return server;
}

SpeedTester _tester(
  HttpServer server, {
  int maxBytes = 1 << 30,
  Duration duration = const Duration(milliseconds: 600),
}) => SpeedTester(
  endpoint: 'http://127.0.0.1:${server.port}/down',
  duration: duration,
  warmUp: const Duration(milliseconds: 150),
  tick: const Duration(milliseconds: 40),
  connections: 2,
  maxBytes: maxBytes,
);

void main() {
  test('reports speeds while it runs, then ends with the average', () async {
    final server = await _serve();
    final speeds = await _tester(server).measure().toList();

    expect(speeds.length, greaterThan(5));
    // Two connections of at most 1 MB/s each; timers may run late, never early.
    expect(speeds.last, inInclusiveRange(200e3, 2.2e6));
  });

  test('asks for more when a download runs out', () async {
    var requests = 0;
    final server = await _serve(bytes: 50000, onRequest: (_) => requests++);
    await _tester(server).measure().toList();

    expect(requests, greaterThan(2));
  });

  test('stops at the data limit', () async {
    final server = await _serve();
    final watch = Stopwatch()..start();
    final speeds = await _tester(
      server,
      maxBytes: 100000,
      duration: const Duration(seconds: 20),
    ).measure().toList();

    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    expect(speeds.last, greaterThan(0));
  });

  test('a refusing server is an error', () async {
    final server = await _serve(status: 429);
    await expectLater(
      _tester(server).measure().toList(),
      throwsA(
        isA<SpeedTestException>().having((e) => e.refused, 'refused', isTrue),
      ),
    );
  });

  test('an unreachable server is an error', () async {
    final server = await _serve();
    final tester = _tester(server);
    await server.close(force: true);
    await expectLater(
      tester.measure().toList(),
      throwsA(
        isA<SpeedTestException>().having((e) => e.refused, 'refused', isFalse),
      ),
    );
  });

  test('a server that never answers is an error', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((_) {});
    addTearDown(() => server.close(force: true));
    await expectLater(
      _tester(server).measure().toList(),
      throwsA(isA<SpeedTestException>()),
    );
  });

  test('cancelling ends the downloads', () async {
    var open = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      open++;
      request.response.contentLength = 1 << 30;
      // ignore: close_sinks, destroyed in the tear down
      final socket = await request.response.detachSocket();
      addTearDown(socket.destroy);
      socket
        ..listen((_) {}, onDone: () => open--, onError: (_) => open--)
        ..add(List.filled(10000, 0));
    });
    addTearDown(() => server.close(force: true));

    final running = _tester(
      server,
      duration: const Duration(seconds: 20),
    ).measure().listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(open, 2);
    await running.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(open, 0);
  });
}
