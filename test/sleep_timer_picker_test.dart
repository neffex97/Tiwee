import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/presentation/widgets/setting/sleep_timer_picker.dart';

import 'helpers.dart';

Future<ProviderContainer> _pumpPickerButton(
  WidgetTester tester, {
  Size surfaceSize = const Size(800, 1200),
}) async {
  await pumpApp(
    tester,
    surfaceSize: surfaceSize,
    Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => showSleepTimerPicker(context, ref),
        child: const Text('open picker'),
      ),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.text('open picker')),
  );
  return container;
}

void main() {
  testWidgets('sleep timer picker starts a 30 minute timer and confirms', (
    tester,
  ) async {
    final container = await _pumpPickerButton(tester);

    await tester.tap(find.text('open picker'));
    await tester.pumpAndSettle();
    expect(find.text('Stop playback after'), findsOneWidget);

    await tester.tap(find.text('30 minutes'));
    await tester.pumpAndSettle();

    expect(container.read(sleepTimerProvider).isActive, isTrue);
    expect(
      container.read(sleepTimerProvider).duration,
      const Duration(minutes: 30),
    );
    expect(find.text('Playback stops in 30 minutes'), findsOneWidget);

    // The timer is real; cancel it so none is pending when the test ends.
    container.read(sleepTimerProvider.notifier).cancel();
  });

  testWidgets('shows Turn off only while active', (tester) async {
    final container = await _pumpPickerButton(tester);

    await tester.tap(find.text('open picker'));
    await tester.pumpAndSettle();
    expect(find.text('Turn off'), findsNothing);

    await tester.tap(find.text('1 hour'));
    await tester.pumpAndSettle();
    expect(container.read(sleepTimerProvider).isActive, isTrue);

    // Let the "Playback stops in 1 hour" snackbar go, or the next one queues
    // behind it.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open picker'));
    await tester.pumpAndSettle();
    expect(find.text('Turn off'), findsOneWidget);

    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();

    expect(container.read(sleepTimerProvider).isActive, isFalse);
    expect(find.text('Sleep timer off'), findsOneWidget);
  });

  for (final size in const [Size(874, 402), Size(960, 540)]) {
    testWidgets('on a short $size window every row is reachable', (
      tester,
    ) async {
      final container = await _pumpPickerButton(tester, surfaceSize: size);
      container
          .read(sleepTimerProvider.notifier)
          .start(const Duration(minutes: 5));

      await tester.tap(find.text('open picker'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      final turnOff = find.text('Turn off');
      final scrollable = find.descendant(
        of: sheet,
        matching: find.byType(Scrollable),
      );
      expect(scrollable, findsOneWidget);

      for (final label in const ['15 minutes', '30 minutes', '45 minutes']) {
        await tester.scrollUntilVisible(
          find.text(label),
          -50,
          scrollable: scrollable,
        );
        expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
      }
      await tester.scrollUntilVisible(turnOff, 50, scrollable: scrollable);
      expect(turnOff.hitTestable(), findsOneWidget);
      // Rows stay inside the sheet.
      expect(
        tester.getRect(turnOff).bottom,
        lessThanOrEqualTo(tester.getRect(sheet).bottom),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(turnOff);
      await tester.pumpAndSettle();
      expect(container.read(sleepTimerProvider).isActive, isFalse);
    });
  }
}
