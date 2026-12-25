import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_drawer.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';

import 'helpers.dart';

/// A page with a button that opens the drawer and one that pushes [next].
class _TestPage extends ConsumerWidget {
  const _TestPage(this.name, {this.next, this.current, this.direct = false});

  final String name;

  /// Adds one `open-<item>` button per entry that calls [openMenuItem].
  final bool direct;
  final _TestPage? next;
  final AppMenuItem? current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      key: Key('page-$name'),
      body: Column(
        children: [
          Text('page $name'),
          TextButton(
            key: const Key('open-drawer'),
            onPressed: () => showAppDrawer(context, ref, current: current),
            child: const Text('menu'),
          ),
          if (direct)
            for (final item in AppMenuItem.values)
              TextButton(
                key: Key('open-${item.name}'),
                onPressed: () => openMenuItem(context, ref, item),
                child: Text('open ${item.name}'),
              ),
          if (next != null)
            TextButton(
              key: const Key('push-next'),
              onPressed: () => Navigator.of(
                context,
              ).push<void>(MaterialPageRoute<void>(builder: (_) => next!)),
              child: const Text('next'),
            ),
        ],
      ),
    );
  }
}

Finder _page(String name) => find.byKey(Key('page-$name'), skipOffstage: false);

Future<void> _pumpHome(
  WidgetTester tester, {
  _TestPage home = const _TestPage('Home'),
  Size surfaceSize = const Size(400, 900),
}) async {
  await pumpApp(
    tester,
    home,
    wrapInScaffold: false,
    playlistRepository: FakePlaylistRepository(),
    surfaceSize: surfaceSize,
  );
}

Future<void> _openDrawer(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open-drawer')).last);
  await tester.pumpAndSettle();
}

Future<void> _pushThrough(WidgetTester tester, int times) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.byKey(const Key('push-next')).last);
    await tester.pumpAndSettle();
  }
}

const _stack = _TestPage(
  'Home',
  next: _TestPage('A', next: _TestPage('B', next: _TestPage('C'))),
);

AppMenuEntry _tile(WidgetTester tester, String name) =>
    tester.widget<AppMenuEntry>(find.byKey(Key('menu-item-$name')));

void main() {
  group('showAppDrawer', () {
    testWidgets('shows every entry and closes with its button', (tester) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      for (final item in AppMenuItem.values) {
        expect(
          find.descendant(
            of: find.byKey(Key('menu-item-${item.name}')),
            matching: find.text(item.label),
          ),
          findsOneWidget,
          reason: item.name,
        );
      }

      await tester.tap(find.byKey(const Key('app-drawer-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-drawer')), findsNothing);
    });

    testWidgets('fits an iPhone in landscape without scrolling', (
      tester,
    ) async {
      tester.view.padding = const FakeViewPadding(
        left: 62,
        right: 62,
        bottom: 21,
      );
      addTearDown(tester.view.resetPadding);
      await _pumpHome(tester, surfaceSize: const Size(874, 402));
      await _openDrawer(tester);

      final drawer = find.byKey(const Key('app-drawer'));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: drawer, matching: find.byType(Scrollable)),
          )
          .position;
      expect(position.maxScrollExtent, 0);
      // The notch is on top of the width, not taken out of it.
      expect(tester.getRect(drawer).width, 320 + 62);
      expect(
        tester.getRect(find.byKey(const Key('menu-item-settings'))).right,
        lessThanOrEqualTo(874 - 62),
      );
    });

    testWidgets('shows the logo and app name above the entries', (
      tester,
    ) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      final header = find.byKey(const Key('app-drawer-header'));
      expect(header, findsOneWidget);
      expect(
        find.descendant(of: header, matching: find.text('Tiwee')),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(header).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Home')).dy),
      );
    });

    testWidgets('is full height and capped at 320 wide, right aligned', (
      tester,
    ) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      final rect = tester.getRect(find.byKey(const Key('app-drawer')));
      // On the side of the button that opens it.
      expect(rect.right, 400);
      expect(rect.width, 320);
      expect(rect.height, 900);
    });

    testWidgets('is 85% of a narrow window', (tester) async {
      await _pumpHome(tester, surfaceSize: const Size(300, 700));
      await _openDrawer(tester);

      final rect = tester.getRect(find.byKey(const Key('app-drawer')));
      expect(rect.width, closeTo(255, 0.01));
    });

    testWidgets('Back closes it and leaves the page unchanged', (tester) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 1);
      await _openDrawer(tester);
      expect(find.byKey(const Key('app-drawer')), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(_page('A'), findsOneWidget);
      expect(_page('Home'), findsOneWidget);
    });

    testWidgets('tapping the barrier closes it', (tester) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      await tester.tapAt(const Offset(20, 450));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
    });

    testWidgets('Saved collapses the stack to [Home, SavedChannelsPage]', (
      tester,
    ) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 3);
      expect(_page('C'), findsOneWidget);

      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-saved')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(find.byType(SavedChannelsPage), findsOneWidget);
      expect(_page('Home'), findsOneWidget);
      expect(_page('A'), findsNothing);
      expect(_page('B'), findsNothing);
      expect(_page('C'), findsNothing);

      // Back from the pushed page lands on Home, not on a stale page.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SavedChannelsPage), findsNothing);
      expect(_page('Home'), findsOneWidget);
    });

    testWidgets('Playlists and Settings replace the stack the same way', (
      tester,
    ) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 2);

      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-playlists')));
      await tester.pumpAndSettle();
      expect(find.byType(PlaylistsPage), findsOneWidget);
      expect(_page('A'), findsNothing);
      expect(_page('B'), findsNothing);

      // The pushed page covers the Home buttons: pop back to reopen.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _pushThrough(tester, 1);
      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-settings')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.byType(Setting), findsOneWidget);
      expect(_page('A'), findsNothing);
      expect(_page('Home'), findsOneWidget);
    });

    testWidgets('Home collapses the stack to [Home]', (tester) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 3);

      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-home')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(_page('Home'), findsOneWidget);
      expect(find.byType(_TestPage, skipOffstage: false), findsOneWidget);
    });

    testWidgets('Add playlist opens the dialog and keeps the page', (
      tester,
    ) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 2);

      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-addPlaylist')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
      expect(_page('B'), findsOneWidget);
      expect(_page('A'), findsOneWidget);
    });

    testWidgets('Parental control pushes its page over the current one', (
      tester,
    ) async {
      await _pumpHome(tester, home: _stack);
      await _pushThrough(tester, 1);

      await _openDrawer(tester);
      await tester.tap(find.byKey(const Key('menu-item-parental')));
      await tester.pumpAndSettle();

      expect(find.byType(ParentalControlPage), findsOneWidget);
      expect(_page('A'), findsOneWidget);

      // Back closes Parental control and shows page A again, drawer closed.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ParentalControlPage), findsNothing);
      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(find.text('page A'), findsOneWidget);
      expect(find.text('page Home'), findsNothing);
    });

    testWidgets('current marks only that item as selected', (tester) async {
      await _pumpHome(
        tester,
        home: const _TestPage('Home', current: AppMenuItem.settings),
      );
      await _openDrawer(tester);

      for (final item in AppMenuItem.values) {
        expect(
          _tile(tester, item.name).selected,
          item == AppMenuItem.settings,
          reason: item.name,
        );
      }
    });

    testWidgets('without current nothing is selected', (tester) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      for (final item in AppMenuItem.values) {
        expect(_tile(tester, item.name).selected, isFalse, reason: item.name);
      }
    });

    for (final size in const [Size(320, 568), Size(568, 320)]) {
      testWidgets('survives ${size.width}x${size.height} at 2x text and '
          'stays reachable', (tester) async {
        await _pumpHome(tester, surfaceSize: size);
        await _openDrawer(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const Key('app-drawer')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        // Labels scale down instead of wrapping, so the tall window fits
        // everything; the short one must scroll.
        if (size.height <= 320) {
          expect(scrollable.position.maxScrollExtent, greaterThan(0));
        }

        // Lazily built rows refine the extent as they appear: jump until
        // the end is reached.
        for (var i = 0; i < 3; i++) {
          scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
          await tester.pumpAndSettle();
        }
        final last = find.byKey(const Key('menu-item-settings'));
        expect(last, findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(size.height));
      });
    }

    testWidgets('keyboard: arrows and Enter pick Sleep timer', (tester) async {
      await _pumpHome(tester);
      await _openDrawer(tester);

      // From Home over Saved, Playlists and Add playlist to the tiles below.
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsNothing);
      expect(find.text('Stop playback after'), findsOneWidget);
    });
  });

  testWidgets('a remote starts on the entry of the page being shown', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      home: const _TestPage('Home', current: AppMenuItem.playlists),
    );
    await _openDrawer(tester);

    // One up from Playlists is Saved.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SavedChannelsPage), findsOneWidget);
  });

  group('openMenuItem', () {
    Future<void> openFrom(WidgetTester tester, AppMenuItem item) async {
      await _pumpHome(
        tester,
        home: const _TestPage(
          'Home',
          next: _TestPage('A', next: _TestPage('B', direct: true)),
        ),
      );
      await _pushThrough(tester, 2);
      // Called straight from the page, which the call itself may pop.
      await tester.tap(find.byKey(Key('open-${item.name}')));
      await tester.pumpAndSettle();
    }

    testWidgets('home pops to the first route', (tester) async {
      await openFrom(tester, AppMenuItem.home);
      expect(_page('Home'), findsOneWidget);
      expect(_page('A'), findsNothing);
      expect(_page('B'), findsNothing);
    });

    for (final entry in {
      AppMenuItem.saved: find.byType(SavedChannelsPage),
      AppMenuItem.playlists: find.byType(PlaylistsPage),
      AppMenuItem.settings: find.byType(SettingsPage),
    }.entries) {
      testWidgets('${entry.key.name} pushes one page over Home', (
        tester,
      ) async {
        await openFrom(tester, entry.key);
        expect(entry.value, findsOneWidget);
        expect(_page('Home'), findsOneWidget);
        expect(_page('A'), findsNothing);
        expect(_page('B'), findsNothing);
      });
    }

    testWidgets('addPlaylist opens the dialog and keeps the page', (
      tester,
    ) async {
      await openFrom(tester, AppMenuItem.addPlaylist);
      expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
      expect(_page('B'), findsOneWidget);
    });

    testWidgets('parental pushes its page and keeps the stack', (tester) async {
      await openFrom(tester, AppMenuItem.parental);
      expect(find.byType(ParentalControlPage), findsOneWidget);
      expect(_page('B'), findsOneWidget);
      expect(_page('A'), findsOneWidget);
    });

    testWidgets('sleepTimer opens the picker and keeps the page', (
      tester,
    ) async {
      await openFrom(tester, AppMenuItem.sleepTimer);
      expect(find.text('Stop playback after'), findsOneWidget);
      expect(_page('B'), findsOneWidget);
    });
  });
}
