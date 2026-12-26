import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  int calls = 0;
  int failures = 0;
  int status = 200;
  Duration delay = Duration.zero;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (calls <= failures) {
      await Future<void>.delayed(delay);
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString('[]', status);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeHttpClientAdapter adapter;

  setUp(() {
    adapter = _FakeHttpClientAdapter();
  });

  IptvRemoteDataSource source({Duration budget = const Duration(seconds: 3)}) {
    return IptvRemoteDataSource(
      dio: Dio()..httpClientAdapter = adapter,
      retryDelays: const [Duration.zero, Duration.zero],
      retryBudget: budget,
    );
  }

  test('recovers after two connection errors', () async {
    adapter.failures = 2;
    expect(await source().getChannelsBytes(), '[]'.codeUnits);
    expect(adapter.calls, 3);
  });

  test('reports the third connection error', () async {
    adapter.failures = 3;
    await expectLater(
      source().getCountriesJson(),
      throwsA(isA<ApiException>()),
    );
    expect(adapter.calls, 3);
  });

  test('does not retry HTTP 404', () async {
    adapter.status = 404;
    await expectLater(
      source().getStreamsBytes(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
    expect(adapter.calls, 1);
  });

  test('does not retry a failure that used up the budget', () async {
    adapter
      ..failures = 1
      ..delay = const Duration(milliseconds: 3);
    await expectLater(
      source(budget: const Duration(milliseconds: 1)).getCategoriesJson(),
      throwsA(isA<ApiException>()),
    );
    expect(adapter.calls, 1);
  });
}
