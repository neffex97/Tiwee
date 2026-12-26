import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/home_shortcuts.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/recent_channels_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/multi_screen/multi_screen_page.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/shell/window_class.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/clock_label.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';

import 'helpers.dart';

/// A portrait phone, close to the iPhone 17 Pro logical size.
const Size _phone = Size(402, 874);

/// The same phone on its side.
const Size _landscape = Size(874, 402);

const Size _tv = Size(1280, 720);

const String _exitHint = 'Press back again to exit Tiwee.';

const List<String> _shortcutNames = [
  'multi',
  'all',
  'saved',
  'recent',
  'settings',
];

const Key _menuButton = Key('top-bar-menu');
const Key _bell = Key('top-bar-bell');
const Key _drawer = Key('app-drawer');

Finder _shortcut(String name) => find.byKey(Key('home-shortcut-$name'));

/// The top-bar title of each page opened from Home.
const Map<String, String> _pageTitles = {
  'saved': 'Saved shows',
  'playlists': 'My playlists',
  'settings': 'Settings',
};

const ChannelEntity _alpha = ChannelEntity(
  id: 'Alpha',
  name: 'Alpha',
  altNames: [],
  country: 'US',
  categories: ['general'],
  isNsfw: false,
  streams: [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
);

class _ChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      const [_alpha];

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [_alpha];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [_alpha];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

class _CountryRepository implements ICountryRepository {
  @override
  Future<List<CountryEntity>> getCountries() async => const [
        CountryEntity(name: 'United States', code: 'US', flag: '🇺🇸'),
      ];

  @override
  Future<CountryEntity?> getCountryByCode(String countryCode) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

class _CategoryRepository implements ICategoryRepository {
  @override
  Future<List<CategoryEntity>> getCategories() async => const [
        CategoryEntity(id: 'general', name: 'General'),
      ];

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

/// The routes on the navigator, bottom first.
class _StackObserver extends NavigatorObserver {
  final List<Route<dynamic>> stack = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      stack.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      stack.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      stack.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (index == -1 || newRoute == null) return;
    stack[index] = newRoute;
  }
}

Playlist _playlist(String id, {bool isAdult = false}) => Playlist(
      id: id,
      name: 'List $id',
      url: 'https://example.com/$id.m3u',
      isAdult: isAdult,
      addedAt: DateTime.utc(2026, 12, 5, 10),
      updatedAt: DateTime.utc(2026, 12, 5, 12),
      channelCount: 3,
    );

Future<_StackObserver> _pumpHome(
  WidgetTester tester, {
  Size size = _phone,
  DateTime Function()? now,
  TextScaler? textScaler,
  SharedPreferences? preferences,
  FakePlaylistRepository? playlists,
}) async {
  setViewSize(tester, size);
  final observer = _StackObserver();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          preferences ?? await mockPreferences(),
        ),
        channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
        countryRepositoryProvider.overrideWithValue(_CountryRepository()),
        categoryRepositoryProvider.overrideWithValue(_CategoryRepository()),
        playlistRepositoryProvider.overrideWithValue(
          playlists ?? FakePlaylistRepository(),
        ),
      ],
      child: MaterialApp(
        navigatorObservers: [observer],
        builder: textScaler == null
            ? null
            : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
        home: HomePage(now: now),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return observer;
}

Iterable<MethodCall> _exitCalls(List<MethodCall> calls) =>
    calls.where((call) => call.method == 'SystemNavigator.pop');

/// Whether the focused widget is the one with [key] or inside it.
bool _hasFocus(Key key) {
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

/// The [FocusableTile] holding focus, if any.
FocusableTile? _focusedTile() => FocusManager.instance.primaryFocus?.context
    ?.findAncestorWidgetOfExactType<FocusableTile>();

/// Whether the focused tile is one of the Home cards (not a shortcut).
bool _focusIsOnCard(WidgetTester tester) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  return find
      .descendant(
        of: find.byType(Menu),
        matching: find.byElementPredicate((element) => element == focused),
      )
      .evaluate()
      .isNotEmpty;
}

/// The focus node of the [FocusableTile] found by [tile].
FocusNode _tileNode(WidgetTester tester, Finder tile) => Focus.of(
      tester.element(
        find.descendant(of: tile, matching: find.byType(GestureDetector)).first,
      ),
    );

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  group('Home hub layout', () {
    for (final size in const [_landscape, _tv]) {
      testWidgets(
        'at $size shows the grid, a right-hand shortcut column and the top bar, '
        'with no rail, bottom bar, drawer or side menu',
        (tester) async {
          await _pumpHome(tester, size: size);

          final grid = tester.getRect(find.byType(GridView));
          expect(find.byType(BigCardChannels), findsWidgets);

          final bar = find.byType(AppTopBar);
          expect(bar, findsOneWidget);
          expect(
            find.descendant(of: bar, matching: find.byType(ClockLabel)),
            findsOneWidget,
          );
          expect(find.byKey(_menuButton), findsOneWidget);
          expect(find.byKey(_bell), findsOneWidget);
          expect(tester.getRect(bar).bottom, lessThanOrEqualTo(grid.top));

          double? previousTop;
          double? left;
          for (final name in _shortcutNames) {
            expect(_shortcut(name), findsOneWidget, reason: name);
            final rect = tester.getRect(_shortcut(name));
            expect(rect.left, greaterThanOrEqualTo(grid.right), reason: name);
            if (previousTop != null) {
              expect(rect.top, greaterThan(previousTop), reason: name);
              expect(rect.left, closeTo(left!, 0.5), reason: name);
            }
            previousTop = rect.top;
            left = rect.left;
          }

          expect(find.byType(NavigationBar), findsNothing);
          expect(find.byType(NavigationRail), findsNothing);
          expect(find.byType(Drawer), findsNothing);
          expect(find.byKey(const Key('app-shell-side-menu')), findsNothing);
          expect(find.byKey(const Key('shell-menu-button')), findsNothing);
          expect(find.byIcon(Icons.menu), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'on a portrait phone the shortcuts are one horizontal row above a two-column grid',
      (tester) async {
        await _pumpHome(tester);

        final grid = tester.getRect(find.byType(GridView));
        final first = tester.getRect(_shortcut('all'));
        double? previousLeft;
        for (final name in _shortcutNames) {
          expect(_shortcut(name), findsOneWidget, reason: name);
          final rect = tester.getRect(_shortcut(name));
          expect(rect.top, closeTo(first.top, 0.5), reason: name);
          expect(rect.bottom, lessThanOrEqualTo(grid.top), reason: name);
          if (previousLeft != null) {
            expect(rect.left, greaterThan(previousLeft), reason: name);
          }
          previousLeft = rect.left;
        }
        expect(
          find.ancestor(
            of: _shortcut('settings'),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  axisDirectionToAxis(widget.axisDirection) == Axis.horizontal,
            ),
          ),
          findsOneWidget,
          reason: 'the row scrolls sideways when it does not fit',
        );

        final columns = {
          for (final card in find.byType(BigCardChannels).evaluate())
            tester.getRect(find.byWidget(card.widget)).left.round(),
        };
        expect(columns, hasLength(2));
        expect(find.byType(AppTopBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(Drawer), findsNothing);
      },
    );

    testWidgets(
      'at 2560x1440 the grid and shortcut column stay within the centred '
      'content width while the top bar spans the window',
      (tester) async {
        const size = Size(2560, 1440);
        await _pumpHome(tester, size: size);

        const left = (2560 - kContentMaxWidth) / 2;
        const right = left + kContentMaxWidth;
        final grid = tester.getRect(find.byType(GridView));
        expect(grid.left, greaterThanOrEqualTo(left - 0.5));
        for (final name in _shortcutNames) {
          final rect = tester.getRect(_shortcut(name));
          expect(rect.left, greaterThanOrEqualTo(grid.right), reason: name);
          expect(rect.right, lessThanOrEqualTo(right + 0.5), reason: name);
        }
        expect(tester.getRect(find.byType(AppTopBar)).width, size.width);
        expect(tester.takeException(), isNull);
      },
    );

    for (final size in const [_landscape, _tv]) {
      testWidgets('at $size the shortcut column starts level with the cards', (
        tester,
      ) async {
        await _pumpHome(tester, size: size);

        expect(
          tester.getRect(_shortcut(_shortcutNames.first)).top,
          closeTo(tester.getRect(find.byType(BigCardChannels).first).top, 0.5),
        );
      });
    }

    testWidgets('a card keeps its count directly under its title', (
      tester,
    ) async {
      await _pumpHome(tester, size: _landscape);
      await tester.pumpAndSettle();

      final card = find.byType(BigCardChannels).first;
      final title = tester.getRect(
        find.descendant(of: card, matching: find.text('Live')),
      );
      final count = tester.getRect(
        find.descendant(of: card, matching: find.textContaining('Channels')),
      );
      expect(count.top - title.bottom, inInclusiveRange(0, 12));
    });

    testWidgets('HomeShortcuts lays out along the given axis', (tester) async {
      for (final axis in Axis.values) {
        await pumpApp(
          tester,
          HomeShortcuts(axis: axis),
          surfaceSize: _tv,
          playlistRepository: FakePlaylistRepository(),
        );
        final all = tester.getRect(_shortcut('all'));
        final settings = tester.getRect(_shortcut('settings'));
        if (axis == Axis.vertical) {
          expect(settings.top, greaterThan(all.top));
          expect(settings.left, closeTo(all.left, 0.5));
        } else {
          expect(settings.left, greaterThan(all.left));
          expect(settings.top, closeTo(all.top, 0.5));
        }
      }
    });

    testWidgets(
      'short windows (< 480 high) keep the top bar and every shortcut at all widths',
      (tester) async {
        for (final size in const [
          Size(568, 320),
          Size(599, 400),
          Size(874, 402),
          Size(1920, 400),
        ]) {
          await _pumpHome(tester, size: size);

          expect(
            find.byKey(_menuButton).hitTestable(),
            findsOneWidget,
            reason: 'menu button at $size',
          );
          expect(find.byTooltip('Menu'), findsOneWidget);
          expect(find.byTooltip('Notifications'), findsOneWidget);
          expect(find.byKey(const Key('app-shell-side-menu')), findsNothing);
          expect(find.byType(NavigationRail), findsNothing);
          for (final name in _shortcutNames) {
            // The row or column scrolls when it does not fit.
            await tester.ensureVisible(_shortcut(name));
            await tester.pumpAndSettle();
            expect(
              _shortcut(name).hitTestable(),
              findsOneWidget,
              reason: '$name at $size',
            );
          }
          expect(tester.takeException(), isNull, reason: '$size');
        }
      },
    );

    testWidgets(
      'respects the safe area on a landscape cutout and a portrait tablet',
      (tester) async {
        tester.view
          ..padding = const FakeViewPadding(left: 47, right: 47, bottom: 21)
          ..viewPadding = const FakeViewPadding(
            left: 47,
            right: 47,
            bottom: 21,
          );
        await _pumpHome(tester, size: _landscape);

        final bar = tester.getRect(find.byType(AppTopBar));
        expect(bar.left, greaterThanOrEqualTo(47));
        expect(
          tester.getRect(find.byKey(_menuButton)).right,
          lessThanOrEqualTo(_landscape.width - 47),
        );
        final menu = tester.getRect(find.byType(Menu));
        expect(menu.left, greaterThanOrEqualTo(47));
        // The Menu widget itself now extends to the bottom edge so the grid
        // can scroll through the inset; the last card at rest keeps clear via
        // the GridView padding, checked in the scroll-through test below.
        expect(menu.bottom, _landscape.height);
        for (final name in _shortcutNames) {
          final rect = tester.getRect(_shortcut(name));
          expect(rect.right, lessThanOrEqualTo(_landscape.width - 47));
        }

        tester.view
          ..padding = const FakeViewPadding(top: 24)
          ..viewPadding = const FakeViewPadding(top: 24);
        await _pumpHome(tester, size: const Size(768, 1024));
        expect(
          tester.getRect(find.byType(AppTopBar)).top,
          greaterThanOrEqualTo(24),
        );
      },
    );

    testWidgets(
      'resizing across 500 -> 900 -> 1300 -> 500 keeps the grid state, its '
      'scroll offset, and a pushed page with its focus',
      (tester) async {
        final observer = await _pumpHome(tester, size: const Size(500, 600));

        await tester.drag(find.byType(GridView), const Offset(0, -200));
        await tester.pumpAndSettle();

        final initialState = tester.state(find.byType(Menu));
        final menuScrollable = find.descendant(
          of: find.byType(Menu),
          matching: find.byType(Scrollable),
        );
        final initialOffset = tester
            .state<ScrollableState>(menuScrollable)
            .position
            .pixels;
        expect(initialOffset, greaterThan(0));

        for (final width in const [900.0, 1300.0, 500.0]) {
          tester.view.physicalSize = Size(width, 600);
          await tester.pump();

          expect(tester.state(find.byType(Menu)), same(initialState));
          expect(
            tester.state<ScrollableState>(menuScrollable).position.pixels,
            initialOffset,
            reason: 'at $width',
          );
          expect(observer.stack, hasLength(1));
        }

        // A page pushed over Home and keyboard focus inside it survive too.
        await openFromHome(tester, 'playlists');
        await tester.pumpAndSettle();

        final addButton = find.widgetWithText(FilledButton, 'Add playlist');
        final addButtonFocus = Focus.of(
          tester.element(
            find.descendant(
              of: addButton,
              matching: find.text('Add playlist'),
            ),
          ),
        );
        var tabSteps = 0;
        while (!addButtonFocus.hasPrimaryFocus && tabSteps < 20) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          tabSteps++;
        }
        final focusedNode = FocusManager.instance.primaryFocus;
        expect(addButtonFocus.hasPrimaryFocus, isTrue);

        for (final width in const [900.0, 1300.0, 500.0]) {
          tester.view.physicalSize = Size(width, 600);
          await tester.pump();

          expect(find.byType(PlaylistsPage), findsOneWidget);
          expect(observer.stack, hasLength(2));
          expect(FocusManager.instance.primaryFocus, same(focusedNode));
          expect(focusedNode!.hasFocus, isTrue);
        }
      },
    );
  });

  group('Home shortcuts', () {
    final pages = <String, Finder>{
      'multi': find.byType(MultiScreenPage),
      'all': find.byType(AllChannelsPage),
      'saved': find.byType(SavedChannelsPage),
      'recent': find.byType(RecentChannelsPage),
      'playlists': find.byType(PlaylistsPage),
      'settings': find.byType(SettingsPage),
    };
    for (final entry in pages.entries) {
      for (final size in const [_phone, _tv]) {
        testWidgets(
          '${entry.key} at $size pushes its page over Home and Back returns',
          (tester) async {
            final observer = await _pumpHome(tester, size: size);
            expect(observer.stack, hasLength(1));
            final home = observer.stack.single;

            await openFromHome(tester, entry.key);
            await tester.pumpAndSettle();

            expect(entry.value, findsOneWidget);
            expect(observer.stack, hasLength(2));
            expect(observer.stack.first, same(home));
            expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);

            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();

            expect(entry.value, findsNothing);
            expect(observer.stack, [home]);
            expect(find.byType(Menu), findsOneWidget);
            expect(find.text(_exitHint), findsNothing);
          },
        );
      }
    }

    testWidgets('Saved opens the same page as the drawer', (tester) async {
      await _pumpHome(tester, size: _landscape);
      await tester.tap(_shortcut('saved'));
      await tester.pumpAndSettle();

      expect(find.byType(SavedChannelsPage), findsOneWidget);
    });

    testWidgets('all fit an iPhone in landscape without scrolling', (
      tester,
    ) async {
      // Room for the notch at both sides and the home bar below.
      tester.view.padding = const FakeViewPadding(
        left: 62,
        right: 62,
        bottom: 21,
      );
      addTearDown(tester.view.resetPadding);
      await _pumpHome(tester, size: _landscape);

      final column = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(HomeShortcuts),
          matching: find.byType(Scrollable),
        ),
      );
      expect(column.position.maxScrollExtent, 0);
    });

    testWidgets('Add playlist opens the add dialog over Home', (tester) async {
      final observer = await _pumpHome(tester);
      await openFromHome(tester, 'add');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
      expect(observer.stack, hasLength(2));

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-playlist-url-field')), findsNothing);
      expect(observer.stack, hasLength(1));
      expect(find.byType(Menu), findsOneWidget);
    });


    testWidgets('the drawer counts saved channels and visible playlists', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        size: _tv,
        preferences: await mockPreferences({
          'favourite_channel_ids': ['Alpha'],
        }),
        playlists: FakePlaylistRepository(
          initialPlaylists: [
            _playlist('a'),
            _playlist('b'),
            _playlist('adult', isAdult: true),
          ],
        ),
      );
      await tester.tap(find.byKey(_menuButton));
      await tester.pumpAndSettle();

      for (final entry in const {'saved': '1', 'playlists': '2'}.entries) {
        expect(
          find.descendant(
            of: find.byKey(Key('menu-item-${entry.key}')),
            matching: find.text(entry.value),
          ),
          findsOneWidget,
          reason: entry.key,
        );
      }
    });
  });

  group('Back on Home', () {
    testWidgets(
      'first press shows the hint, a second press within 2 s exits',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);
        await _pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);

        // After 3 seconds, Back only shows the hint again.
        currentTime = currentTime.add(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 3));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);

        currentTime = currentTime.add(const Duration(seconds: 1));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(_exitCalls(platformCalls), hasLength(1));
      },
    );

    testWidgets('Back inside Saved returns Home without the exit hint', (
      tester,
    ) async {
      final platformCalls = recordPlatformCalls(tester);
      await _pumpHome(tester);
      platformCalls.clear();

      await openFromHome(tester, 'saved');
      await tester.pumpAndSettle();
      expect(find.byType(SavedChannelsPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SavedChannelsPage), findsNothing);
      expect(find.byType(Menu), findsOneWidget);
      expect(find.text(_exitHint), findsNothing);
      expect(_exitCalls(platformCalls), isEmpty);
    });

    testWidgets(
      'Back with the drawer open closes only the drawer, no hint armed',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        final observer = await _pumpHome(tester);
        platformCalls.clear();

        await tester.tap(find.byKey(_menuButton));
        await tester.pumpAndSettle();
        expect(find.byKey(_drawer), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(_drawer), findsNothing);
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);
        expect(observer.stack, hasLength(1));
        expect(find.byType(Menu), findsOneWidget);

        // With the drawer closed, the double-back-to-exit rule applies again.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets('opening the drawer disarms a pending exit confirmation', (
      tester,
    ) async {
      final platformCalls = recordPlatformCalls(tester);
      var currentTime = DateTime.utc(2026, 12, 6, 12);
      await _pumpHome(tester, now: () => currentTime);
      platformCalls.clear();

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text(_exitHint), findsOneWidget);

      currentTime = currentTime.add(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(_menuButton));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(_drawer), findsNothing);
      expect(find.text(_exitHint), findsNothing);

      // Still inside the 2 s window, Back asks again instead of exiting.
      currentTime = currentTime.add(const Duration(milliseconds: 300));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text(_exitHint), findsOneWidget);
      expect(_exitCalls(platformCalls), isEmpty);
    });

    testWidgets(
      'opening a shortcut clears the exit confirmation and hides the hint',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);
        await _pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);

        await openFromHome(tester, 'saved');
        await tester.pumpAndSettle();
        expect(find.text(_exitHint), findsNothing);

        // Returning to Home within 2 s must not inherit the old timer.
        currentTime = currentTime.add(const Duration(milliseconds: 500));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsOneWidget);
        expect(find.text(_exitHint), findsNothing);

        currentTime = currentTime.add(const Duration(milliseconds: 500));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);

        currentTime = currentTime.add(const Duration(seconds: 1));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(_exitCalls(platformCalls), hasLength(1));
      },
    );

    testWidgets('the drawer and Back keep an unrelated snackbar', (
      tester,
    ) async {
      final platformCalls = recordPlatformCalls(tester);
      var currentTime = DateTime.utc(2026, 12, 6, 12);
      await _pumpHome(tester, now: () => currentTime);
      platformCalls.clear();

      // An exit hint that has run out must not take a later snackbar down.
      await tester.binding.handlePopRoute();
      await tester.pump();
      currentTime = currentTime.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text(_exitHint), findsNothing);

      ScaffoldMessenger.of(tester.element(find.byType(HomePage)))
          .showSnackBar(const SnackBar(content: Text('Playlist added')));
      await tester.pumpAndSettle();
      expect(find.text('Playlist added'), findsOneWidget);

      await tester.tap(find.byKey(_menuButton));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(_drawer), findsNothing);
      expect(find.text('Playlist added'), findsOneWidget);
      expect(find.text(_exitHint), findsNothing);
      expect(_exitCalls(platformCalls), isEmpty);
    });
  });

  group('Drawer from the hub and its pages', () {
    testWidgets(
      'Back with the drawer open on Settings keeps Settings, the next Back goes Home',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        final observer = await _pumpHome(tester);
        platformCalls.clear();
        await openFromHome(tester, 'settings');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(_menuButton));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(SettingsPage), findsOneWidget);
        expect(observer.stack, hasLength(2));

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsOneWidget);
        expect(observer.stack, hasLength(1));
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'an open drawer survives phone -> 1280x720 -> phone and an entry '
      'activated without a pointer opens its page over Home',
      (tester) async {
        final observer = await _pumpHome(tester);
        final home = observer.stack.single;
        await tester.tap(find.byKey(_menuButton));
        await tester.pumpAndSettle();

        tester.view.physicalSize = _tv;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(_drawer), findsOneWidget);
        tester.view.physicalSize = _phone;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(_drawer), findsOneWidget);

        // TalkBack / switch access: a semantics tap, no pointer.
        final semantics = tester.ensureSemantics();
        try {
          await tester.pump();
          final settings = find.descendant(
            of: find.byKey(_drawer),
            matching: find.text('Settings'),
          );
          final node = tester.semantics.find(settings);
          node.owner!.performAction(node.id, SemanticsAction.tap);
          await tester.pumpAndSettle();
        } finally {
          semantics.dispose();
        }

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(SettingsPage), findsOneWidget);
        expect(observer.stack, hasLength(2));
        expect(observer.stack.first, same(home));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Sleep timer from the Home drawer starts the timer', (
      tester,
    ) async {
      await _pumpHome(tester);
      await tester.tap(find.byKey(_menuButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu-item-sleepTimer')));
      await tester.pumpAndSettle();

      expect(find.byKey(_drawer), findsNothing);
      expect(find.text('Stop playback after'), findsOneWidget);

      await tester.tap(find.text('30 minutes'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      expect(container.read(sleepTimerProvider).isActive, isTrue);
      expect(find.text('Playback stops in 30 minutes'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The timer is real; cancel it so none is pending when the test ends.
      container.read(sleepTimerProvider.notifier).cancel();
    });

    testWidgets('from Saved, Playlists leaves Home -> Playlists', (
      tester,
    ) async {
      final observer = await _pumpHome(tester);
      final home = observer.stack.single;
      await openFromHome(tester, 'saved');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_menuButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu-item-playlists')));
      await tester.pumpAndSettle();

      expect(find.byKey(_drawer), findsNothing);
      expect(find.byType(PlaylistsPage), findsOneWidget);
      expect(
        find.byType(SavedChannelsPage, skipOffstage: false),
        findsNothing,
      );
      expect(observer.stack, hasLength(2));
      expect(observer.stack.first, same(home));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(observer.stack, [home]);
      expect(find.byType(Menu), findsOneWidget);
    });

    final currents = <String?, String>{
      null: 'home',
      'saved': 'saved',
      'playlists': 'playlists',
      'settings': 'settings',
    };
    for (final entry in currents.entries) {
      testWidgets(
        'the top bar on ${entry.key ?? 'Home'} marks ${entry.value} in the drawer',
        (tester) async {
          await _pumpHome(tester);
          if (entry.key != null) {
            await openFromHome(tester, entry.key!);
            await tester.pumpAndSettle();
          }

          await tester.tap(find.byKey(_menuButton));
          await tester.pumpAndSettle();
          for (final name in const [
            'home',
            'saved',
            'playlists',
            'addPlaylist',
            'parental',
            'sleepTimer',
            'settings',
          ]) {
            expect(
              tester
                  .widget<AppMenuEntry>(find.byKey(Key('menu-item-$name')))
                  .selected,
              name == entry.value,
              reason: name,
            );
          }
        },
      );
    }

    testWidgets('Saved page header has Clear all and the top bar, no back arrow', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        preferences: await mockPreferences({
          'favourite_channel_ids': ['Alpha'],
        }),
      );
      await openFromHome(tester, 'saved');
      await tester.pumpAndSettle();

      final bar = find.descendant(
        of: find.byType(SavedChannelsPage),
        matching: find.byType(AppTopBar),
      );
      expect(bar, findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('Saved shows')),
        findsOneWidget,
      );
      // Below 600 wide the action is an icon button with the label as its
      // tooltip.
      expect(
        find.descendant(of: bar, matching: find.byTooltip('Clear all')),
        findsOneWidget,
      );
      expect(find.text('Clear all'), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
    });

    testWidgets('Playlists page header has Add playlist and the top bar', (
      tester,
    ) async {
      await _pumpHome(tester);
      await openFromHome(tester, 'playlists');
      await tester.pumpAndSettle();

      final bar = find.descendant(
        of: find.byType(PlaylistsPage),
        matching: find.byType(AppTopBar),
      );
      expect(bar, findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('My playlists')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar, matching: find.byTooltip('Add playlist')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.arrow_back), findsNothing);

      await tester.tap(find.byTooltip('Add playlist'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
    });

    testWidgets('Settings page header is the top bar titled Settings', (
      tester,
    ) async {
      await _pumpHome(tester);
      await openFromHome(tester, 'settings');
      await tester.pumpAndSettle();

      final bar = find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(AppTopBar),
      );
      expect(bar, findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('Settings')),
        findsOneWidget,
      );
      expect(find.byType(Setting), findsOneWidget);
    });
  });

  group('Keyboard / D-pad on Home', () {
    testWidgets('Tab from launch visits the top bar before the cards', (
      tester,
    ) async {
      await _pumpHome(tester, size: _tv);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      expect(focused, isNotNull);
      expect(
        find
            .descendant(
              of: find.byType(AppTopBar),
              matching: find.byElementPredicate((e) => e == focused),
            )
            .evaluate(),
        isNotEmpty,
      );
      expect(_focusIsOnCard(tester), isFalse);
    });

    testWidgets(
      'at 1280x720 arrows alone reach every card and shortcut from launch',
      (tester) async {
        await _pumpHome(tester, size: _tv);

        final targets = <FocusNode>{
          for (final name in _shortcutNames) _tileNode(tester, _shortcut(name)),
          for (final card in find
              .descendant(
                of: find.byType(Menu),
                matching: find.byType(FocusableTile),
                skipOffstage: false,
              )
              .evaluate())
            _tileNode(tester, find.byWidget(card.widget)),
        };
        // Every default card is built at this size, so all are targets.
        expect(targets, hasLength(_shortcutNames.length + 19));

        // From launch nothing has focus: the first arrow picks a start.
        await _press(tester, LogicalKeyboardKey.arrowDown);
        final start = FocusManager.instance.primaryFocus!;
        var reachedMenuButton = _hasFocus(_menuButton);
        // Breadth-first over the arrow-key moves: every node found is one
        // the arrows lead to from an earlier one, starting at launch.
        final reached = <FocusNode>{start};
        final pending = <FocusNode>[start];
        while (pending.isNotEmpty) {
          final node = pending.removeLast();
          for (final key in const [
            LogicalKeyboardKey.arrowUp,
            LogicalKeyboardKey.arrowDown,
            LogicalKeyboardKey.arrowLeft,
            LogicalKeyboardKey.arrowRight,
          ]) {
            node.requestFocus();
            await tester.pumpAndSettle();
            // Forget the arrow history: after a jump it would send the
            // opposite arrow back to where the last move started instead of
            // to the geometric neighbour.
            FocusTraversalGroup.maybeOf(node.context!)
                ?.invalidateScopeData(node.nearestScope!);
            await _press(tester, key);
            reachedMenuButton = reachedMenuButton || _hasFocus(_menuButton);
            final next = FocusManager.instance.primaryFocus;
            if (next != null && reached.add(next)) pending.add(next);
          }
        }

        final missed = [
          for (final node in targets.difference(reached))
            node.context
                ?.findAncestorWidgetOfExactType<FocusableTile>()
                ?.semanticLabel,
        ];
        expect(missed, isEmpty);
        expect(reachedMenuButton, isTrue);
      },
    );

    testWidgets(
      'on a portrait phone arrows alone walk the shortcut row and every card',
      (tester) async {
        await _pumpHome(tester);

        // From launch: the first Down lands in the top bar, the next on the
        // shortcut row.
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(_hasFocus(_bell) || _hasFocus(_menuButton), isTrue);
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(_focusedTile()?.key.toString(), contains('home-shortcut-'));

        for (var i = 0; i < _shortcutNames.length; i++) {
          await _press(tester, LogicalKeyboardKey.arrowLeft);
        }
        expect(_hasFocus(const Key('home-shortcut-multi')), isTrue);
        final shortcuts = <String>{'multi'};
        for (var i = 1; i < _shortcutNames.length; i++) {
          await _press(tester, LogicalKeyboardKey.arrowRight);
          final name = _shortcutNames.firstWhere(
            (name) => _hasFocus(Key('home-shortcut-$name')),
            orElse: () => 'none',
          );
          shortcuts.add(name);
        }
        expect(shortcuts, _shortcutNames.toSet());

        for (var i = 0; i < _shortcutNames.length; i++) {
          await _press(tester, LogicalKeyboardKey.arrowLeft);
        }
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(_focusIsOnCard(tester), isTrue);
        expect(_focusedTile()!.semanticLabel, 'Live Tv');

        // Snake through the two columns.
        final cards = <String>{};
        var across = LogicalKeyboardKey.arrowRight;
        for (var row = 0; row < 15; row++) {
          cards.add(_focusedTile()!.semanticLabel!);
          await _press(tester, across);
          cards.add(_focusedTile()!.semanticLabel!);
          final before = FocusManager.instance.primaryFocus;
          await _press(tester, LogicalKeyboardKey.arrowDown);
          if (FocusManager.instance.primaryFocus == before) break;
          across = across == LogicalKeyboardKey.arrowRight
              ? LogicalKeyboardKey.arrowLeft
              : LogicalKeyboardKey.arrowRight;
        }
        expect(cards, hasLength(19));
        expect(cards, containsAll(<String>['Live Tv', 'Movies', 'Shop']));
      },
    );

    for (final size in const [_tv, _phone]) {
      testWidgets(
        'at $size Up from the first card reaches the top bar and its menu button',
        (tester) async {
          await _pumpHome(tester, size: size);
          final firstCard = find
              .descendant(
                of: find.byType(Menu),
                matching: find.byType(FocusableTile),
              )
              .first;
          _tileNode(tester, firstCard).requestFocus();
          await tester.pumpAndSettle();

          var ups = 0;
          while (!_hasFocus(_bell) && !_hasFocus(_menuButton) && ups < 3) {
            await _press(tester, LogicalKeyboardKey.arrowUp);
            ups++;
          }
          expect(
            _hasFocus(_bell) || _hasFocus(_menuButton),
            isTrue,
            reason: 'Up from the first card did not reach the top bar',
          );
          var rights = 0;
          while (!_hasFocus(_menuButton) && rights < 2) {
            await _press(tester, LogicalKeyboardKey.arrowRight);
            rights++;
          }
          expect(_hasFocus(_menuButton), isTrue);

          await _press(tester, LogicalKeyboardKey.enter);
          expect(find.byKey(_drawer), findsOneWidget);
        },
      );
    }
  });

  group('Small windows at text scale 2', () {
    for (final size in const [Size(320, 568), Size(568, 320)]) {
      testWidgets('Home and its pages at $size do not overflow', (
        tester,
      ) async {
        await _pumpHome(
          tester,
          size: size,
          textScaler: const TextScaler.linear(2),
          preferences: await mockPreferences({
            'favourite_channel_ids': ['Alpha'],
          }),
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(_menuButton).hitTestable(), findsOneWidget);
        expect(
          tester.getRect(find.byKey(_menuButton)).right,
          lessThanOrEqualTo(size.width),
        );

        for (final name in const ['saved', 'playlists', 'settings']) {
          await openFromHome(tester, name);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: name);
          expect(
            find.byKey(_menuButton).hitTestable(),
            findsOneWidget,
            reason: name,
          );

          // Font-independent: the room the title gets. Whether the words fit
          // in real text is measured in Roboto by page_title_fit_test.dart.
          final title = find.descendant(
            of: find.byType(AppTopBar),
            matching: find.text(_pageTitles[name]!),
          );
          expect(title, findsOneWidget, reason: name);
          final paragraph = tester.renderObject<RenderParagraph>(title);
          if (size.width < 568) {
            // Accepted: at 320 wide and text scale 2 the title may end in an
            // ellipsis, but it keeps room for its first letters.
            expect(
              paragraph.constraints.maxWidth,
              greaterThanOrEqualTo(60),
              reason: name,
            );
          } else {
            // 568x320 at text scale 2: some of the title is shown, on one line.
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: _pageTitles[name]!.length,
              ),
            );
            expect(boxes, isNotEmpty, reason: '$name: some of the title shown');
            expect(
              {for (final box in boxes) box.top},
              hasLength(1),
              reason: '$name: title wrapped onto lines',
            );
          }
          if (name == 'saved') {
            // Below 600 wide Clear all is an icon button, so the title keeps
            // the room.
            expect(find.byTooltip('Clear all'), findsOneWidget);
          }

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
