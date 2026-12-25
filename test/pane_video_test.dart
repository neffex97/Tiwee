import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/multi_screen/pane_video.dart';

import 'fake_player_platform.dart';
import 'helpers.dart';

const _a = StreamEntity(url: 'https://a.example/a.m3u8', title: 'a');
const _b = StreamEntity(url: 'https://b.example/b.m3u8', title: 'b');

ChannelEntity _channel(List<StreamEntity> streams) => ChannelEntity(
  id: 'c',
  name: 'Channel',
  altNames: const [],
  country: 'US',
  categories: const ['general'],
  isNsfw: false,
  streams: streams,
);

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  // A pane waits this long before it opens a stream.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

Future<void> _pumpPane(
  WidgetTester tester, {
  required ChannelEntity channel,
  bool audible = true,
  List<PaneStatus>? statuses,
}) async {
  final prefs = await mockPreferences();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: PaneVideo(
          channel: channel,
          audible: audible,
          onStatus: (status) => statuses?.add(status),
        ),
      ),
    ),
  );
  await _flush(tester);
}

void main() {
  test('paneQualityCap never exceeds 720', () {
    expect(paneQualityCap(0), 720);
    expect(paneQualityCap(1080), 720);
    expect(paneQualityCap(480), 480);
  });

  testWidgets('starts at the source that fits the cap', (tester) async {
    final fake = registerFakePlayer();
    await _pumpPane(
      tester,
      channel: _channel(const [
        StreamEntity(
          url: 'https://a/1080.m3u8',
          title: 'x',
          quality: '1080p',
        ),
        StreamEntity(url: 'https://a/720.m3u8', title: 'x', quality: '720p'),
        StreamEntity(url: 'https://a/480.m3u8', title: 'x', quality: '480p'),
      ]),
    );

    expect(fake.dataSources.single.uri, 'https://a/720.m3u8');
  });

  testWidgets('volume follows audible without a new player', (tester) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      audible: false,
      statuses: statuses,
    );
    fake.emitInitialized(1);
    await _flush(tester);

    expect(fake.volumes[1], 0);
    // Without mixing, Android pauses one pane when the other takes the audio.
    expect(fake.mixing, {1: true});
    expect(fake.playedBeforeMixing, isEmpty);
    expect(fake.playCount, greaterThan(0));
    expect(statuses, contains(PaneStatus.playing));

    await _pumpPane(tester, channel: _channel(const [_a]));
    expect(fake.volumes[1], 1);
    expect(fake.createCount, 1);
  });

  testWidgets('falls through the sources, then reports failed', (tester) async {
    final fake = registerFakePlayer()
      ..failingSetupUris.addAll([_a.url, _b.url]);
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a, _b]),
      statuses: statuses,
    );
    await _flush(tester);

    expect(fake.createCount, 2);
    expect(statuses.last, PaneStatus.failed);
    expect(find.byType(BetterPlayer), findsNothing);
  });

  testWidgets('a channel with no usable stream reports failed', (tester) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [StreamEntity(url: '', title: 'x')]),
      statuses: statuses,
    );

    expect(statuses, [PaneStatus.failed]);
    expect(fake.createCount, 0);
  });

  testWidgets('removed while loading: no error, player disposed', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final setup = Completer<void>();
    fake.pendingSetupCompleters[_a.url] = setup;
    await _pumpPane(tester, channel: _channel(const [_a]));

    await tester.pumpWidget(const SizedBox.shrink());
    setup.complete();
    await _flush(tester);

    expect(tester.takeException(), isNull);
    expect(fake.disposeCount, 1);
  });

  testWidgets('the quality cap holds on an HLS stream with several qualities', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final url = await serveHlsMaster(tester);
    await _pumpPane(
      tester,
      channel: _channel([StreamEntity(url: url, title: 'x')]),
    );
    await waitForHlsPlaylist(tester);

    fake.emitInitialized(1);
    await _flush(tester);

    expect(fake.trackHeightByTexture[1], 720);
    await closeHlsPlayer(tester);
  });

  testWidgets('ready while the app is inactive: plays on return', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      statuses: statuses,
    );
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _flush(tester);
    fake.emitInitialized(1);
    await _flush(tester);
    expect(statuses, isNot(contains(PaneStatus.playing)));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _flush(tester);

    expect(statuses.last, PaneStatus.playing);
  });

  testWidgets('a stall while playing is reported, and its end', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      statuses: statuses,
    );
    // Buffering before the first picture is still loading.
    fake
      ..emitBuffering(1, started: true)
      ..emitBuffering(1, started: false);
    await _flush(tester);
    expect(statuses, isEmpty);

    fake.emitInitialized(1);
    await _flush(tester);
    fake.emitBuffering(1, started: true);
    await _flush(tester);
    expect(statuses.last, PaneStatus.buffering);

    fake.emitBuffering(1, started: false);
    await _flush(tester);
    expect(statuses.last, PaneStatus.playing);
  });

  testWidgets('a stream that had played is retried once before the next', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a, _b]),
      statuses: statuses,
    );
    fake.emitInitialized(1);
    await _flush(tester);

    fake.emitError(1, PlatformException(code: 'ERR'));
    await _flush(tester);
    expect(fake.dataSources.last.uri, _a.url);
    expect(statuses.last, PaneStatus.loading);

    fake.emitInitialized(2);
    await _flush(tester);
    fake.emitError(2, PlatformException(code: 'ERR'));
    await _flush(tester);

    expect(fake.dataSources.map((source) => source.uri), [
      _a.url,
      _a.url,
      _b.url,
    ]);
  });

  testWidgets('a stream that ran for a while earns another retry', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pumpPane(tester, channel: _channel(const [_a, _b]));
    fake.emitInitialized(1);
    await _flush(tester);
    fake.emitError(1, PlatformException(code: 'ERR'));
    await _flush(tester);
    fake.emitInitialized(2);
    await _flush(tester);

    await tester.pump(const Duration(seconds: 31));
    fake.emitError(2, PlatformException(code: 'ERR'));
    await _flush(tester);

    expect(fake.dataSources.last.uri, _a.url);
  });

  testWidgets('time spent stalled does not earn a retry', (tester) async {
    final fake = registerFakePlayer();
    await _pumpPane(tester, channel: _channel(const [_a, _b]));
    fake.emitInitialized(1);
    await _flush(tester);
    fake.emitError(1, PlatformException(code: 'ERR'));
    await _flush(tester);
    fake.emitInitialized(2);
    await _flush(tester);

    fake.emitBuffering(2, started: true);
    await _flush(tester);
    await tester.pump(const Duration(seconds: 31));
    fake.emitError(2, PlatformException(code: 'ERR'));
    await _flush(tester);

    expect(fake.dataSources.last.uri, _b.url);
  });

  testWidgets('a play command during a stall does not hide it', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      statuses: statuses,
    );
    fake.emitInitialized(1);
    await _flush(tester);
    fake.emitBuffering(1, started: true);
    await _flush(tester);

    tester
        .widget<BetterPlayer>(find.byType(BetterPlayer))
        .controller
        .postEvent(PlayerEvent(PlayerEventType.play));
    await _flush(tester);

    expect(statuses.last, PaneStatus.buffering);
  });

  testWidgets('a source restarted in the background waits for the app', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      statuses: statuses,
    );
    fake.emitInitialized(1);
    await _flush(tester);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _flush(tester);

    fake.emitError(1, PlatformException(code: 'ERR'));
    await _flush(tester);
    fake.emitInitialized(2);
    await _flush(tester);
    expect(statuses.last, PaneStatus.loading);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _flush(tester);
    expect(statuses.last, PaneStatus.playing);
  });

  testWidgets('a source that never starts gives way to the next', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a, _b]),
      statuses: statuses,
    );

    await tester.pump(const Duration(seconds: 61));
    await _flush(tester);
    expect(fake.dataSources.last.uri, _b.url);

    await tester.pump(const Duration(seconds: 61));
    await _flush(tester);
    expect(statuses.last, PaneStatus.failed);
  });

  testWidgets('a plain live stream gets a length, a playlist does not', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pumpPane(
      tester,
      channel: _channel(const [
        StreamEntity(url: 'https://a.example/1.ts', title: 'A'),
        _b,
      ]),
    );
    expect(fake.dataSources.last.overriddenDuration, isNotNull);

    fake.emitError(1, PlatformException(code: 'ERR'));
    await _flush(tester);
    expect(fake.dataSources.last.uri, _b.url);
    expect(fake.dataSources.last.overriddenDuration, isNull);
  });

  testWidgets('the old stream gets time to close before the next opens', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pumpPane(tester, channel: _channel(const [_a, _b]));

    fake.emitError(1, PlatformException(code: 'ERR'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(fake.disposeCountsByTexture[1], 1);
    expect(fake.dataSources, hasLength(1));

    await _flush(tester);
    expect(fake.dataSources, hasLength(2));
  });

  testWidgets('a pane removed before its stream opens never opens it', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final prefs = await mockPreferences();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: PaneVideo(
            channel: _channel(const [_a]),
            audible: true,
            onStatus: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _flush(tester);
    expect(fake.createCount, 0);
  });

  testWidgets('a stream that ends does not leave a frozen picture', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    final statuses = <PaneStatus>[];
    await _pumpPane(
      tester,
      channel: _channel(const [_a]),
      statuses: statuses,
    );
    fake.emitInitialized(1);
    await _flush(tester);
    fake.emitCompleted(1);
    await _flush(tester);
    expect(fake.createCount, 2);

    fake.emitInitialized(2);
    await _flush(tester);
    fake.emitCompleted(2);
    await _flush(tester);

    expect(statuses.last, PaneStatus.failed);
  });

  testWidgets('never logs the stream URL', (tester) async {
    const url = 'https://user:secret@h.example/a.m3u8';
    registerFakePlayer().failingSetupUris.add(url);
    final logged = <String>[];
    final previous = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      logged.add(message ?? '');
    };
    try {
      await _pumpPane(
        tester,
        channel: _channel(const [StreamEntity(url: url, title: 'x')]),
      );
      await _flush(tester);
    } finally {
      debugPrint = previous;
    }

    expect(logged.where((line) => line.contains('secret')), isEmpty);
  });
}
