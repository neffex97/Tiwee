import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_side_menu.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';

import 'helpers.dart';

const Size _tv = Size(1280, 720);

const Key _sideMenu = Key('app-shell-side-menu');
const Key _menuButton = Key('shell-menu-button');
const Key _drawer = Key('app-shell-drawer');

const List<String> _menuLabels = [
  'Home',
  'Saved',
  'Playlists',
  'Add playlist',
  'Parental control',
  'Sleep timer',
  'Settings',
];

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
  Future<void> refresh() async {}
}

class _CountryRepository implements ICountryRepository {
  @override
  Future<List<CountryEntity>> getCountries() async => const [
        CountryEntity(name: 'United States', code: 'US', flag: '🇺🇸'),
      ];

  @override
  Future<CountryEntity?> getCountryByCode(String countryCode) async => null;

  @override
  Future<void> refresh() async {}
}

class _CategoryRepository implements ICategoryRepository {
  @override
  Future<List<CategoryEntity>> getCategories() async => const [
        CategoryEntity(id: 'general', name: 'General'),
      ];

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  Future<void> refresh() async {}
}

Future<void> _pumpHome(
  WidgetTester tester, {
  Size size = _tv,
  TextScaler? textScaler,
  SharedPreferences? preferences,
}) async {
  setViewSize(tester, size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          preferences ?? await mockPreferences(),
        ),
        channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
        countryRepositoryProvider.overrideWithValue(_CountryRepository()),
        categoryRepositoryProvider.overrideWithValue(_CategoryRepository()),
        playlistRepositoryProvider.overrideWithValue(FakePlaylistRepository()),
      ],
      child: MaterialApp(
        builder: textScaler == null
            ? null
            : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
        home: const HomePage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AppDestination _destination(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomePage)))
        .read(appDestinationProvider);

double _menuWidth(WidgetTester tester) =>
    tester.getSize(find.byKey(_sideMenu)).width;

Finder _inMenu(Finder finder) =>
    find.descendant(of: find.byKey(_sideMenu), matching: finder);

Finder _menuItem(String name) => _inMenu(find.byKey(Key('menu-item-$name')));

int _visibleLabelCount() => _menuLabels
    .where((label) => _inMenu(find.text(label)).evaluate().isNotEmpty)
    .length;

bool _focusIsInside(Finder finder) {
  final focusedContext = FocusManager.instance.primaryFocus?.context;
  if (focusedContext == null) return false;
  final target = finder.evaluate().single;
  if (focusedContext == target) return true;
  var inside = false;
  focusedContext.visitAncestorElements((ancestor) {
    if (ancestor == target) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

/// The focus node of the first Home card.
FocusNode _firstCardFocus(WidgetTester tester) => Focus.of(
      tester.element(
        find.descendant(
          of: find.byType(FocusableTile).first,
          matching: find.byType(BigCardChannels),
        ),
      ),
    );

/// Tabs (keyboard mode) until the first Home card has focus.
Future<FocusNode> _tabToFirstCard(WidgetTester tester) async {
  final card = _firstCardFocus(tester);
  var steps = 0;
  while (!card.hasFocus && steps < 15) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    steps++;
  }
  expect(card.hasFocus, isTrue, reason: 'Tab never reached the first card');
  return card;
}

/// The menu item whose tile holds the primary focus, if any.
String? _focusedMenuItem(WidgetTester tester) {
  for (final item in const [
    'home',
    'saved',
    'playlists',
    'addPlaylist',
    'parental',
    'sleepTimer',
    'settings',
  ]) {
    final tile = _menuItem(item);
    if (tile.evaluate().isNotEmpty && _focusIsInside(tile)) return item;
  }
  return null;
}

const List<String> _menuItemNames = [
  'home',
  'saved',
  'playlists',
  'addPlaylist',
  'parental',
  'sleepTimer',
  'settings',
];

/// Presses Tab (or Shift+Tab) until the menu holds focus, then keeps going
/// and returns the entries visited, in order, until focus leaves the menu.
Future<List<String>> _traverseMenuByTab(
  WidgetTester tester, {
  required bool reverse,
}) async {
  Future<void> press() async {
    if (reverse) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (reverse) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
  }

  var steps = 0;
  while (_focusedMenuItem(tester) == null && steps < 40) {
    await press();
    steps++;
  }
  final visited = <String>[];
  while (_focusedMenuItem(tester) != null && visited.length < 12) {
    visited.add(_focusedMenuItem(tester)!);
    await press();
  }
  return visited;
}

void main() {
  group('AppSideMenu', () {
    testWidgets(
      'is shown at 874x402, 1280x720 and 599x400, not at 402x874',
      (tester) async {
        for (final size in const [Size(874, 402), _tv, Size(599, 400)]) {
          await _pumpHome(tester, size: size);
          expect(
            find.byKey(_sideMenu),
            findsOneWidget,
            reason: 'Expected the side menu at $size',
          );
          expect(find.byType(AppSideMenu), findsOneWidget);
          expect(find.byKey(_menuButton), findsNothing);
          expect(find.byKey(const Key('app-shell-navigation-rail')), findsNothing);
          expect(find.byType(NavigationRail), findsNothing);
        }

        await _pumpHome(tester, size: const Size(402, 874));
        expect(find.byKey(_sideMenu), findsNothing);
        expect(find.byKey(_menuButton), findsOneWidget);
      },
    );

    testWidgets('collapsed it is 72 wide with icons and tooltips, no labels', (
      tester,
    ) async {
      expect(kSideMenuCollapsedWidth, 72);
      expect(kSideMenuExpandedWidth, 256);
      for (final size in const [_tv, Size(874, 402)]) {
        await _pumpHome(tester, size: size);
        expect(tester.takeException(), isNull);
        expect(_menuWidth(tester), 72, reason: 'at $size');
        expect(_visibleLabelCount(), 0, reason: 'labels shown at $size');
        for (final label in _menuLabels) {
          expect(
            _inMenu(find.byTooltip(label)),
            findsOneWidget,
            reason: 'Missing tooltip $label at $size',
          );
        }
        // Icons are centred in the column.
        for (final item in const ['home', 'saved', 'settings']) {
          final icon = find.descendant(
            of: _menuItem(item),
            matching: find.byType(Icon),
          );
          expect(
            tester.getCenter(icon).dx,
            closeTo(36, 0.5),
            reason: '$item icon off centre at $size',
          );
        }
        // The body starts right of the reserved slot and its divider.
        expect(
          tester.getTopLeft(find.byType(Menu)).dx,
          greaterThanOrEqualTo(73),
        );
      }
    });

    testWidgets(
      'mouse hover expands it to 256 over the content without moving the body',
      (tester) async {
        await _pumpHome(tester);
        final bodyRect = tester.getRect(find.byType(Menu));

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: const Offset(900, 360));
        await tester.pumpAndSettle();
        expect(_menuWidth(tester), 72);

        await gesture.moveTo(tester.getCenter(find.byKey(_sideMenu)));
        await tester.pumpAndSettle();

        expect(_menuWidth(tester), 256);
        expect(_visibleLabelCount(), _menuLabels.length);
        expect(tester.getTopLeft(find.byType(Menu)), bodyRect.topLeft);
        expect(tester.getRect(find.byType(Menu)), bodyRect);
        expect(tester.takeException(), isNull);

        // Leaving the panel collapses it again.
        await gesture.moveTo(const Offset(900, 360));
        await tester.pumpAndSettle();
        expect(_menuWidth(tester), 72);
        expect(_visibleLabelCount(), 0);
      },
    );

    testWidgets(
      'keyboard: Left from the first card enters and expands the menu, Right returns to that card',
      (tester) async {
        await _pumpHome(tester);
        final card = await _tabToFirstCard(tester);
        expect(_menuWidth(tester), 72);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();

        expect(_focusIsInside(find.byKey(_sideMenu)), isTrue);
        // It lands on the current destination's entry, not on whichever
        // entry happens to be level with the card (an action such as Add
        // playlist would open a dialog on OK).
        expect(_focusedMenuItem(tester), 'home');
        expect(_menuWidth(tester), 256);
        expect(_visibleLabelCount(), _menuLabels.length);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();

        expect(card.hasPrimaryFocus, isTrue);
        expect(_focusIsInside(find.byKey(_sideMenu)), isFalse);
        expect(_menuWidth(tester), 72);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keyboard: the menu remembers its entry across Right/Left and a dialog',
      (tester) async {
        await _pumpHome(tester);
        await _tabToFirstCard(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), 'home');

        for (var i = 0; i < 3; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        expect(_focusedMenuItem(tester), 'addPlaylist');

        // Right then Left comes back to the same entry.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(_focusIsInside(find.byKey(_sideMenu)), isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), 'addPlaylist');

        // OK opens the dialog (the menu collapses behind it); closing it
        // gives focus back to Add playlist, expanded again.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
        expect(_menuWidth(tester), 72);

        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        // The tap switched to touch mode: back to the keyboard.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add-playlist-url-field')), findsNothing);
        expect(_focusedMenuItem(tester), 'addPlaylist');
        expect(_menuWidth(tester), 256);
      },
    );

    testWidgets(
      'keyboard: Left from the Saved grid lands on the Saved entry',
      (tester) async {
        await _pumpHome(
          tester,
          preferences: await mockPreferences({
            'favourite_channel_ids': ['Alpha'],
          }),
        );
        await tester.tap(_menuItem('saved'));
        await tester.pumpAndSettle();

        final tile = find.descendant(
          of: find.byType(SavedChannelsPage),
          matching: find.byType(FocusableTile),
        );
        expect(tile, findsOneWidget);
        var steps = 0;
        while (!_focusIsInside(tile) && steps < 15) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          steps++;
        }
        expect(_focusIsInside(tile), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), 'saved');
        expect(_menuWidth(tester), 256);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(_focusIsInside(tile), isTrue);
        expect(_menuWidth(tester), 72);
      },
    );

    testWidgets(
      'keyboard: arrows inside the menu reach Settings and Enter opens it',
      (tester) async {
        await _pumpHome(tester);
        await _tabToFirstCard(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), isNotNull);

        // Up stops at Home: it never leaves the menu.
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pumpAndSettle();
        }
        expect(_focusedMenuItem(tester), 'home');

        var downs = 0;
        while (_focusedMenuItem(tester) != 'settings' && downs < 10) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          downs++;
          expect(_focusIsInside(find.byKey(_sideMenu)), isTrue);
        }
        expect(_focusedMenuItem(tester), 'settings');
        expect(downs, 6);

        // Down at the bottom stays on Settings.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), 'settings');

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.byType(Setting), findsOneWidget);
        expect(_destination(tester), AppDestination.settings);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a touch tap selects Saved and leaves the menu collapsed', (
      tester,
    ) async {
      await _pumpHome(tester);

      await tester.tap(_menuItem('saved'));
      await tester.pump();
      expect(_menuWidth(tester), 72);
      await tester.pumpAndSettle();

      expect(_destination(tester), AppDestination.saved);
      expect(find.byType(SavedChannelsPage), findsOneWidget);
      expect(_menuWidth(tester), 72);
      expect(_visibleLabelCount(), 0);
    });

    testWidgets(
      'a touch tap after keyboard use collapses the menu even with focus inside',
      (tester) async {
        await _pumpHome(tester);
        await _tabToFirstCard(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(_menuWidth(tester), 256);

        await tester.tap(_menuItem('playlists'));
        await tester.pumpAndSettle();

        expect(_destination(tester), AppDestination.playlists);
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.touch,
        );
        expect(_menuWidth(tester), 72);
      },
    );

    testWidgets('Add playlist opens the add dialog', (tester) async {
      await _pumpHome(tester);

      await tester.tap(_menuItem('addPlaylist'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);
      expect(_menuWidth(tester), 72);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-playlist-url-field')), findsNothing);
      expect(_destination(tester), AppDestination.home);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '600x400 at text scale 2: no overflow collapsed or expanded, and the list scrolls',
      (tester) async {
        await _pumpHome(
          tester,
          size: const Size(600, 400),
          textScaler: const TextScaler.linear(2),
        );
        expect(tester.takeException(), isNull);
        expect(_menuWidth(tester), 72);

        final scrollable = _inMenu(find.byType(Scrollable));
        expect(scrollable, findsOneWidget);
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.maxScrollExtent, greaterThan(0));

        await tester.scrollUntilVisible(
          _menuItem('settings'),
          50,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));
        expect(_menuItem('settings').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: const Offset(400, 200));
        await gesture.moveTo(const Offset(30, 200));
        await tester.pumpAndSettle();
        expect(_menuWidth(tester), 256);
        expect(tester.takeException(), isNull);

        // Expanded, the labelled tiles are taller still: every label stays
        // reachable by scrolling down and back up, without overflow.
        final passes = [
          for (final label in _menuLabels) (label, 50.0),
          for (final label in _menuLabels.reversed) (label, -50.0),
        ];
        for (final (label, delta) in passes) {
          await tester.scrollUntilVisible(
            _inMenu(find.text(label)),
            delta,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          expect(_inMenu(find.text(label)).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'at $label');
        }
        expect(_menuWidth(tester), 256);
      },
    );

    testWidgets('shows a positive Saved badge', (tester) async {
      await _pumpHome(
        tester,
        preferences: await mockPreferences({
          'favourite_channel_ids': ['Alpha'],
        }),
      );

      final savedBadge = find.descendant(
        of: _menuItem('saved'),
        matching: find.byType(Badge),
      );
      expect(savedBadge, findsOneWidget);
      expect(
        find.descendant(of: savedBadge, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _menuItem('playlists'), matching: find.byType(Badge)),
        findsNothing,
      );
    });

    testWidgets(
      'Tab enters the menu first (expanded), then leaves it for the body (collapsed)',
      (tester) async {
        await _pumpHome(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(_focusedMenuItem(tester), 'home');
        expect(_menuWidth(tester), 256);

        var steps = 0;
        while (_focusIsInside(find.byKey(_sideMenu)) && steps < 10) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          steps++;
        }
        expect(steps, 7, reason: 'Tab should visit the seven entries once');
        expect(_focusIsInside(find.byType(Menu)), isTrue);
        expect(_menuWidth(tester), 72);
      },
    );

    for (final (destination, name) in const [
      (AppDestination.settings, 'Settings'),
      (AppDestination.saved, 'Saved'),
    ]) {
      for (final reverse in const [false, true]) {
        testWidgets(
          '${reverse ? 'Shift+Tab' : 'Tab'} visits all seven entries in order with $name selected',
          (tester) async {
            // A saved channel gives the Saved page something to focus.
            await _pumpHome(
              tester,
              preferences: await mockPreferences({
                'favourite_channel_ids': ['Alpha'],
              }),
            );
            ProviderScope.containerOf(
              tester.element(find.byType(HomePage)),
            ).read(appDestinationProvider.notifier).select(destination);
            await tester.pumpAndSettle();

            final visited = await _traverseMenuByTab(tester, reverse: reverse);

            expect(
              visited,
              reverse ? _menuItemNames.reversed.toList() : _menuItemNames,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('a mouse click on the content collapses a focused menu', (
      tester,
    ) async {
      await _pumpHome(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(_focusedMenuItem(tester), 'home');
      expect(_menuWidth(tester), 256);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      const emptyContent = Offset(1270, 715);
      await mouse.addPointer(location: emptyContent);
      await mouse.down(emptyContent);
      await mouse.up();
      await tester.pumpAndSettle();

      expect(_focusIsInside(find.byKey(_sideMenu)), isFalse);
      expect(_menuWidth(tester), 72);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a mouse click on a menu entry does not collapse it', (
      tester,
    ) async {
      await _pumpHome(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(900, 360));
      await mouse.moveTo(tester.getCenter(_menuItem('saved')));
      await tester.pumpAndSettle();
      expect(_menuWidth(tester), 256);

      await mouse.down(tester.getCenter(_menuItem('saved')));
      await mouse.up();
      await tester.pumpAndSettle();

      expect(_destination(tester), AppDestination.saved);
      expect(_menuWidth(tester), 256);
    });

    testWidgets(
      'long-pressing a collapsed entry away from its icon shows the label',
      (tester) async {
        await _pumpHome(tester);
        expect(find.text('Saved'), findsNothing);

        final tile = tester.getRect(_menuItem('saved'));
        // Right of the 24 px icon, in the tile's trailing padding.
        await tester.longPressAt(Offset(tile.right - 8, tile.center.dy));
        await tester.pumpAndSettle();

        // The tooltip text (it lives in the overlay, collapsed menu has no
        // label of its own).
        expect(find.text('Saved'), findsOneWidget);
        expect(_menuWidth(tester), 72);
        expect(_destination(tester), AppDestination.home);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Sleep timer sheet at 960x540 keeps Turn off tappable', (
      tester,
    ) async {
      await _pumpHome(tester, size: const Size(960, 540));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      container
          .read(sleepTimerProvider.notifier)
          .start(const Duration(minutes: 5));

      await tester.tap(_menuItem('sleepTimer'));
      await tester.pumpAndSettle();
      expect(find.text('Stop playback after'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final sheet = find.byType(BottomSheet);
      await tester.scrollUntilVisible(
        find.text('Turn off'),
        50,
        scrollable: find.descendant(
          of: sheet,
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Turn off').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(container.read(sleepTimerProvider).isActive, isFalse);
    });

    testWidgets(
      'resizing to the phone layout removes the menu and keeps the destination',
      (tester) async {
        await _pumpHome(tester);
        await tester.tap(_menuItem('saved'));
        await tester.pumpAndSettle();
        final savedState = tester.element(find.byType(SavedChannelsPage));

        tester.view.physicalSize = const Size(402, 874);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(_sideMenu), findsNothing);
        expect(find.byKey(_drawer), findsNothing);
        expect(find.byKey(_menuButton), findsOneWidget);
        expect(_destination(tester), AppDestination.saved);
        expect(tester.element(find.byType(SavedChannelsPage)), same(savedState));
      },
    );
  });
}
