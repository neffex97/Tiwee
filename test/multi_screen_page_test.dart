import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/home/player.dart';
import 'package:tiwee/presentation/screens/multi_screen/multi_screen_page.dart';
import 'package:tiwee/presentation/screens/multi_screen/pane_video.dart';

import 'fake_player_platform.dart';
import 'helpers.dart';

const _alphaUrl = 'https://a.example/alpha.m3u8';
const _bravoUrl = 'https://b.example/bravo.m3u8';

ChannelEntity _channel(String name, String url) => ChannelEntity(
  id: name,
  name: name,
  altNames: const [],
  country: 'US',
  categories: const ['general'],
  isNsfw: false,
  streams: [StreamEntity(url: url, title: name)],
);

const _limit =
    'This channel could not be played. Your provider may allow only one '
    'stream at a time.';

/// Lets routes, players and their futures move on. The panes show a spinner,
/// so pumpAndSettle would never return.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
}

Future<FakeBetterPlayerPlatform> _open(
  WidgetTester tester, {
  Size size = const Size(874, 402),
}) async {
  final fake = registerFakePlayer();
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const MultiScreenPage()),
        ),
        child: const Text('Open'),
      ),
    ),
    surfaceSize: size,
    channelRepository: FakeChannelRepository([
      _channel('Alpha', _alphaUrl),
      _channel('Bravo', _bravoUrl),
    ]),
    playlistRepository: FakePlaylistRepository(),
  );
  await tester.tap(find.text('Open'));
  await _settle(tester);
  return fake;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await _settle(tester);
}

Future<void> _choose(WidgetTester tester, int pane, String name) async {
  await _tapKey(tester, 'multi-pane-add-$pane');
  await _tapKey(tester, 'picker-channel-$name');
}

/// Both panes playing: Alpha is player 1, Bravo is player 2 and has the sound.
Future<FakeBetterPlayerPlatform> _openPlayingTwo(
  WidgetTester tester, {
  Size size = const Size(874, 402),
}) async {
  final fake = await _open(tester, size: size);
  await _choose(tester, 0, 'Alpha');
  fake.emitInitialized(1);
  await _settle(tester);
  await _choose(tester, 1, 'Bravo');
  fake.emitInitialized(2);
  await _settle(tester);
  return fake;
}

Future<void> _expireSleepTimer(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  container.read(sleepTimerExpiredProvider.notifier).bump();
  await _settle(tester);
  await _settle(tester);
}

void main() {
  testWidgets('starts with two empty panes showing Choose channel', (
    tester,
  ) async {
    final fake = await _open(tester);

    expect(find.text('Multi-Screen'), findsOneWidget);
    expect(find.text('Choose channel'), findsNWidgets(2));
    expect(fake.createCount, 0);
  });

  testWidgets('two channels both play, sound on the last chosen', (
    tester,
  ) async {
    final fake = await _openPlayingTwo(tester);

    expect(find.byType(PaneVideo), findsNWidgets(2));
    expect(fake.createCount, 2);
    expect(fake.disposeCount, 0);
    expect(fake.volumes, {1: 0.0, 2: 1.0});
  });

  testWidgets('tapping the other pane moves the sound', (tester) async {
    final fake = await _openPlayingTwo(tester);

    await _tapKey(tester, 'multi-pane-0');

    expect(fake.volumes, {1: 1.0, 2: 0.0});
    expect(fake.createCount, 2);
  });

  testWidgets('tapping the selected pane opens full screen with the panes '
      'stopped first, and they restart on Back', (tester) async {
    final fake = await _openPlayingTwo(tester);

    await _tapKey(tester, 'multi-pane-1');
    expect(find.byType(Player), findsOneWidget);
    expect(fake.createCount, 3);
    expect(fake.disposeCountAtCreate[2], 2);

    await tester.binding.handlePopRoute();
    await _settle(tester);
    await _settle(tester);

    expect(find.byType(Player), findsNothing);
    expect(fake.createCount, 5);
    // The full screen player was gone before the panes came back.
    expect(fake.disposeCountAtCreate.sublist(3), [3, 3]);
  });

  testWidgets('full screen waits for the panes to let go of their streams', (
    tester,
  ) async {
    final fake = await _openPlayingTwo(tester);

    await tester.tap(find.byKey(const Key('multi-pane-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(PaneVideo), findsNothing);
    expect(find.byType(Player), findsNothing);

    await _settle(tester);
    expect(find.byType(Player), findsOneWidget);
    expect(fake.createCount, 3);
  });

  testWidgets('Back during that wait does not open full screen', (
    tester,
  ) async {
    final fake = await _openPlayingTwo(tester);

    await tester.tap(find.byKey(const Key('multi-pane-1')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.binding.handlePopRoute();
    await _settle(tester);
    await _settle(tester);

    expect(find.byType(Player), findsNothing);
    expect(find.byType(MultiScreenPage), findsNothing);
    expect(fake.createCount, 2);
  });

  testWidgets('the screen stays on after coming back from full screen', (
    tester,
  ) async {
    final wakelock = recordWakelock(tester);
    await _openPlayingTwo(tester);
    await _tapKey(tester, 'multi-pane-1');

    await tester.binding.handlePopRoute();
    await _settle(tester);
    await _settle(tester);

    expect(find.byType(Player), findsNothing);
    expect(wakelock.last, isTrue);
  });

  testWidgets('chosen channels count as watched', (tester) async {
    await _openPlayingTwo(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MultiScreenPage)),
    );
    expect(container.read(recentChannelIdsProvider), ['Bravo', 'Alpha']);
  });

  testWidgets('swap replaces the channel', (tester) async {
    final fake = await _openPlayingTwo(tester);

    await _tapKey(tester, 'multi-pane-swap-0');
    await _tapKey(tester, 'picker-channel-Bravo');

    expect(fake.createCount, 3);
    expect(fake.disposeCount, 1);
    expect(fake.dataSources.last.uri, _bravoUrl);
    fake.emitInitialized(3);
    await _settle(tester);
    expect(fake.volumes[3], 1.0);
    expect(fake.volumes[2], 0.0);
  });

  testWidgets('close empties the pane and moves sound to the other', (
    tester,
  ) async {
    final fake = await _openPlayingTwo(tester);

    await _tapKey(tester, 'multi-pane-close-1');

    expect(find.text('Choose channel'), findsOneWidget);
    expect(fake.disposeCount, 1);
    expect(fake.volumes[1], 1.0);
  });

  testWidgets('a failed pane beside a playing one mentions the one-stream '
      'limit, and Retry tries again', (tester) async {
    final fake = await _open(tester);
    fake.failingSetupUris.add(_bravoUrl);
    await _choose(tester, 0, 'Alpha');
    fake.emitInitialized(1);
    await _settle(tester);
    await _choose(tester, 1, 'Bravo');

    expect(find.text(_limit), findsOneWidget);
    final created = fake.createCount;
    await _tapKey(tester, 'multi-pane-retry-1');
    expect(fake.createCount, created + 1);
  });

  testWidgets('a failed pane on its own does not mention the limit', (
    tester,
  ) async {
    final fake = await _open(tester);
    fake.failingSetupUris.add(_bravoUrl);
    await _choose(tester, 0, 'Bravo');

    expect(find.text('This channel could not be played.'), findsOneWidget);
  });

  testWidgets('when the chosen channel fails the sound goes back to the '
      'playing one', (tester) async {
    final fake = await _open(tester);
    fake.failingSetupUris.add(_bravoUrl);
    await _choose(tester, 0, 'Alpha');
    fake.emitInitialized(1);
    await _settle(tester);
    await _choose(tester, 1, 'Bravo');

    expect(find.text(_limit), findsOneWidget);
    expect(fake.volumes[1], 1.0);
  });

  testWidgets('the sound also moves when the other pane starts after the '
      'failure', (tester) async {
    final fake = await _open(tester);
    fake.failingSetupUris.add(_bravoUrl);
    await _choose(tester, 0, 'Alpha');
    await _choose(tester, 1, 'Bravo');

    fake.emitInitialized(1);
    await _settle(tester);

    expect(fake.volumes[1], 1.0);
  });

  testWidgets('a pane that stalls shows a spinner until it plays again', (
    tester,
  ) async {
    final fake = await _openPlayingTwo(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    fake.emitBuffering(1, started: true);
    await _settle(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    fake.emitBuffering(1, started: false);
    await _settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a pane that gets ready behind the picker waits for the page', (
    tester,
  ) async {
    final fake = await _open(tester);
    await _choose(tester, 0, 'Alpha');
    await _tapKey(tester, 'multi-pane-add-1');

    fake.emitInitialized(1);
    await _settle(tester);
    expect(fake.playCount, 0);

    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(fake.playCount, greaterThan(0));
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the sleep timer closes the page', (tester) async {
    final fake = await _openPlayingTwo(tester);

    await _expireSleepTimer(tester);

    expect(find.byType(MultiScreenPage), findsNothing);
    expect(find.text('Sleep timer ended playback'), findsOneWidget);
    expect(fake.disposeCount, 2);
  });

  testWidgets('the sleep timer expiring with the picker open ends on the '
      'page below', (tester) async {
    final fake = await _openPlayingTwo(tester);
    await _tapKey(tester, 'multi-pane-swap-0');

    await _expireSleepTimer(tester);

    expect(find.byType(MultiScreenPage), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(find.byKey(const Key('picker-search')), findsNothing);
    expect(fake.disposeCount, 2);
    expect(fake.createCount, 2);
  });

  testWidgets('the sleep timer expiring in full screen does not restart the '
      'panes', (tester) async {
    final fake = await _openPlayingTwo(tester);
    await _tapKey(tester, 'multi-pane-1');
    expect(fake.createCount, 3);
    fake.emitInitialized(3);
    await _settle(tester);

    await _expireSleepTimer(tester);

    expect(find.byType(Player), findsNothing);
    expect(find.byType(MultiScreenPage), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(fake.createCount, 3);
    expect(fake.disposeCount, 3);
  });

  testWidgets('the sleep timer expiring while the page is closing leaves the '
      'page below', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('multi-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await _expireSleepTimer(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('rotation keeps the players', (tester) async {
    final fake = await _openPlayingTwo(tester);
    final left = tester.getCenter(find.byKey(const Key('multi-pane-0')));
    final right = tester.getCenter(find.byKey(const Key('multi-pane-1')));
    expect(left.dy, right.dy);

    tester.view.physicalSize = const Size(402, 874);
    await _settle(tester);

    final top = tester.getCenter(find.byKey(const Key('multi-pane-0')));
    final bottom = tester.getCenter(find.byKey(const Key('multi-pane-1')));
    expect(top.dx, bottom.dx);
    expect(fake.createCount, 2);
    expect(fake.disposeCount, 0);
  });

  testWidgets('a remote reaches both panes and their buttons', (tester) async {
    await _open(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await _settle(tester);
    expect(find.byKey(const Key('picker-search')), findsOneWidget);
    await _tapKey(tester, 'picker-channel-Bravo');
    expect(
      find.descendant(
        of: find.byKey(const Key('multi-pane-1')),
        matching: find.text('Bravo'),
      ),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await _settle(tester);
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      focused.findAncestorWidgetOfExactType<IconButton>()?.key,
      anyOf(
        const Key('multi-pane-swap-1'),
        const Key('multi-pane-close-1'),
      ),
    );
  });

  testWidgets('a remote stays on a pane that fails, and Select retries it', (
    tester,
  ) async {
    final fake = await _open(tester);
    fake.failingSetupUris.add(_bravoUrl);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await _settle(tester);
    }

    // Alpha, Bravo: one row down from the sources, then one more.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    expect(find.text('This channel could not be played.'), findsOneWidget);
    final created = fake.createCount;

    fake.failingSetupUris.clear();
    await press(LogicalKeyboardKey.select);
    expect(fake.createCount, created + 1);
    fake.emitInitialized(created + 1);
    await _settle(tester);

    // Still there: Select on the playing, selected pane opens full screen.
    await press(LogicalKeyboardKey.select);
    expect(find.byType(Player), findsOneWidget);
  });

  testWidgets('the outline of an empty pane covers all of it', (tester) async {
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _settle(tester);

    final pane = tester.getRect(find.byKey(const Key('multi-pane-1')));
    final outline = tester.getRect(
      find.byKey(const Key('focusable-tile-highlight')),
    );
    expect(outline.top - pane.top, lessThan(10));
  });

  testWidgets('Back disposes both players', (tester) async {
    final fake = await _openPlayingTwo(tester);

    await _tapKey(tester, 'multi-back');

    expect(find.byType(MultiScreenPage), findsNothing);
    expect(fake.disposeCount, 2);
  });
}
