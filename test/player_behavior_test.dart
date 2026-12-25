import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/home/player.dart';
import 'fake_player_platform.dart';
import 'helpers.dart';

Future<void> _flushPlayerEngine(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  await tester.pump();
}

Future<void> _pushPlayer(
  WidgetTester tester, {
  required String title,
  required List<StreamEntity> streams,
  Map<String, Object> prefsValues = const {},
  SharedPreferences? preferences,
}) async {
  final prefs = preferences ?? await mockPreferences(prefsValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                unawaited(
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => Player(title: title, streams: streams),
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

const List<StreamEntity> _twoStreams = [
  StreamEntity(url: 'https://example.com/primary.mp4', title: 'Primary'),
  StreamEntity(
    url: 'https://example.com/backup.mp4',
    title: 'Backup',
    userAgent: 'TiweeAgent/1.0',
    referrer: 'https://ref.example.com',
  ),
];

const List<StreamEntity> _threeStreams = [
  StreamEntity(url: 'https://example.com/primary.mp4', title: 'Primary'),
  StreamEntity(
    url: 'https://example.com/backup.mp4',
    title: 'Backup',
    userAgent: 'TiweeAgent/1.0',
    referrer: 'https://ref.example.com',
  ),
  StreamEntity(url: 'https://example.com/fallback.mp4', title: 'Fallback'),
];

void main() {
  testWidgets(
    'three duplicate exception events for source 0 call setDataSource for source 1 once, pass headers, and dispose old controller once',
    (tester) async {
      final fake = registerFakePlayer();
      final source1Setup = Completer<void>();
      fake.pendingSetupCompleters['https://example.com/backup.mp4'] =
          source1Setup;
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);

      expect(fake.createCount, 1);
      expect(fake.dataSources, hasLength(1));
      expect(fake.dataSources[0].uri, 'https://example.com/primary.mp4');

      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      final controller0 =
          tester.widget<BetterPlayer>(find.byType(BetterPlayer)).controller
            ..postEvent(PlayerEvent(PlayerEventType.exception))
            ..postEvent(PlayerEvent(PlayerEventType.exception))
            ..postEvent(PlayerEvent(PlayerEventType.exception));
      await _flushPlayerEngine(tester);

      expect(fake.createCount, 2);
      expect(fake.dataSources, hasLength(2));
      expect(fake.dataSources[1].uri, 'https://example.com/backup.mp4');
      expect(fake.dataSources[1].headers, {
        'User-Agent': 'TiweeAgent/1.0',
        'Referer': 'https://ref.example.com',
      });
      expect(fake.disposeCount, 1);
      expect(fake.disposeCountsByTexture, {1: 1});

      final controller1 = tester
          .widget<BetterPlayer>(find.byType(BetterPlayer))
          .controller;
      expect(controller1, isNot(same(controller0)));

      source1Setup.complete();
      await tester.pump();
      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      expect(fake.dataSources, hasLength(2));
      expect(
        find.text('All 2 sources for this channel are offline.'),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);
      expect(fake.disposeCount, fake.createCount);
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1});
    },
  );

  testWidgets(
    'advances to source 1 when source 0 emits a synchronous exception event during setup',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final fake = registerFakePlayer();
        const streams = [
          StreamEntity(url: 'rtsp://example.com/primary', title: 'Primary'),
          StreamEntity(
            url: 'https://example.com/backup.mp4',
            title: 'Backup',
            userAgent: 'TiweeAgent/1.0',
          ),
        ];

        await _pushPlayer(tester, title: 'News HD', streams: streams);
        await _flushPlayerEngine(tester);

        expect(fake.createCount, 1);
        expect(fake.dataSources, hasLength(1));
        expect(fake.dataSources[0].uri, 'https://example.com/backup.mp4');
        expect(fake.dataSources[0].headers, {'User-Agent': 'TiweeAgent/1.0'});

        fake.emitInitialized(1);
        await _flushPlayerEngine(tester);

        await tester.pumpWidget(const SizedBox.shrink());
        await _flushPlayerEngine(tester);
        expect(fake.disposeCount, fake.createCount);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'advances to source 1 when fake emits synchronous error during source 0 setup',
    (tester) async {
      final fake = registerFakePlayer()
        ..syncFailingSetupUris.add('https://example.com/primary.mp4');
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
      await _flushPlayerEngine(tester);

      expect(fake.createCount, 2);
      expect(fake.dataSources, hasLength(2));
      expect(fake.dataSources[0].uri, 'https://example.com/primary.mp4');
      expect(fake.dataSources[1].uri, 'https://example.com/backup.mp4');
      expect(fake.disposeCountsByTexture, {1: 1});

      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);
      expect(fake.disposeCount, fake.createCount);
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1});
    },
  );

  testWidgets(
    'advances to source 2 without further input when source 1 fails during setup',
    (tester) async {
      final fake = registerFakePlayer()
        ..failingSetupUris.add('https://example.com/backup.mp4');
      await _pushPlayer(tester, title: 'News HD', streams: _threeStreams);

      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fail source 0 -> starts setup for source 1, whose initialization fails.
      fake.emitError(1, PlatformException(code: 'ERR', message: 's0 offline'));
      await _flushPlayerEngine(tester);

      expect(fake.createCount, 3);
      expect(fake.dataSources, hasLength(3));
      expect(fake.dataSources[1].uri, 'https://example.com/backup.mp4');
      expect(fake.dataSources[2].uri, 'https://example.com/fallback.mp4');
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1});

      fake.emitInitialized(3);
      await _flushPlayerEngine(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);
      expect(fake.disposeCount, fake.createCount);
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1, 3: 1});
    },
  );

  testWidgets(
    'shows offline message when last source fails and makes no further setDataSource calls',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);

      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fail source 0 -> advances to source 1.
      fake.emitError(1, PlatformException(code: 'ERR', message: 's0 offline'));
      await _flushPlayerEngine(tester);
      expect(fake.dataSources, hasLength(2));

      // Initialize source 1, then fail it -> exhausts all sources.
      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);
      fake.emitError(2, PlatformException(code: 'ERR', message: 's1 offline'));
      await _flushPlayerEngine(tester);

      expect(
        find.text('All 2 sources for this channel are offline.'),
        findsOneWidget,
      );
      expect(fake.dataSources, hasLength(2));

      // Further error events do not trigger additional setDataSource calls.
      fake.emitError(2, PlatformException(code: 'ERR', message: 'extra'));
      await _flushPlayerEngine(tester);
      expect(fake.dataSources, hasLength(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);
      expect(fake.disposeCount, fake.createCount);
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1});
    },
  );

  testWidgets(
    'error builder output of failed source 0 is absent after falling through to working source 1',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);

      final controller0 = tester
          .widget<BetterPlayer>(find.byType(BetterPlayer))
          .controller;
      var sawEngineError = false;
      controller0.addVideoListener(() {
        if (controller0.videoPlayerValue?.hasError == true) {
          sawEngineError = true;
        }
      });
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fail source 0 via the engine error path (sets errorDescription on
      // controller0's engine value and emits an exception event).
      fake.emitError(
        1,
        PlatformException(code: 'ERR', message: 'Source 0 dead URL'),
      );
      await _flushPlayerEngine(tester);
      expect(sawEngineError, isTrue);

      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      final controller1 = tester
          .widget<BetterPlayer>(find.byType(BetterPlayer))
          .controller;
      expect(controller1, isNot(same(controller0)));
      expect(controller1.isInitialized, isTrue);
      expect(controller1.videoPlayerValue?.hasError, isFalse);
      expect(find.byIcon(Icons.tv_off), findsNothing);
      expect(find.textContaining('Source 0 dead URL'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);
      expect(fake.disposeCount, fake.createCount);
    },
  );

  testWidgets(
    'popping player disposes every created controller once and restores all preferred orientations',
    (tester) async {
      final fake = registerFakePlayer();
      final orientationCalls = <List<String>>[];

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            final args = call.arguments as List<dynamic>;
            orientationCalls.add(args.cast<String>());
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fall through to source 1 so both an earlier controller and a live one exist.
      fake.emitError(1, PlatformException(code: 'ERR', message: 's0 offline'));
      await _flushPlayerEngine(tester);
      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await _flushPlayerEngine(tester);

      expect(find.byType(Player), findsNothing);
      expect(fake.createCount, 2);
      expect(fake.disposeCount, fake.createCount);
      expect(fake.disposeCountsByTexture, {1: 1, 2: 1});
      expect(
        orientationCalls,
        contains(
          equals(DeviceOrientation.values.map((o) => o.toString()).toList()),
        ),
      );
    },
  );

  testWidgets(
    'sleepTimerExpiredProvider bump pauses the current controller and pops the player route',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);

      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fall through to source 1 so the current controller is texture 2.
      fake.emitError(1, PlatformException(code: 'ERR', message: 's0 offline'));
      await _flushPlayerEngine(tester);
      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Player)),
      );
      final pausesBefore = fake.pausedTextureIds.where((id) => id == 2).length;

      container.read(sleepTimerExpiredProvider.notifier).bump();
      await tester.pump();

      expect(
        fake.pausedTextureIds.where((id) => id == 2).length,
        pausesBefore + 1,
      );

      await tester.pumpAndSettle();
      await _flushPlayerEngine(tester);

      expect(find.byType(Player), findsNothing);
      expect(find.text('Sleep timer ended playback'), findsOneWidget);
      expect(fake.disposeCount, fake.createCount);
    },
  );

  testWidgets(
    'disables player logging and does not leak stream URL secrets to debugPrint or print',
    (tester) async {
      const secretUrl0 =
          'http://user:SECRETPASS@host/get/SECRETPASS/stream.m3u8';
      const secretUrl1 =
          'http://user:SECRETPASS@backup.host/get/SECRETPASS/stream.m3u8';
      const secretStreams = [
        StreamEntity(url: secretUrl0, title: 'Primary'),
        StreamEntity(url: secretUrl1, title: 'Backup'),
      ];

      final fake = registerFakePlayer();
      final capturedLogs = <String>[];
      final previousDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          capturedLogs.add(message);
        }
      };

      try {
        await runZoned(
          () async {
            await _pushPlayer(
              tester,
              title: 'Secret Channel',
              streams: secretStreams,
            );

            final controller0 = tester
                .widget<BetterPlayer>(find.byType(BetterPlayer))
                .controller;
            expect(
              controller0
                  .betterPlayerConfiguration
                  .playerLogConfiguration
                  .logLevel,
              PlayerLogLevel.none,
            );

            fake.emitInitialized(1);
            await _flushPlayerEngine(tester);

            fake.emitError(
              1,
              PlatformException(
                code: 'ERR',
                message: 'Playback failed for $secretUrl0',
              ),
            );
            await _flushPlayerEngine(tester);

            expect(fake.createCount, 2);
            expect(fake.dataSources, hasLength(2));
            expect(fake.dataSources[1].uri, secretUrl1);

            final controller1 = tester
                .widget<BetterPlayer>(find.byType(BetterPlayer))
                .controller;
            expect(
              controller1
                  .betterPlayerConfiguration
                  .playerLogConfiguration
                  .logLevel,
              PlayerLogLevel.none,
            );

            fake.emitInitialized(2);
            await _flushPlayerEngine(tester);

            await tester.pumpWidget(const SizedBox.shrink());
            await _flushPlayerEngine(tester);
            expect(fake.disposeCount, fake.createCount);
          },
          zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) {
              capturedLogs.add(line);
            },
          ),
        );
      } finally {
        debugPrint = previousDebugPrint;
      }

      expect(
        capturedLogs,
        contains('Tiwee: source failed, trying 2/2 for Secret Channel'),
      );
      for (final line in capturedLogs) {
        expect(line, isNot(contains('SECRETPASS')));
        expect(line, isNot(contains('user:')));
      }
    },
  );

  testWidgets('the picture reaches the screen edges beside a notch', (
    tester,
  ) async {
    registerFakePlayer();
    setViewSize(tester, const Size(812, 375));
    tester.view.padding = const FakeViewPadding(
      left: 62,
      right: 62,
      bottom: 21,
    );
    await _pushPlayer(tester, title: 'Live News', streams: _twoStreams);
    await tester.pump(const Duration(seconds: 1));

    expect(
      tester.getRect(find.byKey(const Key('player-tap-surface'))),
      const Rect.fromLTRB(0, 0, 812, 375),
    );
    expect(
      tester.getRect(find.byKey(const Key('player-bar'))),
      const Rect.fromLTRB(62, 286, 750, 354),
    );
  });

  testWidgets('controls show title and Live, and play/pause button works', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'Live News', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);
    final base = fake.pauseCount;

    expect(find.text('Live News'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-play-pause')));
    await tester.pump();
    expect(fake.pauseCount, base + 1);
  });

  testWidgets(
    'sources sheet allows picking source 2 and creates second data source with second url',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Multi Source', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(find.text('Source 1 of 2'), findsAtLeast(1));
      await tester.tap(find.text('Source 2'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(fake.createCount, 2);
      expect(fake.dataSources[1].uri, 'https://example.com/backup.mp4');
    },
  );

  testWidgets('controls fade out after 4 seconds and reappear on tap', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'Fade Test', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    final opacityFinder = find.byType(AnimatedOpacity);
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

    await tester.pump(const Duration(seconds: 4));
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);
  });

  testWidgets(
    'initial auto-hide hides controls after 4 seconds without interaction',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'AutoHide Test', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      final opacityFinder = find.byType(AnimatedOpacity);
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

      await tester.pump(const Duration(seconds: 4));
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);
    },
  );

  testWidgets('single tap on hidden video reveals controls and stays visible', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'Reveal Test', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    await tester.pump(const Duration(seconds: 4));
    final opacityFinder = find.byType(AnimatedOpacity);
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);
  });

  testWidgets(
    'remote sequence: arrowDown when hidden reveals controls, pauseCount unchanged, then enter pauses',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Remote Seq', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);
      final base = fake.pauseCount;

      await tester.pump(const Duration(seconds: 4));
      final opacityFinder = find.byType(AnimatedOpacity);
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);
      expect(fake.pauseCount, base + 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);
      expect(fake.pauseCount, base + 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(fake.pauseCount, base + 1);
    },
  );

  testWidgets(
    'after switchSource to source 2, error emitted by fake platform on texture 1 does not skip or exhaust',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Switch Err', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Source 2'));
      await tester.pump(const Duration(milliseconds: 400));

      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      // Emit error on old texture 1
      fake.emitError(1, PlatformException(code: 'ERR', message: 'stale'));
      await _flushPlayerEngine(tester);

      expect(fake.createCount, 2);
      expect(
        find.text('All 2 sources for this channel are offline.'),
        findsNothing,
      );
    },
  );

  testWidgets('hide timer does not hide while source sheet is open', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'Sheet Timer', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    await tester.tap(find.byKey(const Key('player-sources')));
    await tester.pumpAndSettle();

    final opacityFinder = find.byType(AnimatedOpacity);
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

    await tester.pump(const Duration(seconds: 6));
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);
  });

  testWidgets(
    'remote with select: play button has focus on entry, select pauses; after auto-hide, one select reveals, next selects',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Select Test', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);
      final base = fake.pauseCount;

      expect(fake.pauseCount, base + 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(fake.pauseCount, base + 1);

      // Paused: the controls deliberately stay up. Resume, then they auto-hide.
      final plays = fake.playCount;
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(fake.playCount, plays + 1);

      await tester.pump(const Duration(seconds: 4));
      final opacityFinder = find.byType(AnimatedOpacity);
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);
      expect(fake.pauseCount, base + 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(fake.pauseCount, base + 2);
    },
  );

  testWidgets(
    'manual failover: switch to source of 3-stream channel, make it fail, advances to source 3',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Manual Fail', streams: _threeStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Source 2'));
      await tester.pump(const Duration(milliseconds: 400));

      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);

      // Fail source 1 (texture 2)
      fake.emitError(2, PlatformException(code: 'ERR', message: 'failed'));
      await _flushPlayerEngine(tester);

      expect(fake.createCount, 3);
      expect(fake.dataSources[2].uri, 'https://example.com/fallback.mp4');
    },
  );

  testWidgets(
    'exhaustion while sheet open: open sheet on 2 streams, fail both, pick Source 1 in sheet restarts playback',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Exhaust Sheet', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      fake.emitError(1, PlatformException(code: 'ERR', message: 's0 fail'));
      await _flushPlayerEngine(tester);
      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);
      fake.emitError(2, PlatformException(code: 'ERR', message: 's1 fail'));
      await _flushPlayerEngine(tester);

      expect(
        find.text('All 2 sources for this channel are offline.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Source 1'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        find.text('All 2 sources for this channel are offline.'),
        findsNothing,
      );
      expect(fake.createCount, 3);
      expect(fake.dataSources[2].uri, 'https://example.com/primary.mp4');
    },
  );

  testWidgets(
    'single stream channel whose source failed shows controls and sources button; picking Source 1 retries',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(
        tester,
        title: 'Single Stream',
        streams: [_twoStreams[0]],
      );
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      fake.emitError(1, PlatformException(code: 'ERR', message: 'offline'));
      await _flushPlayerEngine(tester);

      expect(
        find.text('The only source for this channel is offline.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('player-sources')), findsOneWidget);

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Source 1'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        find.text('The only source for this channel is offline.'),
        findsNothing,
      );
      expect(fake.createCount, 2);
    },
  );

  testWidgets(
    'the tap surface is a sibling above the video, never its parent',
    (tester) async {
      final fake = registerFakePlayer();
      await _pushPlayer(tester, title: 'Platform View', streams: _twoStreams);
      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // On iOS the video is a native platform view that claims every touch
      // inside a GestureDetector wrapping it, so a wrapping detector never saw
      // the tap and the hidden controls could not be revealed on a device.
      expect(find.byKey(const Key('player-tap-surface')), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(BetterPlayer),
          matching: find.byKey(const Key('player-tap-surface')),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('the sleep timer closes the player also with a sheet open', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.byType(Player)),
        builder: (_) => const Text('A sheet'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('A sheet'), findsOneWidget);

    ProviderScope.containerOf(
      tester.element(find.byType(Player)),
    ).read(sleepTimerExpiredProvider.notifier).bump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('A sheet'), findsNothing);
    expect(find.byType(Player), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('keeps the screen on until the player is closed', (tester) async {
    registerFakePlayer();
    final wakelock = recordWakelock(tester);
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    expect(wakelock, [true]);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(Player), findsNothing);
    expect(wakelock, [true, false]);
  });

  testWidgets('a live stream that ends is opened again', (tester) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    fake.emitCompleted(1);
    await _flushPlayerEngine(tester);

    expect(fake.dataSources.map((source) => source.uri), [
      _twoStreams[0].url,
      _twoStreams[0].url,
    ]);
    expect(fake.disposeCountsByTexture, {1: 1});
  });

  testWidgets('a stream that ends again at once gives way to the next source', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    for (var player = 1; player <= 2; player++) {
      fake.emitInitialized(player);
      await _flushPlayerEngine(tester);
      fake.emitCompleted(player);
      await _flushPlayerEngine(tester);
    }

    expect(fake.dataSources, hasLength(3));
    expect(fake.dataSources.last.uri, _twoStreams[1].url);
  });

  testWidgets('a stream that played for a while may be opened again each time '
      'it ends', (tester) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    for (var player = 1; player <= 3; player++) {
      fake.emitInitialized(player);
      await _flushPlayerEngine(tester);
      await tester.pump(const Duration(seconds: 31));
      fake.emitCompleted(player);
      await _flushPlayerEngine(tester);
    }

    expect(fake.dataSources, hasLength(4));
    expect(fake.dataSources.last.uri, _twoStreams[0].url);
  });

  testWidgets('a stream that fails and then ends stays offline', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: [_twoStreams[0]]);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    fake
      ..emitError(1, PlatformException(code: 'ERR', message: 'offline'))
      ..emitCompleted(1);
    await _flushPlayerEngine(tester);

    expect(
      find.text('The only source for this channel is offline.'),
      findsOneWidget,
    );
    expect(fake.createCount, 1);
  });

  testWidgets('a muted channel stays muted on the next source', (tester) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);
    await tester.tap(find.byKey(const Key('player-mute')));
    await tester.pump();

    fake.emitError(1, PlatformException(code: 'ERR', message: 'offline'));
    await _flushPlayerEngine(tester);
    fake.emitInitialized(2);
    await _flushPlayerEngine(tester);

    expect(fake.volumes[2], 0);
    expect(find.byTooltip('Unmute'), findsOneWidget);
  });

  testWidgets('the main button retries a channel whose sources all failed', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    for (var player = 1; player <= 2; player++) {
      fake.emitError(
        player,
        PlatformException(code: 'ERR', message: 'offline'),
      );
      await _flushPlayerEngine(tester);
    }
    const offline = 'All 2 sources for this channel are offline.';
    expect(find.text(offline), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byTooltip('Retry'), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-play-pause')));
    await _flushPlayerEngine(tester);

    expect(find.text(offline), findsNothing);
    expect(fake.dataSources, hasLength(3));
    expect(fake.dataSources.last.uri, _twoStreams[0].url);

    // Every source gets another chance, not only the first.
    fake.emitError(3, PlatformException(code: 'ERR', message: 'offline'));
    await _flushPlayerEngine(tester);
    expect(fake.dataSources.last.uri, _twoStreams[1].url);
  });

  group('full screen button', () {
    const immersive = 'SystemUiMode.immersiveSticky';
    const landscape = [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ];
    final allOrientations = [
      for (final orientation in DeviceOrientation.values) '$orientation',
    ];

    Object? lastArguments(List<MethodCall> calls, String method) =>
        calls.lastWhere((call) => call.method == method).arguments;

    void expectRestored(List<MethodCall> calls) {
      expect(
        lastArguments(calls, 'SystemChrome.setEnabledSystemUIOverlays'),
        ['SystemUiOverlay.top', 'SystemUiOverlay.bottom'],
      );
      expect(
        lastArguments(calls, 'SystemChrome.setPreferredOrientations'),
        allOrientations,
      );
    }

    testWidgets('hides the system bars and turns to landscape, and back', (
      tester,
    ) async {
      registerFakePlayer();
      final calls = recordPlatformCalls(tester);
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);

      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();
      expect(
        lastArguments(calls, 'SystemChrome.setEnabledSystemUIMode'),
        immersive,
      );
      expect(
        lastArguments(calls, 'SystemChrome.setPreferredOrientations'),
        landscape,
      );

      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pump();
      expectRestored(calls);
      expect(find.byTooltip('Full screen'), findsOneWidget);
    });

    List<Object?> orientationRequests(List<MethodCall> calls) => [
      for (final call in calls)
        if (call.method == 'SystemChrome.setPreferredOrientations')
          call.arguments,
    ];

    // iOS keeps the screen in landscape until the phone is moved.
    testWidgets('turns an iPhone held upright back to portrait', (
      tester,
    ) async {
      registerFakePlayer();
      setViewSize(tester, const Size(402, 874));
      final calls = recordPlatformCalls(tester);
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();

      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(orientationRequests(calls), [
        landscape,
        // iOS refuses portrait while only landscape is allowed.
        allOrientations,
        ['DeviceOrientation.portraitUp'],
        allOrientations,
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('leaves an iPhone that was already in landscape there', (
      tester,
    ) async {
      registerFakePlayer();
      setViewSize(tester, const Size(874, 402));
      final calls = recordPlatformCalls(tester);
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();

      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pump();

      expect(orientationRequests(calls), [landscape, allOrientations]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('leaving the player brings the system bars back', (
      tester,
    ) async {
      registerFakePlayer();
      final calls = recordPlatformCalls(tester);
      await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pump();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(Player), findsNothing);
      expectRestored(calls);
    });
  });

  testWidgets('gives a plain live stream a length', (tester) async {
    final fake = registerFakePlayer();
    await _pushPlayer(
      tester,
      title: 'News HD',
      streams: const [
        StreamEntity(url: 'https://a.example/1.ts', title: 'A'),
      ],
    );
    expect(fake.dataSources.last.overriddenDuration, isNotNull);
  });

  testWidgets('takes the audio for itself, also after Multi-Screen mixed it', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _pushPlayer(tester, title: 'News HD', streams: _twoStreams);
    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    expect(fake.mixing[1], isFalse);
  });

  testWidgets('the saved quality cap holds on an HLS stream with several '
      'qualities', (tester) async {
    final fake = registerFakePlayer();
    final url = await serveHlsMaster(tester);
    await _pushPlayer(
      tester,
      title: 'HLS',
      streams: [StreamEntity(url: url, title: 'x')],
      prefsValues: const {'player_max_height': 720},
    );
    await waitForHlsPlaylist(tester);

    fake.emitInitialized(1);
    await _flushPlayerEngine(tester);

    expect(fake.trackHeightByTexture[1], 720);
    await closeHlsPlayer(tester);
  });

  testWidgets(
    'quality control tests: preference caps initial source, failover order, quality sheet selection, and source quality subtitles',
    (tester) async {
      final prefs = await mockPreferences({'player_max_height': 600});
      final qualityStreams = [
        const StreamEntity(
          url: 'https://example.com/1080p.mp4',
          title: 'HD',
          quality: '1080p',
        ),
        const StreamEntity(
          url: 'https://example.com/720p.mp4',
          title: 'HD2',
          quality: '720p',
        ),
        const StreamEntity(
          url: 'https://example.com/480p.mp4',
          title: 'SD',
          quality: '480p',
        ),
      ];

      final fake = registerFakePlayer();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    unawaited(
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => Player(
                            title: 'Quality Test',
                            streams: qualityStreams,
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // (a) First data source created is the 480p url (index 2)
      expect(fake.createCount, 1);
      expect(fake.dataSources[0].uri, 'https://example.com/480p.mp4');

      fake.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // Fail 480p -> next is 1080p (index 0), then 720p (index 1) according to order [2, 0, 1]
      fake.emitError(1, PlatformException(code: 'ERR', message: '480p down'));
      await _flushPlayerEngine(tester);
      expect(fake.createCount, 2);
      expect(fake.dataSources[1].uri, 'https://example.com/1080p.mp4');

      fake.emitInitialized(2);
      await _flushPlayerEngine(tester);
      fake.emitError(2, PlatformException(code: 'ERR', message: '1080p down'));
      await _flushPlayerEngine(tester);
      expect(fake.createCount, 3);
      expect(fake.dataSources[2].uri, 'https://example.com/720p.mp4');

      // (b) With no pref (or pref 0), first data source is 1080p
      await prefs.setInt('player_max_height', 0);
      // Push another player without pref or with pref 0
      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayerEngine(tester);

      final fake2 = registerFakePlayer();
      await _pushPlayer(
        tester,
        title: 'No Pref',
        streams: qualityStreams,
        preferences: prefs,
      );
      expect(fake2.createCount, 1);
      expect(fake2.dataSources[0].uri, 'https://example.com/1080p.mp4');

      fake2.emitInitialized(1);
      await _flushPlayerEngine(tester);

      // (c) Open gear sheet, tap '480p', checks preference and switch
      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(find.text('480p'), findsWidgets);
      await tester.tap(find.text('480p').first);
      await tester.pump(const Duration(milliseconds: 400));

      expect(prefs.getInt('player_max_height'), 480);
      expect(fake2.createCount, 2);
      expect(fake2.dataSources[1].uri, 'https://example.com/480p.mp4');

      // Tap 'Auto', stores 0
      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pump(const Duration(milliseconds: 400));
      // The sheet scrolled to the focused 480p row; bring 'Auto' back in view.
      await tester.ensureVisible(find.text('Auto'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Auto'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(prefs.getInt('player_max_height'), 0);

      // (d) Sheet shows 'Quality' and source tiles show their quality subtitles
      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Quality'), findsOneWidget);
      expect(find.text('1080p'), findsWidgets);
      expect(find.text('720p'), findsWidgets);
      expect(find.text('480p'), findsWidgets);
    },
  );
}
