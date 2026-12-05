import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/presentation/shell/window_class.dart';

import 'helpers.dart';

void main() {
  group('windowClassForWidth', () {
    test('uses exact compact/medium/expanded thresholds', () {
      expect(windowClassForWidth(0), WindowClass.compact);
      expect(windowClassForWidth(599.9), WindowClass.compact);
      expect(windowClassForWidth(600), WindowClass.medium);
      expect(windowClassForWidth(1023.9), WindowClass.medium);
      expect(windowClassForWidth(1024), WindowClass.expanded);
      expect(windowClassForWidth(1920), WindowClass.expanded);
    });
  });

  group('windowClassOf', () {
    testWidgets('reads MediaQuery width and ignores orientation (874x402)',
        (tester) async {
      late WindowClass measured;

      await pumpApp(
        tester,
        Builder(
          builder: (context) {
            measured = windowClassOf(context);
            return const SizedBox.shrink();
          },
        ),
        surfaceSize: const Size(874, 402),
      );

      expect(measured, WindowClass.medium);
    });
  });
}
