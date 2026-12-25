import 'dart:async';
import 'dart:io';

import 'package:better_player/better_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the native player: records what the app asks of it and lets
/// a test fail or stall a source.
class FakeBetterPlayerPlatform extends BetterPlayerPlatform {
  final Map<int, double> volumes = {};
  /// Whether each player was last asked to mix with other audio.
  final Map<int, bool> mixing = {};

  /// Players started while they would still take the audio focus.
  final Set<int> playedBeforeMixing = {};

  /// How many players had been disposed when each one was created.
  final List<int> disposeCountAtCreate = [];

  /// The video height last asked of each player; 0 lifts the limit.
  final Map<int, int?> trackHeightByTexture = {};
  final Map<int, StreamController<VideoEvent>> _controllers = {};
  final List<DataSource> dataSources = [];
  final Set<String> failingSetupUris = {};
  final Set<String> syncFailingSetupUris = {};
  final Map<String, Completer<void>> pendingSetupCompleters = {};
  final Map<int, int> disposeCountsByTexture = {};
  final List<int> pausedTextureIds = [];
  int _nextTextureId = 1;

  int createCount = 0;
  int playCount = 0;
  int pauseCount = 0;
  int disposeCount = 0;

  @override
  Future<int?> create({BufferingConfiguration? bufferingConfiguration}) async {
    disposeCountAtCreate.add(disposeCount);
    createCount++;
    final id = _nextTextureId++;
    _controllers[id] = StreamController<VideoEvent>.broadcast();
    return id;
  }

  @override
  Future<void> setDataSource(int? textureId, DataSource dataSource) async {
    dataSources.add(dataSource);
    final uri = dataSource.uri;
    if (uri != null) {
      final pending = pendingSetupCompleters.remove(uri);
      if (pending != null) {
        await pending.future;
      }
      if (syncFailingSetupUris.contains(uri)) {
        if (textureId != null) {
          emitError(
            textureId,
            PlatformException(
              code: 'ERR',
              message: 'sync setup failed for $uri',
            ),
          );
        }
        return;
      }
      if (failingSetupUris.contains(uri)) {
        scheduleMicrotask(() {
          if (textureId != null) {
            emitError(
              textureId,
              PlatformException(code: 'ERR', message: 'setup failed for $uri'),
            );
          }
        });
      }
    }
  }

  @override
  Stream<VideoEvent> videoEventsFor(int? textureId) =>
      _controllers[textureId]?.stream ?? const Stream.empty();

  void emitInitialized(
    int textureId, {
    Duration duration = const Duration(seconds: 10),
    Size size = const Size(1280, 720),
  }) {
    _controllers[textureId]?.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        key: null,
        duration: duration,
        size: size,
      ),
    );
  }

  void emitBuffering(int textureId, {required bool started}) {
    _controllers[textureId]?.add(
      VideoEvent(
        eventType: started
            ? VideoEventType.bufferingStart
            : VideoEventType.bufferingEnd,
        key: null,
      ),
    );
  }

  /// The stream reached its end.
  void emitCompleted(int textureId) {
    _controllers[textureId]?.add(
      const VideoEvent(eventType: VideoEventType.completed, key: null),
    );
  }

  void emitError(int textureId, Object error) {
    _controllers[textureId]?.addError(error);
  }

  @override
  Future<void> setLooping(int? textureId, bool looping) async {}

  @override
  Future<void> play(int? textureId) async {
    if (textureId != null && mixing[textureId] != true) {
      playedBeforeMixing.add(textureId);
    }
    playCount++;
  }

  @override
  Future<void> pause(int? textureId) async {
    pauseCount++;
    if (textureId != null) {
      pausedTextureIds.add(textureId);
    }
  }

  @override
  Future<void> setVolume(int? textureId, double volume) async {
    if (textureId != null) volumes[textureId] = volume;
  }

  @override
  Future<void> setSpeed(int? textureId, double speed) async {}

  @override
  Future<void> seekTo(int? textureId, Duration? position) async {}

  @override
  Future<Duration> getPosition(int? textureId) async => Duration.zero;

  @override
  Future<DateTime?> getAbsolutePosition(int? textureId) async => null;

  @override
  Future<void> setTrackParameters(
    int? textureId,
    int? width,
    int? height,
    int? bitrate,
  ) async {
    if (textureId != null) trackHeightByTexture[textureId] = height;
  }

  @override
  Future<void> setAudioTrack(int? textureId, String? name, int? index) async {}

  @override
  Future<void> setTextTrack(int? textureId, String? name, int? index) async {}

  @override
  Future<void> setMixWithOthers(int? textureId, bool mixWithOthers) async {
    if (textureId != null) mixing[textureId] = mixWithOthers;
  }

  @override
  Future<bool?> isPictureInPictureSupported(int? textureId) async => false;

  @override
  Future<void> dispose(int? textureId) async {
    disposeCount++;
    if (textureId != null) {
      disposeCountsByTexture[textureId] =
          (disposeCountsByTexture[textureId] ?? 0) + 1;
    }
    await _controllers.remove(textureId)?.close();
  }

  @override
  Widget buildView(int? textureId) => const SizedBox();
}

FakeBetterPlayerPlatform registerFakePlayer() {
  final previous = BetterPlayerPlatform.instance;
  final fake = FakeBetterPlayerPlatform();
  BetterPlayerPlatform.instance = fake;
  addTearDown(() => BetterPlayerPlatform.instance = previous);
  return fake;
}

/// Serves an HLS master playlist offering 1080p, 720p and 360p until the test
/// ends, and returns its URL.
Future<String> serveHlsMaster(WidgetTester tester) async {
  // The test binding answers every request with an error otherwise.
  final overrides = HttpOverrides.current;
  HttpOverrides.global = null;
  addTearDown(() => HttpOverrides.global = overrides);
  final server = (await tester.runAsync(
    () => HttpServer.bind('127.0.0.1', 0),
  ))!;
  addTearDown(() => server.close(force: true));
  await tester.runAsync(() async {
    server.listen((request) {
      request.response
        ..write(
          '#EXTM3U\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080\n'
          'high.m3u8\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720\n'
          'middle.m3u8\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360\n'
          'low.m3u8\n',
        )
        ..close().ignore();
    });
  });
  return 'http://127.0.0.1:${server.port}/master.m3u8';
}

/// Lets the player finish fetching a playlist served by [serveHlsMaster].
Future<void> waitForHlsPlaylist(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

/// Removes the player and lets the HTTP client's idle timer run out, which a
/// test may not leave pending.
Future<void> closeHlsPlayer(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 20));
}
