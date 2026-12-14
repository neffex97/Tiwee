import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';

import 'helpers.dart';

const Key _highlightKey = Key('focusable-tile-highlight');

void main() {
  group('FocusableTile', () {
    testWidgets('tap fires onTap once and shows no highlight', (tester) async {
      var taps = 0;

      await pumpApp(
        tester,
        FocusableTile(
          onTap: () => taps++,
          child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
        ),
      );

      await tester.tap(find.text('Tile'));
      await tester.pump();

      expect(taps, 1);
      expect(find.byKey(_highlightKey), findsNothing);
    });

    testWidgets(
        'mouse click or tap on never-focused tile never shows highlight',
        (tester) async {
      var taps = 0;

      await pumpApp(
        tester,
        Center(
          child: FocusableTile(
            onTap: () => taps++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        ),
      );

      final center = tester.getCenter(find.text('Tile'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.down(center);
      await mouse.up();
      await tester.pump();

      expect(taps, 1);
      expect(find.byKey(_highlightKey), findsNothing);

      await tester.tap(find.text('Tile'));
      await tester.pump();

      expect(taps, 2);
      expect(find.byKey(_highlightKey), findsNothing);
    });

    testWidgets(
        'tab shows highlight; mouse hides it while keeping focus; next key shows it again',
        (tester) async {
      await pumpApp(
        tester,
        Column(
          children: [
            FocusableTile(
              onTap: () {},
              child: const SizedBox(
                width: 120,
                height: 80,
                child: Text('Tile'),
              ),
            ),
          ],
        ),
      );

      expect(find.byKey(_highlightKey), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsOneWidget);
      final focusedNode = FocusManager.instance.primaryFocus;
      expect(focusedNode, isNotNull);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.down(const Offset(5, 5));
      await mouse.up();
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focusedNode));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsOneWidget);
    });

    testWidgets(
        'key-up after mouse click keeps highlight hidden until next non-modifier key',
        (tester) async {
      await pumpApp(
        tester,
        Center(
          child: FocusableTile(
            onTap: () {},
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        ),
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(_highlightKey), findsOneWidget);
      final focusedNode = FocusManager.instance.primaryFocus;
      expect(focusedNode, isNotNull);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.down(const Offset(5, 5));
      await mouse.up();
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focusedNode));

      await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focusedNode));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsOneWidget);
    });

    testWidgets('lone modifier key after mouse click does not show highlight',
        (tester) async {
      await pumpApp(
        tester,
        Center(
          child: FocusableTile(
            onTap: () {},
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(_highlightKey), findsOneWidget);
      final focusedNode = FocusManager.instance.primaryFocus;
      expect(focusedNode, isNotNull);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.down(const Offset(5, 5));
      await mouse.up();
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focusedNode));

      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focusedNode));
    });

    testWidgets('touch tap anywhere hides keyboard highlight', (tester) async {
      await pumpApp(
        tester,
        Center(
          child: FocusableTile(
            onTap: () {},
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(_highlightKey), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      expect(find.byKey(_highlightKey), findsNothing);
    });

    testWidgets('enter, space, numpadEnter, and select each activate once',
        (tester) async {
      final keys = <LogicalKeyboardKey>[
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.select,
      ];

      for (final key in keys) {
        var taps = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(taps, 0);

        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(taps, 1, reason: 'Expected $key to invoke onTap once');
      }
    });

    testWidgets('onTap null is not focusable and Enter does nothing',
        (tester) async {
      await pumpApp(
        tester,
        const FocusableTile(
          onTap: null,
          child: SizedBox(width: 120, height: 80, child: Text('Disabled')),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(find.byKey(_highlightKey), findsNothing);
      expect(
        Focus.of(tester.element(find.text('Disabled'))).canRequestFocus,
        isFalse,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byKey(_highlightKey), findsNothing);
    });

    testWidgets('scrolls focused bottom ListView tile into view',
        (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        ListView(
          controller: controller,
          children: List<Widget>.generate(
            8,
            (index) => SizedBox(
              height: 80,
              child: FocusableTile(
                onTap: () {},
                child: Center(child: Text('Item $index')),
              ),
            ),
          ),
        ),
        surfaceSize: const Size(400, 400),
      );

      expect(controller.offset, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      for (var i = 0; i < 7; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }

      expect(controller.offset, greaterThan(0));
      final lastRect = tester.getRect(find.text('Item 7'));
      expect(lastRect.top, greaterThanOrEqualTo(0));
      expect(lastRect.bottom, lessThanOrEqualTo(400));
    });

    testWidgets('unregisters handlers cleanly when all tiles dispose',
        (tester) async {
      await pumpApp(
        tester,
        Column(
          children: [
            FocusableTile(
              onTap: () {},
              child: const Text('First'),
            ),
            FocusableTile(
              onTap: () {},
              child: const Text('Second'),
            ),
          ],
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(_highlightKey), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
    });

    group('onLongPress', () {
      testWidgets('short press activates onTap on release', (tester) async {
        var taps = 0;
        var longPresses = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(taps, 0);
        expect(longPresses, 0);

        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(taps, 1);
        expect(longPresses, 0);
      });

      testWidgets('hold without repeat fires onLongPress only', (tester) async {
        var taps = 0;
        var longPresses = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(longPresses, 1);
        expect(taps, 0);

        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(longPresses, 1);
        expect(taps, 0);
      });

      testWidgets('hold with repeat fires onLongPress only', (tester) async {
        var taps = 0;
        var longPresses = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 600));
        expect(longPresses, 1);
        expect(taps, 0);

        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(longPresses, 1);
        expect(taps, 0);
      });

      testWidgets('focus loss before 500ms cancels', (tester) async {
        var taps = 0;
        var longPresses = 0;

        await pumpApp(
          tester,
          Column(
            children: [
              FocusableTile(
                onTap: () => taps++,
                onLongPress: () => longPresses++,
                child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
              ),
              FocusableTile(
                onTap: () {},
                child: const SizedBox(width: 120, height: 80, child: Text('Other')),
              ),
            ],
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        // Move focus away before 500ms.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();

        expect(taps, 0);
        expect(longPresses, 0);
      });

      testWidgets('tester.longPress fires onLongPress', (tester) async {
        var taps = 0;
        var longPresses = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.longPress(find.text('Tile'));
        await tester.pumpAndSettle();
        expect(longPresses, 1);
        expect(taps, 0);
      });

      testWidgets('arrowRight is not swallowed', (tester) async {
        await pumpApp(
          tester,
          Column(
            children: [
              FocusableTile(
                onTap: () {},
                onLongPress: () {},
                child: const SizedBox(
                  width: 120,
                  height: 80,
                  child: Text('First'),
                ),
              ),
              FocusableTile(
                onTap: () {},
                onLongPress: () {},
                child: const SizedBox(
                  width: 120,
                  height: 80,
                  child: Text('Second'),
                ),
              ),
            ],
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();

        final focusedContext =
            FocusManager.instance.primaryFocus?.context;
        expect(focusedContext, isNotNull);
        // The focused node sits above the tile's content: the 'Second' label
        // must be a descendant of it.
        var insideFocused = false;
        tester.element(find.text('Second')).visitAncestorElements((ancestor) {
          if (ancestor == focusedContext) {
            insideFocused = true;
            return false;
          }
          return true;
        });
        expect(insideFocused, isTrue);
      });

      testWidgets('without onLongPress still activates on enter', (tester) async {
        var taps = 0;

        await pumpApp(
          tester,
          FocusableTile(
            onTap: () => taps++,
            child: const SizedBox(width: 120, height: 80, child: Text('Tile')),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(taps, 1);
      });
    });
  });
}
