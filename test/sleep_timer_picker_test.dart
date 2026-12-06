import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/presentation/widgets/setting/sleep_timer_picker.dart';

import 'helpers.dart';

Future<ProviderContainer> _pumpPickerButton(WidgetTester tester) async {
  await pumpApp(
    tester,
    // The sheet caps at 9/16 of the height and its six rows need more than
    // the default 800x600 surface gives it, which would overflow.
    surfaceSize: const Size(800, 1200),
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
}
