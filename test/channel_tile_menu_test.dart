import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';

import 'helpers.dart';

List<ChannelEntity> _channels() => [
  for (var i = 0; i < 6; i++)
    ChannelEntity(
      id: 'c$i',
      name: i == 0
          ? 'A Very Long Channel Name That Cannot Possibly Fit $i'
          : 'Channel $i',
      altNames: const [],
      country: 'US',
      categories: const ['news'],
      isNsfw: false,
      streams: [StreamEntity(url: 'https://a/live$i.m3u8', title: 's$i')],
    ),
];

Future<void> _pumpGrid(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  List<ChannelEntity>? channels,
}) async {
  setViewSize(tester, size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: ChannelGrid(channels: channels ?? _channels())),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Whether the primary focus is the widget found by [finder] or inside it.
bool _focusInside(Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null || finder.evaluate().isEmpty) return false;
  final target = finder.evaluate().first;
  if (focused == target) return true;
  var inside = false;
  focused.visitAncestorElements((ancestor) {
    if (ancestor == target) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

final Finder _menu0 = find.byKey(const ValueKey('tile-menu-c0'));

/// Tabs until the focus is inside [finder]; fails if it takes too long.
Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 12 && !_focusInside(finder); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(_focusInside(finder), isTrue, reason: 'focus reaches $finder');
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ChannelGrid)));

void main() {
  group('Channel tile menu', () {
    for (final size in const [Size(360, 800), Size(568, 320)]) {
      testWidgets('lays out at $size with text scale 2', (tester) async {
        await _pumpGrid(tester, size: size, textScale: 2);

        expect(tester.takeException(), isNull);
        expect(_menu0, findsOneWidget);
        // The trigger keeps its fixed 32x32 footprint.
        expect(tester.getSize(_menu0), const Size(32, 32));
      });
    }

    testWidgets('keyboard: reach, open, save, focus returns, escape', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, _menu0);

      await sendEnterAndSettle(tester);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Copy name'), findsOneWidget);

      // Down moves into the menu (first item), Enter saves.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await sendEnterAndSettle(tester);
      expect(_container(tester).read(favouritesProvider), contains('c0'));
      expect(find.text('Save'), findsNothing);
      expect(_focusInside(_menu0), isTrue, reason: 'focus returns on select');

      // Saved now: the entry flips, and Escape dismisses without changes.
      await sendEnterAndSettle(tester);
      expect(find.text('Remove from saved'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Remove from saved'), findsNothing);
      expect(_container(tester).read(favouritesProvider), contains('c0'));
      expect(_focusInside(_menu0), isTrue, reason: 'focus returns on escape');
      expect(tester.takeException(), isNull);
    });

    testWidgets('keyboard: Copy name copies and shows a notice', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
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
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, _menu0);
      await sendEnterAndSettle(tester);
      // Down, Down: Save, then Copy name.
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await sendEnterAndSettle(tester);

      expect(copied, startsWith('A Very Long Channel Name'));
      expect(find.text('Name copied'), findsOneWidget);
      expect(_focusInside(_menu0), isTrue);
    });

    testWidgets('remote Menu key opens the menu from a focused tile', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, find.byType(FocusableTile).first);
      expect(find.text('Save'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await sendEnterAndSettle(tester);

      expect(_container(tester).read(favouritesProvider), contains('c0'));
      expect(find.text('Save'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('one D-pad press still moves to the neighbouring tile', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, find.byType(FocusableTile).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(_focusInside(find.byType(FocusableTile).at(1)), isTrue);
      expect(_focusInside(_menu0), isFalse, reason: 'not diverted to the menu');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        _focusInside(find.byType(FocusableTile).at(1)),
        isFalse,
        reason: 'Down moves on to the next row',
      );
    });

    testWidgets('D-pad moves on from the menu to the next tile', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, _menu0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(_focusInside(_menu0), isFalse, reason: 'not stuck on the menu');
      expect(
        _focusInside(find.byType(FocusableTile).at(1)),
        isTrue,
        reason: 'focus moved to the neighbouring tile',
      );
    });

    testWidgets('Enter on the tile itself still activates the tile', (
      tester,
    ) async {
      // No playable stream: activating the tile shows the existing notice
      // instead of opening the player, which needs a platform fake.
      await _pumpGrid(
        tester,
        size: const Size(568, 320),
        channels: const [
          ChannelEntity(
            id: 'c0',
            name: 'Silent One',
            altNames: [],
            country: 'US',
            categories: ['news'],
            isNsfw: false,
            streams: [],
          ),
        ],
      );

      await _tabTo(tester, find.byType(FocusableTile).first);
      expect(_focusInside(_menu0), isFalse, reason: 'the tile, not its menu');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(find.text('Stream unavailable for Silent One'), findsOneWidget);
      expect(find.text('Save'), findsNothing, reason: 'menu stays closed');
    });

    testWidgets('holding Select opens the menu, a short press plays', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, find.byType(FocusableTile).first);

      // One real held-key sequence: down, hold past 500 ms (the menu opens and
      // takes focus), repeats while it is open, then a single key-up.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);

      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      // The held press neither closed the menu nor saved anything.
      expect(find.text('Save'), findsOneWidget);
      expect(_container(tester).read(favouritesProvider), isEmpty);

      // Down into the menu, Enter saves.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await sendEnterAndSettle(tester);

      expect(_container(tester).read(favouritesProvider), contains('c0'));
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('the Select key itself holds open the menu', (tester) async {
      await _pumpGrid(tester, size: const Size(568, 320));
      await _tabTo(tester, find.byType(FocusableTile).first);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('a mouse hold on the tile opens the menu', (tester) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await tester.longPress(find.byType(FocusableTile).first);
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('modified Enter neither plays nor opens the menu', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));
      await _tabTo(tester, find.byType(FocusableTile).first);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.text('Save'), findsNothing);
      expect(tester.takeException(), isNull, reason: 'channel was not played');
    });

    testWidgets('tabbing to the menu button mid-hold cancels the hold', (
      tester,
    ) async {
      await _pumpGrid(tester, size: const Size(568, 320));

      await _tabTo(tester, find.byType(FocusableTile).first);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(_focusInside(_menu0), isTrue, reason: 'Tab reached the button');
      expect(find.text('Save'), findsNothing, reason: 'no hold fired');
      expect(tester.takeException(), isNull);

      // Shift+Tab back to the tile. The abandoned hold left nothing behind, so
      // a fresh hold opens the menu instead of playing the channel on release.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget, reason: 'fresh hold opens menu');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('short press on streamless channel shows unavailable, no menu', (
      tester,
    ) async {
      await _pumpGrid(
        tester,
        size: const Size(568, 320),
        channels: const [
          ChannelEntity(
            id: 'c0',
            name: 'Silent One',
            altNames: [],
            country: 'US',
            categories: ['news'],
            isNsfw: false,
            streams: [],
          ),
        ],
      );

      await _tabTo(tester, find.byType(FocusableTile).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(find.text('Stream unavailable for Silent One'), findsOneWidget);
      expect(find.text('Save'), findsNothing, reason: 'menu stays closed');
    });
  });
}

Future<void> sendEnterAndSettle(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}
