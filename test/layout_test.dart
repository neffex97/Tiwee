import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/update_checker.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_shell.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';
import 'package:tiwee/presentation/widgets/setting/setting_card.dart';
import 'package:tiwee/presentation/widgets/tv_card.dart';

import 'helpers.dart';

/// A portrait phone, close to the iPhone 17 Pro logical size.
const Size _portrait = Size(402, 874);

/// The same phone on its side.
const Size _landscape = Size(874, 402);

/// The size a menu tile gets in portrait: half the padded width, square.
const Size _menuTile = Size(171, 171);

Future<void> _pumpAt(WidgetTester tester, Size size, Widget child) =>
    pumpApp(tester, child, surfaceSize: size);

ChannelEntity _channel(String id, String country) => ChannelEntity(
      id: id,
      name: id,
      altNames: const [],
      country: country,
      categories: const ['general'],
      isNsfw: false,
      streams: const [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
    );

class _FakeChannelRepository implements IChannelRepository {
  _FakeChannelRepository(this.channels);

  final List<ChannelEntity> channels;

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      channels;

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      channels;

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      channels;

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  Future<void> refresh() async {}
}

class _FakeCountryRepository implements ICountryRepository {
  @override
  Future<List<CountryEntity>> getCountries() async => const [
        CountryEntity(name: 'United States', code: 'US', flag: '🇺🇸'),
      ];

  @override
  Future<CountryEntity?> getCountryByCode(String countryCode) async => null;

  @override
  Future<void> refresh() async {}
}

class _FakeCategoryRepository implements ICategoryRepository {
  @override
  Future<List<CategoryEntity>> getCategories() async => const [
        CategoryEntity(id: 'general', name: 'General'),
      ];

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  Future<void> refresh() async {}
}

class _PendingUpdateChecker extends UpdateChecker {
  final Completer<UpdateStatus> _result = Completer<UpdateStatus>();

  @override
  Future<UpdateStatus> check({required String currentVersion}) =>
      _result.future;
}

void main() {
  group('HomePage navigation', () {
    Future<void> pumpHome(
      WidgetTester tester, {
      Size size = _portrait,
      DateTime Function()? now,
      FakePlaylistRepository? playlistRepository,
    }) async {
      setViewSize(tester, size);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            channelRepositoryProvider.overrideWithValue(
              _FakeChannelRepository([_channel('Alpha', 'US')]),
            ),
            categoryRepositoryProvider.overrideWithValue(
              _FakeCategoryRepository(),
            ),
            playlistRepositoryProvider.overrideWithValue(
              playlistRepository ?? FakePlaylistRepository(),
            ),
          ],
          child: MaterialApp(home: HomePage(now: now)),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<MethodCall> recordPlatformCalls(WidgetTester tester) {
      final platformCalls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return platformCalls;
    }

    testWidgets(
      'navigates from Home to Settings with an inert outgoing fade',
      (tester) async {
        await pumpHome(tester);

        expect(find.byType(Menu), findsOneWidget);
        expect(find.byType(Setting), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('app-shell-navigation-bar')),
            matching: find.text('Settings'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(Menu), findsOneWidget);
        expect(find.byType(Setting), findsOneWidget);

        final outgoingExcludeFocus = tester.widget<ExcludeFocus>(
          find
              .ancestor(
                of: find.byType(Menu),
                matching: find.byType(ExcludeFocus),
              )
              .first,
        );
        expect(outgoingExcludeFocus.excluding, isTrue);

        // Tabbing during the fade must never move focus into the outgoing Menu.
        final menuElement = tester.element(find.byType(Menu));
        for (var i = 0; i < 6; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final focusedContext = FocusManager.instance.primaryFocus?.context;
          if (focusedContext != null) {
            var insideMenu = false;
            focusedContext.visitAncestorElements((ancestor) {
              if (ancestor == menuElement) {
                insideMenu = true;
                return false;
              }
              return true;
            });
            expect(insideMenu, isFalse);
          }
        }

        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsNothing);
        expect(find.byType(Setting), findsOneWidget);
      },
    );

    testWidgets(
      'Back from Settings returns to Home without snackbar; Back twice on Home exits',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);

        await pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('app-shell-navigation-bar')),
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Setting), findsOneWidget);

        // Back from a non-Home destination returns to Home with no snackbar.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(Menu), findsOneWidget);
        expect(find.byType(Setting), findsNothing);
        expect(find.text('Press back again to exit Tiwee.'), findsNothing);
        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          isEmpty,
        );

        // First Back on Home shows exit snackbar.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Press back again to exit Tiwee.'), findsOneWidget);
        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          isEmpty,
        );

        // After 3 seconds, Back only re-shows the snackbar.
        currentTime = currentTime.add(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 3));
        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(find.text('Press back again to exit Tiwee.'), findsOneWidget);
        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          isEmpty,
        );

        // Second Back within 2 seconds invokes SystemNavigator.pop once.
        currentTime = currentTime.add(const Duration(seconds: 1));
        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'changing destination clears the exit-confirmation timer and hides the snackbar',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);

        await pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        // First Back on Home shows the exit snackbar and arms the timer.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Press back again to exit Tiwee.'), findsOneWidget);

        // Tapping another destination clears the timer and hides the snackbar.
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('app-shell-navigation-bar')),
            matching: find.text('Saved'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Press back again to exit Tiwee.'), findsNothing);

        // Returning to Home within 2 s must not inherit the old timer.
        currentTime = currentTime.add(const Duration(milliseconds: 500));
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('app-shell-navigation-bar')),
            matching: find.text('Home'),
          ),
        );
        await tester.pumpAndSettle();

        currentTime = currentTime.add(const Duration(milliseconds: 500));
        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(find.text('Press back again to exit Tiwee.'), findsOneWidget);
        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          isEmpty,
        );

        // A second Back within 2 s invokes SystemNavigator.pop once.
        currentTime = currentTime.add(const Duration(seconds: 1));
        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(
          platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'shows NavigationBar on compact and NavigationRail on medium/expanded',
      (tester) async {
        await pumpHome(tester);
        expect(
          find.byKey(const Key('app-shell-navigation-bar')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('app-shell-navigation-rail')),
          findsNothing,
        );

        await pumpHome(tester, size: const Size(874, 402));
        expect(find.byKey(const Key('app-shell-navigation-bar')), findsNothing);
        expect(
          find.byKey(const Key('app-shell-navigation-rail')),
          findsOneWidget,
        );

        await pumpHome(tester, size: const Size(1280, 720));
        expect(find.byKey(const Key('app-shell-navigation-bar')), findsNothing);
        final expandedRail = tester.widget<NavigationRail>(
          find.byKey(const Key('app-shell-navigation-rail')),
        );
        expect(expandedRail.extended, isTrue);
        expect(find.text('Settings'), findsOneWidget);
      },
    );

    testWidgets(
      'short windows (< 480 high) keep rail icon-only with tooltips at all widths',
      (tester) async {
        for (final size in const [Size(874, 402), Size(1920, 400)]) {
          await pumpHome(tester, size: size);

          final rail = tester.widget<NavigationRail>(
            find.byKey(const Key('app-shell-navigation-rail')),
          );
          expect(rail.labelType, NavigationRailLabelType.none);
          expect(rail.extended, isFalse);

          for (final destination in AppDestination.values) {
            expect(
              find.descendant(
                of: find.byKey(const Key('app-shell-navigation-rail')),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Tooltip && widget.message == destination.label,
                ),
              ),
              findsOneWidget,
              reason: 'Missing tooltip for ${destination.label} at $size',
            );
          }
        }
      },
    );

    testWidgets(
      'resizing across 500 -> 900 -> 1300 -> 500 preserves destination, state, scroll offset, and focus',
      (tester) async {
        // Keep height > width so Menu's existing OrientationBuilder stays
        // vertical while crossing shell breakpoints.
        await pumpHome(tester, size: const Size(500, 1400));

        await tester.drag(find.byType(GridView), const Offset(0, -250));
        await tester.pumpAndSettle();

        final initialState = tester.state(find.byType(Menu));
        final scrollable = tester.state<ScrollableState>(
          find.byType(Scrollable),
        );
        final initialOffset = scrollable.position.pixels;
        expect(initialOffset, greaterThan(0));

        for (final width in const [900.0, 1300.0, 500.0]) {
          tester.view.physicalSize = Size(width, 1400);
          await tester.pump();

          expect(tester.state(find.byType(Menu)), same(initialState));
          expect(
            tester
                .state<ScrollableState>(find.byType(Scrollable))
                .position
                .pixels,
            initialOffset,
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(HomePage)),
          );
          expect(container.read(appDestinationProvider), AppDestination.home);
        }

        // Verify selected non-Home destination and keyboard focus also survive.
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('app-shell-navigation-bar')),
            matching: find.text('Playlists'),
          ),
        );
        await tester.pumpAndSettle();

        final addButtonFinder = find.widgetWithText(
          FilledButton,
          'Add playlist',
        );
        final addButtonFocus = Focus.of(tester.element(addButtonFinder));
        while (!addButtonFocus.hasFocus) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        final focusedNode = FocusManager.instance.primaryFocus;
        expect(focusedNode, isNotNull);
        expect(addButtonFocus.hasFocus, isTrue);

        for (final width in const [900.0, 1300.0, 500.0]) {
          tester.view.physicalSize = Size(width, 1400);
          await tester.pump();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(HomePage)),
          );
          expect(
            container.read(appDestinationProvider),
            AppDestination.playlists,
          );
          expect(FocusManager.instance.primaryFocus, same(focusedNode));
          expect(focusedNode!.hasFocus, isTrue);
        }
      },
    );

    testWidgets('pushed route Back pops only that route', (tester) async {
      await pumpHome(tester);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('app-shell-navigation-bar')),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Parental'));
      await tester.pumpAndSettle();
      expect(find.byType(ParentalControlPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(ParentalControlPage), findsNothing);
      expect(find.byType(Setting), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      expect(container.read(appDestinationProvider), AppDestination.settings);
    });

    testWidgets(
      'Saved destination shows embedded SavedChannelsPage without back arrow and Back returns Home',
      (tester) async {
        setViewSize(tester, _portrait);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(
                await mockPreferences({
                  'favourite_channel_ids': ['Alpha'],
                }),
              ),
              channelRepositoryProvider.overrideWithValue(
                _FakeChannelRepository([_channel('Alpha', 'US')]),
              ),
              categoryRepositoryProvider.overrideWithValue(
                _FakeCategoryRepository(),
              ),
              playlistRepositoryProvider.overrideWithValue(
                FakePlaylistRepository(),
              ),
            ],
            child: const MaterialApp(home: HomePage()),
          ),
        );
        await tester.pumpAndSettle();

        final navBar = find.byKey(const Key('app-shell-navigation-bar'));
        expect(
          find.descendant(of: navBar, matching: find.text('1')),
          findsOneWidget,
        );

        await tester.tap(
          find.descendant(of: navBar, matching: find.text('Saved')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SavedChannelsPage), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(find.text('Saved shows'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsOneWidget);
        expect(find.byType(SavedChannelsPage), findsNothing);
      },
    );

    testWidgets(
      'notched phone keeps bottom bar flush with bottom and insets body top >= 47 without double bottom padding',
      (tester) async {
        setViewSize(tester, _portrait);
        tester.view
          ..padding = const FakeViewPadding(top: 47, bottom: 34)
          ..viewPadding = const FakeViewPadding(top: 47, bottom: 34);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(
                await mockPreferences(),
              ),
              channelRepositoryProvider.overrideWithValue(
                _FakeChannelRepository([_channel('Alpha', 'US')]),
              ),
              categoryRepositoryProvider.overrideWithValue(
                _FakeCategoryRepository(),
              ),
              playlistRepositoryProvider.overrideWithValue(
                FakePlaylistRepository(),
              ),
            ],
            child: const MaterialApp(home: HomePage()),
          ),
        );
        await tester.pumpAndSettle();

        final barRect = tester.getRect(
          find.byKey(const Key('app-shell-navigation-bar')),
        );
        final menuRect = tester.getRect(find.byType(Menu));

        expect(barRect.bottom, _portrait.height);
        expect(menuRect.top, greaterThanOrEqualTo(47));
        expect(menuRect.bottom, lessThanOrEqualTo(barRect.top));
      },
    );

    testWidgets(
      'navigation rail respects system safe area on landscape cutout and portrait tablet',
      (tester) async {
        tester.view
          ..padding = const FakeViewPadding(
            left: 47,
            right: 47,
            bottom: 21,
          )
          ..viewPadding = const FakeViewPadding(
            left: 47,
            right: 47,
            bottom: 21,
          );
        await pumpHome(tester, size: _landscape);

        final railRect = tester.getRect(
          find.byKey(const Key('app-shell-navigation-rail')),
        );
        final dividerWidth = tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(AppShell),
                    matching: find.byType(VerticalDivider),
                  )
                  .first,
            )
            .width;
        final bodyRect = tester.getRect(find.byType(Menu));

        expect(railRect.left, greaterThanOrEqualTo(47));
        expect(railRect.bottom, lessThanOrEqualTo(_landscape.height - 21));
        expect(
          bodyRect.left,
          greaterThanOrEqualTo(railRect.right + dividerWidth),
        );

        tester.view
          ..padding = const FakeViewPadding(top: 24)
          ..viewPadding = const FakeViewPadding(top: 24);
        await pumpHome(tester, size: const Size(768, 1024));

        final tabletRailRect = tester.getRect(
          find.byKey(const Key('app-shell-navigation-rail')),
        );
        expect(tabletRailRect.top, greaterThanOrEqualTo(24));
      },
    );

    testWidgets('Tab traversal visits navigation before body content', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(1280, 720));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      final focused = FocusManager.instance.primaryFocus?.context;
      expect(focused, isNotNull);
      final railElement = tester.element(
        find.byKey(const Key('app-shell-navigation-rail')),
      );
      var inRail = false;
      focused!.visitAncestorElements((ancestor) {
        if (ancestor == railElement) {
          inRail = true;
          return false;
        }
        return true;
      });
      expect(inRail, isTrue);
    });
  });

  group('BigCardChannels', () {
    // A five-digit count used to overflow the tile by 21 logical pixels and
    // paint the debug stripe across the card.
    testWidgets('fits a five-digit channel count in a portrait tile', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _portrait,
        Center(
          child: SizedBox.fromSize(
            size: _menuTile,
            child: BigCardChannels(
              icon: Assets.icons.tv,
              text: 'Live Tv',
              channelsCount: 10469,
              isLiveCard: true,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('10,469 Channels'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
    });

    testWidgets('fits the longest category name', (tester) async {
      await _pumpAt(
        tester,
        _portrait,
        Center(
          child: SizedBox.fromSize(
            size: _menuTile,
            child: BigCardChannels(
              icon: Assets.icons.entertainment,
              text: 'Entertainment',
              channelsCount: 1234,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('marks an empty group with a grey dot', (tester) async {
      await _pumpAt(
        tester,
        _portrait,
        Center(
          child: SizedBox.fromSize(
            size: _menuTile,
            child: BigCardChannels(
              icon: Assets.icons.shop,
              text: 'Shop',
              channelsCount: 0,
            ),
          ),
        ),
      );

      expect(find.text('0 Channels'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Setting', () {
    // The old grid mixed 2- and 6-cell-wide tiles into a 3-column staggered
    // grid, so several tiles were never placed and never appeared on screen.
    testWidgets('shows every tile in portrait', (tester) async {
      await _pumpAt(tester, _portrait, const Setting());

      for (final label in [
        'Toggle theme',
        'Sleep timer',
        'Parental',
        'Control',
        'Check for update',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$label is missing');
      }
      expect(find.text('Saved show'), findsNothing);
      expect(find.text('Playlists'), findsNothing);

      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out without overflow in landscape', (tester) async {
      await _pumpAt(tester, const Size(874, 402), const Setting());

      final grid = tester.widget<GridView>(
        find.byKey(const Key('settings-landscape-grid')),
      );
      final firstCardSize = tester.getSize(find.byType(SettingCard).first);

      expect(grid.scrollDirection, Axis.horizontal);
      expect(firstCardSize.width, closeTo(firstCardSize.height, 0.01));

      await tester.drag(
        find.byKey(const Key('settings-landscape-grid')),
        const Offset(-900, 0),
      );
      await tester.pumpAndSettle();

      final utilityCard = find.byKey(
        const Key('settings-landscape-utility-card'),
      );
      expect(utilityCard, findsOneWidget);
      expect(
        find.descendant(of: utilityCard, matching: find.text('Telegram')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: utilityCard, matching: find.text('GitHub')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: utilityCard,
          matching: find.text('Check for update'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('uses the home loader while checking for updates', (
      tester,
    ) async {
      setViewSize(tester, _portrait);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            appVersionProvider.overrideWith((ref) async => '1.0.0'),
            updateCheckerProvider.overrideWithValue(_PendingUpdateChecker()),
          ],
          child: const MaterialApp(home: Setting()),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Check for update'));
      await tester.pump();
      await tester.pump();

      final loader = tester.widget<LottieBuilder>(
        find.byKey(const Key('update-check-loader')),
      );

      expect(
        (loader.lottie as AssetLottie).assetName,
        'assets/animation/loading.json',
      );
    });
  });

  group('SavedChannelsPage', () {
    testWidgets('explains how to save when nothing is saved yet', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SavedChannelsPage(),
        surfaceSize: _portrait,
        wrapInScaffold: false,
      );

      expect(find.text('Nothing saved yet'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lists saved channels and offers to clear them', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const SavedChannelsPage(),
        surfaceSize: _portrait,
        wrapInScaffold: false,
        preferences: await mockPreferences({
          'favourite_channel_ids': ['Alpha.us'],
        }),
      );

      expect(find.text('Clear all'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ParentalControlPage', () {
    testWidgets('offers the switch and PIN setup', (tester) async {
      await pumpApp(
        tester,
        const ParentalControlPage(),
        surfaceSize: _portrait,
        wrapInScaffold: false,
      );

      expect(find.text('Show adult channels'), findsOneWidget);
      expect(
        find.text('Adult channels are hidden everywhere.'),
        findsOneWidget,
      );
      expect(find.text('Set a PIN'), findsOneWidget);
      expect(find.text('Remove PIN'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('offers to remove an existing PIN', (tester) async {
      await pumpApp(
        tester,
        const ParentalControlPage(),
        surfaceSize: _portrait,
        wrapInScaffold: false,
        preferences: await mockPreferences({'parental_pin': '1234'}),
      );

      expect(find.text('Change PIN'), findsOneWidget);
      expect(find.text('Remove PIN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ParentalControlPage PIN dialog', () {
    // The controller was disposed in showDialog().whenComplete, which fires
    // while the route is still animating out and rebuilding the TextField.
    testWidgets('survives setting a PIN', (tester) async {
      await _pumpAt(tester, _portrait, const ParentalControlPage());

      await tester.tap(find.text('Set a PIN'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Remove PIN'), findsOneWidget);
    });

    testWidgets('survives cancelling the dialog', (tester) async {
      await _pumpAt(tester, _portrait, const ParentalControlPage());

      await tester.tap(find.text('Set a PIN'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('SortedByCategoryPage', () {
    Future<void> pumpCategory(WidgetTester tester, Size size) async {
      setViewSize(tester, size);

      final channels = [
        _channel('Animax Asia', 'SG'),
        _channel('Cartoon Network', 'US'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            channelRepositoryProvider.overrideWithValue(
              _FakeChannelRepository(channels),
            ),
          ],
          child: MaterialApp(
            home: SortedByCategoryPage(
              categoryId: 'general',
              categoryTitle: 'Animation',
              preloadedChannels: channels,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    // Portrait used to squeeze the landscape layout sideways: the artwork got
    // a ~90pt column and only five channels fitted down a tall screen.
    testWidgets('shows the channel grid in portrait', (tester) async {
      await pumpCategory(tester, _portrait);

      expect(tester.takeException(), isNull);
      expect(find.byType(ChannelGrid), findsOneWidget);
      expect(find.byType(TvCard), findsNWidgets(2));
      expect(find.text('Animax Asia'), findsOneWidget);
    });

    // The carousel is landscape-only now, but it still has to survive the
    // AspectRatio(1/5) bug: that took the width from the available height and
    // squeezed every row to ~65pt, rendering names at zero width.
    testWidgets('keeps the preview and carousel in landscape', (tester) async {
      await pumpCategory(tester, _landscape);

      expect(tester.takeException(), isNull);
      expect(find.byType(ChannelGrid), findsNothing);
      // .first because the carousel loops, so it builds each row more than
      // once.
      expect(
        tester.getSize(find.text('Animax Asia').first).width,
        greaterThan(60),
        reason: 'the name column was collapsing to zero width',
      );
    });
  });

  group('SortedByCountryPage', () {
    // The country name and channel count used to render inside a ~68pt
    // carousel slot, which clipped every name to "Uni…", wrapped the count
    // over three lines and overflowed the row.
    testWidgets('shows the full country name and count in portrait', (
      tester,
    ) async {
      setViewSize(tester, _portrait);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            channelRepositoryProvider.overrideWithValue(
              _FakeChannelRepository([
                for (var i = 0; i < 1797; i++) _channel('Channel$i', 'US'),
              ]),
            ),
            countryRepositoryProvider.overrideWithValue(
              _FakeCountryRepository(),
            ),
          ],
          child: const MaterialApp(
            home: SortedByCountryPage(allChannelsCount: 10469),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('United States'), findsOneWidget);
      expect(find.text('1,797 channels'), findsOneWidget);
      expect(find.text('10,469'), findsOneWidget, reason: 'the All card count');
      expect(tester.takeException(), isNull);
    });
  });
}
