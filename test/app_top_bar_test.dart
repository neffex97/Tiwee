import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:line_icons/line_icons.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';

import 'helpers.dart';

const _bell = Key('top-bar-bell');
const _menu = Key('top-bar-menu');
const _dot = Key('top-bar-bell-dot');

const _notice = AppNotice(
  id: 'update',
  title: 'Update available',
  message: 'Version 2.0.0 is available',
);

Future<void> _pumpBar(
  WidgetTester tester, {
  Size size = const Size(800, 600),
  double textScale = 1,
  AppMenuItem? current,
  Widget title = const Text('Live TV'),
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Column(
            children: [
              AppTopBar(
                title: title,
                current: current,
                actions: const [Icon(Icons.search, key: Key('extra-action'))],
              ),
            ],
          ),
        ),
      ),
    ),
    surfaceSize: size,
    wrapInScaffold: false,
    playlistRepository: FakePlaylistRepository(),
  );
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppTopBar)));

/// Whether the focused widget is the button with [key] or inside it.
bool _hasFocus(WidgetTester tester, Key key) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  return find
      .descendant(
        of: find.byKey(key),
        matching: find.byElementPredicate((element) => element == focused),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  group('AppTopBar', () {
    testWidgets('shows logo, title, divider, actions, bell and menu', (
      tester,
    ) async {
      await _pumpBar(tester);

      expect(find.byIcon(LineIcons.play), findsOneWidget);
      expect(find.text('Tiwee'), findsOneWidget);
      expect(find.text('Live TV'), findsOneWidget);
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.byKey(const Key('extra-action')), findsOneWidget);
      expect(find.byKey(_bell), findsOneWidget);
      expect(find.byKey(_menu), findsOneWidget);
      expect(find.byIcon(Icons.apps), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(find.byTooltip('Menu'), findsOneWidget);
      expect(tester.getSize(find.byType(AppTopBar)).height, kAppTopBarHeight);
    });

    testWidgets('the menu button opens the drawer and passes current', (
      tester,
    ) async {
      await _pumpBar(tester, current: AppMenuItem.settings);

      await tester.tap(find.byKey(_menu));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app-drawer')), findsOneWidget);
      // The provider selection is Home: only `current` can mark Settings.
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('menu-item-settings')))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('menu-item-home')))
            .selected,
        isFalse,
      );
    });

    testWidgets('the bell has a dot only while notices are posted', (
      tester,
    ) async {
      await _pumpBar(tester);
      expect(find.byKey(_dot), findsNothing);

      _container(tester).read(appNoticesProvider.notifier).post(_notice);
      await tester.pump();
      expect(find.byKey(_dot), findsOneWidget);

      _container(tester).read(appNoticesProvider.notifier).clear();
      await tester.pump();
      expect(find.byKey(_dot), findsNothing);
    });

    testWidgets('the bell opens All caught up when there are no notices', (
      tester,
    ) async {
      await _pumpBar(tester);

      await tester.tap(find.byKey(_bell));
      await tester.pumpAndSettle();

      expect(find.text('All caught up'), findsOneWidget);
    });

    testWidgets('the bell lists notices and dismiss removes the row', (
      tester,
    ) async {
      await _pumpBar(tester);
      _container(tester).read(appNoticesProvider.notifier)
        ..post(_notice)
        ..post(
          const AppNotice(
            id: 'refresh-p1',
            title: 'Refresh failed',
            message: 'Bad List could not be refreshed',
          ),
        );
      await tester.pump();

      await tester.tap(find.byKey(_bell));
      await tester.pumpAndSettle();

      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Version 2.0.0 is available'), findsOneWidget);
      expect(find.text('Refresh failed'), findsOneWidget);
      expect(find.text('All caught up'), findsNothing);

      await tester.tap(find.byKey(const Key('notice-dismiss-update')));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(find.text('Refresh failed'), findsOneWidget);
      expect(_container(tester).read(appNoticesProvider).map((n) => n.id), [
        'refresh-p1',
      ]);

      await tester.tap(find.byKey(const Key('notice-dismiss-refresh-p1')));
      await tester.pumpAndSettle();
      expect(find.text('All caught up'), findsOneWidget);
      expect(find.byKey(_dot), findsNothing);
    });

    for (final (size, scale) in [
      (const Size(320, 568), 2.0),
      (const Size(568, 320), 2.0),
      (const Size(320, 568), 1.0),
      (const Size(568, 320), 1.0),
    ]) {
      testWidgets('does not overflow at $size scale $scale', (tester) async {
        await _pumpBar(
          tester,
          size: size,
          textScale: scale,
          title: const Text('A rather long page title for a narrow window'),
        );
        _container(tester).read(appNoticesProvider.notifier).post(_notice);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byKey(_bell).hitTestable(), findsOneWidget);
        expect(find.byKey(_menu).hitTestable(), findsOneWidget);
        expect(
          tester.getRect(find.byKey(_menu)).right,
          lessThanOrEqualTo(size.width),
        );
      });
    }

    testWidgets('D-pad: Tab reaches the bell then the menu, Enter opens each', (
      tester,
    ) async {
      await _pumpBar(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // The extra action is an Icon, so the first focus stop is the bell.
      expect(_hasFocus(tester, _bell), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('All caught up'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('All caught up'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_hasFocus(tester, _menu), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-drawer')), findsOneWidget);
    });
  });

  group('SliverAppTopBar', () {
    testWidgets('scrolls away and floats back on a short pull down', (
      tester,
    ) async {
      await pumpApp(
        tester,
        CustomScrollView(
          slivers: [
            const SliverAppTopBar(title: Text('Live TV')),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => SizedBox(height: 60, child: Text('row $i')),
                childCount: 80,
              ),
            ),
          ],
        ),
        surfaceSize: const Size(568, 320),
      );
      final title = find.text('Tiwee');
      expect(title, findsOneWidget);
      expect(find.byType(SliverAppBar), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(title, findsNothing);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
      expect(find.byKey(_menu), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
