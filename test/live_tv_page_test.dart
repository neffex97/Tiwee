import 'package:circle_flags/circle_flags.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/widgets/live_tv/flag_strip.dart';

import 'helpers.dart';

const _landscape = Size(874, 402);
const _portrait = Size(402, 874);

/// The channels of each country, most first.
const _counts = {
  'US': 12,
  'IN': 9,
  'GB': 7,
  'DE': 5,
  'IR': 4,
  'FR': 3,
  'BR': 2,
  'ZA': 1,
};

const _names = {
  'US': 'United States',
  'IN': 'India',
  'GB': 'United Kingdom',
  'DE': 'Germany',
  'IR': 'Iran',
  'FR': 'France',
  'BR': 'Brazil',
  'ZA': 'South Africa',
};

class _Countries extends FakeCountryRepository {
  @override
  Future<List<CountryEntity>> getCountries() async => [
    for (final MapEntry(key: code, value: name) in _names.entries)
      CountryEntity(name: name, code: code, flag: ''),
  ];
}

Future<void> _open(
  WidgetTester tester, {
  Size size = _landscape,
  Map<String, int> counts = _counts,
  double textScale = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    const SortedByCountryPage(allChannelsCount: 5234),
    wrapInScaffold: false,
    surfaceSize: size,
    channelRepository: FakeChannelRepository([
      for (final MapEntry(key: code, value: count) in counts.entries)
        for (var i = 0; i < count; i++) fakeChannel('$code$i', code),
    ]),
    countryRepository: _Countries(),
    playlistRepository: FakePlaylistRepository(),
  );
  await tester.pumpAndSettle();
}

Finder _flag(String code) => find.byKey(Key('flag-$code'));
Finder _circle(String code) =>
    find.descendant(of: _flag(code), matching: find.byType(CircleFlag));

String _selectedName(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('live-tv-country'))).data!;

void main() {
  test('the biggest country is in the middle, the next ones on both sides', () {
    expect(centerOut([1, 2, 3, 4, 5, 6]), [5, 3, 1, 2, 4, 6]);
    expect(centerOut([1]), [1]);
    expect(centerOut(<int>[]), isEmpty);
  });

  testWidgets('one big flag in the middle, small round ones of one size', (
    tester,
  ) async {
    await _open(tester);

    final big = tester.getRect(_circle('US'));
    expect(big.center.dx, closeTo(_landscape.width / 2, 0.5));
    final small = [
      for (final code in ['IN', 'GB', 'DE', 'IR', 'FR', 'BR'])
        tester.getRect(_circle(code)),
    ];
    for (final flag in small) {
      expect(flag.width, closeTo(40, 0.5));
      expect(flag.height, closeTo(40, 0.5));
      expect(flag.center.dy, closeTo(big.center.dy, 0.5));
    }
    expect(big.width, closeTo(68, 0.5));
    // Even gaps between the small ones on one side.
    final right = [
      for (final code in ['IN', 'DE', 'FR'])
        tester.getCenter(_circle(code)).dx,
    ];
    expect(right[1] - right[0], closeTo(right[2] - right[1], 0.5));
  });

  testWidgets('name and count are under the big flag, counts under the rest', (
    tester,
  ) async {
    await _open(tester);

    expect(_selectedName(tester), 'United States');
    final name = tester.getRect(find.text('United States'));
    final count = tester.getRect(find.text('12 Channels'));
    expect(name.top, greaterThan(tester.getRect(_circle('US')).bottom));
    expect(count.top, greaterThanOrEqualTo(name.bottom - 2));
    expect(name.center.dx, closeTo(_landscape.width / 2, 0.5));

    final india = tester.getRect(
      find.descendant(of: _flag('IN'), matching: find.text('9')),
    );
    expect(india.top, greaterThan(tester.getRect(_circle('IN')).bottom));
  });

  testWidgets('Fav and All are in the bottom corners, the purple tab grows out '
      'of the bottom edge between them', (tester) async {
    await _open(tester);

    final fav = tester.getRect(find.byKey(const Key('live-tv-fav')));
    final all = tester.getRect(find.byKey(const Key('live-tv-all')));
    final go = tester.getRect(find.byKey(const Key('live-tv-go')));
    expect(fav.left, lessThan(30));
    expect(all.right, greaterThan(_landscape.width - 30));
    // Letters are far wider in the test font than in the real one.
    expect(fav.width, lessThan(_landscape.width / 3));
    expect(all.width, lessThan(_landscape.width / 3));
    expect(go.center.dx, closeTo(_landscape.width / 2, 0.5));
    expect(go.bottom, _landscape.height);
    expect(find.text('5,234'), findsOneWidget);
  });

  testWidgets('tapping a flag selects it, tapping it again opens it', (
    tester,
  ) async {
    await _open(tester);

    await tester.tap(_circle('DE'));
    await tester.pumpAndSettle();
    expect(_selectedName(tester), 'Germany');
    expect(find.byType(CountryChannels), findsNothing);

    await tester.tap(_circle('DE'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CountryChannels>(find.byType(CountryChannels)).countryCode,
      'DE',
    );
  });

  testWidgets('swiping moves to the next country', (tester) async {
    await _open(tester);
    await tester.drag(find.byType(FlagStrip), const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(_selectedName(tester), 'India');
  });

  testWidgets('the tab and the pills open their pages', (tester) async {
    for (final (key, page) in [
      ('live-tv-go', CountryChannels),
      ('live-tv-fav', SavedChannelsPage),
      ('live-tv-all', AllChannelsPage),
    ]) {
      await _open(tester);
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(page), findsOneWidget, reason: key);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a remote changes country with left and right, opens it with '
      'Select and reaches the rest', (tester) async {
    await _open(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.arrowRight);
    expect(_selectedName(tester), 'India');
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(_selectedName(tester), 'United Kingdom');

    // Down to the tab and back up to the flags.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowRight);
    expect(_selectedName(tester), 'United States');

    await press(LogicalKeyboardKey.select);
    expect(find.byType(CountryChannels), findsOneWidget);
  });

  testWidgets('quick presses on a remote are all counted', (tester) async {
    await _open(tester);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(_selectedName(tester), 'France');
  });

  testWidgets('search finds a country and goes to it', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('live-tv-search')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('country-search')), 'ira');
    await tester.pumpAndSettle();
    expect(find.text('Iran'), findsOneWidget);
    expect(find.text('India'), findsNothing);
    await tester.enterText(find.byKey(const Key('country-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing matches'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('country-search')), 'ira');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('country-IR')));
    await tester.pumpAndSettle();
    expect(_selectedName(tester), 'Iran');
    expect(
      tester.getCenter(_circle('IR')).dx,
      closeTo(_landscape.width / 2, 0.5),
    );
  });

  testWidgets('sorting by name keeps the selected country', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('live-tv-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name A–Z'));
    await tester.pumpAndSettle();

    expect(_selectedName(tester), 'United States');
    // The United Kingdom comes right before it in the alphabet.
    expect(
      tester.getCenter(_circle('GB')).dx,
      lessThan(tester.getCenter(_circle('US')).dx),
    );
    expect(
      tester.getCenter(_circle('GB')).dx,
      greaterThan(tester.getCenter(_circle('ZA')).dx),
    );
  });

  testWidgets('a long list goes round', (tester) async {
    await _open(
      tester,
      counts: {
        for (var i = 0; i < 60; i++)
          '${String.fromCharCode(65 + i ~/ 26)}'
                  '${String.fromCharCode(65 + i % 26)}':
              60 - i,
      },
    );
    // Flags on both sides of the first one, and no end when going left.
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    final flags = find.byType(CircleFlag);
    expect(flags.evaluate().length, greaterThanOrEqualTo(11));
    expect(tester.takeException(), isNull);
  });

  testWidgets('one country alone works', (tester) async {
    await _open(tester, counts: const {'IR': 2});
    expect(_selectedName(tester), 'Iran');
    expect(find.byType(CircleFlag), findsOneWidget);
  });

  testWidgets('no countries still leaves the bar and the pills', (
    tester,
  ) async {
    await _open(tester, counts: const {});
    expect(find.text('No countries available'), findsOneWidget);
    expect(find.byKey(const Key('live-tv-all')), findsOneWidget);
    expect(find.byKey(const Key('live-tv-go')), findsNothing);
  });

  testWidgets('fits every window, also with large text and after rotating', (
    tester,
  ) async {
    for (final size in const [
      Size(320, 568),
      Size(360, 800),
      _portrait,
      Size(568, 320),
      _landscape,
      Size(768, 1024),
      Size(1920, 1080),
      Size(2560, 1440),
    ]) {
      for (final scale in const [1.0, 2.0]) {
        await _open(tester, size: size, textScale: scale);
        expect(tester.takeException(), isNull, reason: '$size at $scale');

        // Rotated with a country chosen: it stays chosen and in the middle.
        await tester.tap(_circle('IN'));
        await tester.pumpAndSettle();
        setViewSize(tester, size.flipped);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size at $scale');
        expect(_selectedName(tester), 'India');
        expect(
          tester.getCenter(_circle('IN')).dx,
          closeTo(size.height / 2, 0.5),
          reason: '$size at $scale',
        );
        await tester.tap(find.byKey(const Key('live-tv-go')));
        await tester.pumpAndSettle();
        expect(find.byType(CountryChannels), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });
}
