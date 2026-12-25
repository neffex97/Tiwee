import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/speed_tester.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/home/speed_test_page.dart';
import 'package:tiwee/presentation/widgets/setting/speed_gauge.dart';

import 'helpers.dart';

class _FakeSpeedTester extends SpeedTester {
  final List<StreamController<double>> runs = [];
  int cancelled = 0;

  @override
  Stream<double> measure() {
    final run = StreamController<double>(onCancel: () => cancelled++);
    runs.add(run);
    return run.stream;
  }
}

Future<_FakeSpeedTester> _pump(
  WidgetTester tester, {
  Widget home = const SpeedTestPage(),
  Size size = const Size(874, 402),
  double textScale = 1,
}) async {
  setViewSize(tester, size);
  final fake = _FakeSpeedTester();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
        speedTesterProvider.overrideWithValue(fake),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return fake;
}

double _gauge(WidgetTester tester) =>
    tester.widget<SpeedGauge>(find.byType(SpeedGauge)).megabytesPerSecond;

void main() {
  test('the marks are evenly spaced, with 20 at the top', () {
    expect(speedGaugeFraction(0), 0);
    expect(speedGaugeFraction(1), 0.125);
    expect(speedGaugeFraction(5), 0.25);
    expect(speedGaugeFraction(7.5), closeTo(0.3125, 1e-9));
    expect(speedGaugeFraction(20), 0.5);
    expect(speedGaugeFraction(100), 1);
    expect(speedGaugeFraction(900), 1);
    expect(speedGaugeFraction(-1), 0);
  });

  test('the advice follows the speed', () {
    expect(speedAdvice(1), contains('Too slow'));
    expect(speedAdvice(6), contains('one 720p channel'));
    expect(speedAdvice(15), contains('Multi-Screen'));
    expect(speedAdvice(80), contains('4K'));
  });

  testWidgets('does not use data until Start is pressed', (tester) async {
    final fake = await _pump(tester);
    expect(fake.runs, isEmpty);
    expect(find.text('Start'), findsOneWidget);
    expect(find.textContaining('Cloudflare'), findsOneWidget);
  });

  testWidgets('the needle follows the test and stays on the result', (
    tester,
  ) async {
    final fake = await _pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Stop'), findsOneWidget);

    fake.runs.single.add(2500000);
    await tester.pump();
    expect(_gauge(tester), 2.5);

    fake.runs.single.add(4800000);
    unawaited(fake.runs.single.close());
    await tester.pumpAndSettle();
    expect(_gauge(tester), 4.8);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('38 Mbps'), findsOneWidget);
    expect(find.text('Test again'), findsOneWidget);

    await tester.tap(find.text('Test again'));
    await tester.pump();
    expect(fake.runs, hasLength(2));
    expect(_gauge(tester), 0);
  });

  testWidgets('Stop and leaving the page end the downloads', (tester) async {
    final fake = await _pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(fake.cancelled, 1);
    expect(_gauge(tester), 0);

    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(fake.cancelled, 2);
  });

  testWidgets('a failed test says so and can be repeated', (tester) async {
    final fake = await _pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    fake.runs.single.addError(const SpeedTestException());
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be reached'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(fake.runs, hasLength(2));
  });

  testWidgets('a refusing server is not blamed on the connection', (
    tester,
  ) async {
    final fake = await _pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    fake.runs.single.addError(const SpeedTestException(refused: true));
    await tester.pumpAndSettle();

    expect(find.textContaining('in a few minutes'), findsOneWidget);
    expect(find.textContaining('Check your connection'), findsNothing);
  });

  testWidgets('works with a remote from Settings', (tester) async {
    final fake = await _pump(tester, home: const SettingsPage());
    await tester.tap(find.text('Speed test'));
    await tester.pumpAndSettle();
    expect(find.byType(SpeedTestPage), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(fake.runs, hasLength(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(fake.cancelled, 1);
  });

  testWidgets('the gauge is on the left in landscape', (tester) async {
    await _pump(tester);
    expect(
      tester.getCenter(find.byType(SpeedGauge)).dx,
      lessThan(tester.getCenter(find.text('Start')).dx),
    );
  });

  testWidgets('fits every screen, also with large text', (tester) async {
    for (final size in const [
      Size(320, 568),
      Size(402, 874),
      Size(568, 320),
      Size(874, 402),
      Size(768, 1024),
      Size(1920, 1080),
    ]) {
      for (final scale in const [1.0, 1.5]) {
        final fake = await _pump(tester, size: size, textScale: scale);
        await tester.ensureVisible(find.text('Start'));
        await tester.pump();
        await tester.tap(find.text('Start'));
        await tester.pump();
        fake.runs.single.add(123400000);
        unawaited(fake.runs.single.close());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size at $scale');
        final gauge = tester.getRect(find.byType(SpeedGauge));
        expect(gauge.width, greaterThan(180), reason: '$size at $scale');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });
}
