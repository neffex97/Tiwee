import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/home/player.dart';
import 'package:tiwee/presentation/screens/home/player_controls.dart';

import 'fake_player_platform.dart';
import 'helpers.dart';

StreamEntity _source(String name, [String? quality]) => StreamEntity(
  url: 'https://example.com/$name.mp4',
  title: name,
  quality: quality,
);

/// Longer than the menu's animation, after the player library's own work.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _open(
  WidgetTester tester,
  List<StreamEntity> streams, {
  int cap = 0,
  SharedPreferences? preferences,
}) async {
  await pumpApp(
    tester,
    Player(title: 'News', streams: streams),
    wrapInScaffold: false,
    preferences:
        preferences ?? await mockPreferences({'player_max_height': cap}),
  );
}

Future<void> _started(
  WidgetTester tester,
  FakeBetterPlayerPlatform fake,
  int texture,
) async {
  fake.emitInitialized(texture);
  await _settle(tester);
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('player-sources')));
  await _settle(tester);
}

Finder _row(String label) =>
    find.byKey(Key('quality-${label == 'Auto' ? 0 : label.replaceAll('p', '')}'));

Future<void> _pick(WidgetTester tester, String label) async {
  await _openMenu(tester);
  await tester.ensureVisible(_row(label));
  await _settle(tester);
  await tester.tap(_row(label));
  await _settle(tester);
}

PlayerControls _controls(WidgetTester tester) =>
    tester.widget<PlayerControls>(find.byType(PlayerControls));

List<String> _opened(FakeBetterPlayerPlatform fake) => [
  for (final source in fake.dataSources)
    Uri.parse(source.uri!).pathSegments.last,
];

void main() {
  testWidgets('a channel in one quality says so and offers no other', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('only', '720p')]);
    await _started(tester, fake, 1);
    await _openMenu(tester);

    expect(find.text('720p · the only quality'), findsOneWidget);
    for (final label in ['Auto', '720p', '480p', '360p', '240p']) {
      expect(_row(label), findsNothing);
    }
  });

  testWidgets('a channel of unknown quality offers no choice either', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('only')]);
    await _started(tester, fake, 1);
    await _openMenu(tester);

    expect(find.text('Set automatically'), findsOneWidget);
    expect(_row('480p'), findsNothing);
  });

  testWidgets('only the qualities of the sources are offered', (tester) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('hd', '1080p'), _source('sd', '480p')]);
    await _started(tester, fake, 1);

    expect(_controls(tester).qualityChoices, [0, 1080, 480]);
  });

  testWidgets('Auto goes back to the best source', (tester) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('hd', '720p'), _source('sd', '360p')]);
    await _started(tester, fake, 1);

    await _pick(tester, '360p');
    await _started(tester, fake, 2);
    expect(_controls(tester).selectedQuality, 360);

    await _pick(tester, 'Auto');
    expect(_opened(fake), ['hd.mp4', 'sd.mp4', 'hd.mp4']);
    expect(_controls(tester).selectedQuality, 0);
  });

  testWidgets('Auto does not go back to a source that failed', (tester) async {
    final fake = registerFakePlayer();
    await _open(tester, [
      _source('hd', '1080p'),
      _source('md', '720p'),
      _source('sd', '360p'),
    ]);
    await _started(tester, fake, 1);
    fake.emitError(1, PlatformException(code: 'ERR'));
    await _settle(tester);
    await _started(tester, fake, 2);
    // Nor is its quality offered any longer.
    expect(_controls(tester).qualityChoices, [0, 720, 360]);

    await _pick(tester, '360p');
    await _started(tester, fake, 3);
    await _pick(tester, 'Auto');
    expect(_opened(fake), ['hd.mp4', 'md.mp4', 'sd.mp4', 'md.mp4']);
  });

  testWidgets('Auto keeps a source the user chose', (tester) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('hd', '720p'), _source('sd', '360p')]);
    await _started(tester, fake, 1);
    await _openMenu(tester);
    await tester.tap(find.text('Source 2'));
    await _settle(tester);
    await _started(tester, fake, 2);

    await _pick(tester, 'Auto');
    expect(_opened(fake), ['hd.mp4', 'sd.mp4']);
  });

  testWidgets('picking the quality that plays does not restart it', (
    tester,
  ) async {
    final fake = registerFakePlayer();
    await _open(tester, [_source('hd', '720p'), _source('sd', '360p')]);
    await _started(tester, fake, 1);
    await _pick(tester, '720p');
    expect(_opened(fake), ['hd.mp4']);
    expect(_controls(tester).selectedQuality, 720);
  });

  testWidgets('the tick is on what the saved limit gives here', (tester) async {
    final fake = registerFakePlayer();
    // 480p was chosen on another channel.
    await _open(tester, [
      _source('hd', '720p'),
      _source('sd', '360p'),
    ], cap: 480);
    await _started(tester, fake, 1);
    expect(_opened(fake), ['sd.mp4']);
    expect(_controls(tester).selectedQuality, 360);
  });

  testWidgets('a stream with several qualities switches without a restart, '
      'and another source gives the ones it lacks', (tester) async {
    final fake = registerFakePlayer();
    final url = await serveHlsMaster(tester);
    await _open(tester, [
      StreamEntity(url: url, title: 'x', quality: '1080p'),
      _source('sd', '240p'),
    ]);
    await waitForHlsPlaylist(tester);
    await _started(tester, fake, 1);
    expect(_controls(tester).qualityChoices, [0, 1080, 720, 360, 240]);

    await _pick(tester, '360p');
    expect(fake.trackHeightByTexture[1], 360);
    expect(fake.createCount, 1);

    await _pick(tester, 'Auto');
    expect(fake.trackHeightByTexture[1], 0);
    expect(fake.createCount, 1);

    await _pick(tester, '240p');
    expect(_opened(fake), ['master.m3u8', 'sd.mp4']);
    await _started(tester, fake, 2);
    // What the first source offers is still known.
    expect(_controls(tester).qualityChoices, [0, 1080, 720, 360, 240]);

    await _pick(tester, '360p');
    await waitForHlsPlaylist(tester);
    await _started(tester, fake, 3);
    expect(_opened(fake), ['master.m3u8', 'sd.mp4', 'master.m3u8']);
    expect(fake.trackHeightByTexture[3], 360);
    await closeHlsPlayer(tester);
  });
}
