import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:line_icons/line_icons.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/update_checker.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/player.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';
import 'package:tiwee/presentation/widgets/setting/setting_card.dart';
import 'package:tiwee/presentation/widgets/sorted_by_category_widget/fav_all_card.dart';
import 'package:tiwee/presentation/widgets/tv_card.dart';

import 'helpers.dart';

/// A portrait phone, close to the iPhone 17 Pro logical size.
const Size _portrait = Size(402, 874);

/// The same phone on its side.
const Size _landscape = Size(874, 402);

/// The size a menu tile gets in portrait: half the padded width, square.
const Size _menuTile = Size(171, 171);

const List<Size> _reviewSizes = [
  Size(320, 568),
  Size(402, 874),
  Size(874, 402),
  Size(568, 320),
  Size(768, 1024),
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
];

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

class _PushCountingObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) {
      pushCount++;
    }
  }
}

void main() {
  group('HomePage navigation', () {
    Future<void> pumpHome(
      WidgetTester tester, {
      Size size = _portrait,
      DateTime Function()? now,
      FakePlaylistRepository? playlistRepository,
      SharedPreferences? preferences,
      List<ChannelEntity>? channels,
      TextScaler? textScaler,
    }) async {
      setViewSize(tester, size);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              preferences ?? await mockPreferences(),
            ),
            channelRepositoryProvider.overrideWithValue(
              _FakeChannelRepository(channels ?? [_channel('Alpha', 'US')]),
            ),
            countryRepositoryProvider.overrideWithValue(
              _FakeCountryRepository(),
            ),
            categoryRepositoryProvider.overrideWithValue(
              _FakeCategoryRepository(),
            ),
            playlistRepositoryProvider.overrideWithValue(
              playlistRepository ?? FakePlaylistRepository(),
            ),
          ],
          child: MaterialApp(
            builder: textScaler == null
                ? null
                : (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: textScaler),
                      child: child!,
                    ),
            home: HomePage(now: now),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Back from Settings returns to Home without snackbar; Back twice on Home exits',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);

        await pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        await tapHomeShortcut(tester, 'settings');
        await tester.pumpAndSettle();
        expect(find.byType(Setting), findsOneWidget);

        // Back from a page over Home returns to Home with no snackbar.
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
      'opening a page clears the exit-confirmation timer and hides the snackbar',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);

        await pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        // First Back on Home shows the exit snackbar and arms the timer.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Press back again to exit Tiwee.'), findsOneWidget);

        // Opening another page clears the timer and hides the snackbar.
        await tapHomeShortcut(tester, 'saved');
        await tester.pumpAndSettle();
        expect(find.text('Press back again to exit Tiwee.'), findsNothing);

        // Returning to Home (drawer > Home) within 2 s must not inherit the
        // old timer.
        currentTime = currentTime.add(const Duration(milliseconds: 500));
        await tester.tap(find.byKey(const Key('top-bar-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('menu-item-home')));
        await tester.pumpAndSettle();
        expect(find.byType(SavedChannelsPage), findsNothing);
        expect(find.byType(Menu), findsOneWidget);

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

    testWidgets('pushed route Back pops only that route', (tester) async {
      await pumpHome(tester);

      await tapHomeShortcut(tester, 'settings');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Parental'));
      await tester.pumpAndSettle();
      expect(find.byType(ParentalControlPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(ParentalControlPage), findsNothing);
      expect(find.byType(Setting), findsOneWidget);
      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets(
      'Saved from the drawer shows SavedChannelsPage under the top bar without back arrow and Back returns Home',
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

        await tester.tap(find.byKey(const Key('top-bar-menu')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app-drawer')), findsOneWidget);
        final savedBadge = find.descendant(
          of: find.byKey(const Key('menu-item-saved')),
          matching: find.byType(Badge),
        );
        expect(savedBadge, findsOneWidget);
        expect(
          find.descendant(of: savedBadge, matching: find.text('1')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('menu-item-saved')));
        await tester.pumpAndSettle();

        expect(find.byType(SavedChannelsPage), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(
          find.descendant(
            of: find.byType(SavedChannelsPage),
            matching: find.byKey(const Key('top-bar-menu')),
          ),
          findsOneWidget,
        );
        expect(find.text('Saved shows'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsOneWidget);
        expect(find.byType(SavedChannelsPage), findsNothing);
      },
    );

    testWidgets(
      'notched phone without a bottom bar insets the body top >= 47 and the grid end clears the bottom 34',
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

        final menuRect = tester.getRect(find.byType(Menu));

        expect(find.byType(NavigationBar), findsNothing);
        expect(menuRect.top, greaterThanOrEqualTo(47));
        // The body runs to the screen bottom (the grid scrolls through the home
        // indicator area) and the grid's own end padding clears the inset once,
        // not twice: the 10px page padding, the 20px gap and the 34px inset.
        expect(menuRect.bottom, _portrait.height);
        final gridPadding = tester
            .widget<GridView>(find.byType(GridView))
            .padding!
            .resolve(TextDirection.ltr);
        expect(gridPadding.bottom, 10 + 20 + 34);
      },
    );

    testWidgets(
      'full HomePage has no overflow across review sizes and short wide windows at 1.0 and 1.5 text scale',
      (tester) async {
        for (final size in [..._reviewSizes, const Size(1920, 400)]) {
          for (final scale in const [1.0, 1.5]) {
            await pumpHome(
              tester,
              size: size,
              textScaler: TextScaler.linear(scale),
            );
            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow on HomePage at $size scale $scale',
            );
          }
        }
      },
    );

    testWidgets(
      'Menu shows 2 columns at compact widths (320, 402, 568, 599) capped <= 230, >= 3 at 600, >= 4 at 1280 capped <= 220',
      (tester) async {
        Future<Set<double>> cardColumns(Size size) async {
          await pumpHome(tester, size: size);
          final cards = tester.widgetList<BigCardChannels>(
            find.byType(BigCardChannels),
          );
          final xs = <double>{};
          for (var i = 0; i < cards.length; i++) {
            final finder = find.byType(BigCardChannels).at(i);
            final rect = tester.getRect(finder);
            if (size.width < 600) {
              expect(
                rect.width,
                lessThanOrEqualTo(230),
                reason: 'Card $i wider than 230 at compact $size',
              );
            } else {
              expect(
                rect.width,
                lessThanOrEqualTo(220),
                reason: 'Card $i wider than 220 at $size',
              );
            }
            xs.add(double.parse(rect.left.toStringAsFixed(1)));
          }
          return xs;
        }

        expect(await cardColumns(const Size(320, 568)), hasLength(2));
        expect(await cardColumns(const Size(402, 874)), hasLength(2));
        expect(await cardColumns(const Size(568, 320)), hasLength(2));
        expect(await cardColumns(const Size(599, 900)), hasLength(2));
        expect(
          await cardColumns(const Size(600, 900)),
          hasLength(greaterThanOrEqualTo(3)),
        );
        expect(
          await cardColumns(const Size(1280, 720)),
          hasLength(greaterThanOrEqualTo(4)),
        );
      },
    );

    testWidgets(
      'short windows cap Menu first card height within GridView viewport height',
      (tester) async {
        for (final size in const [
          Size(568, 320),
          Size(874, 402),
          Size(1920, 400),
        ]) {
          await pumpHome(tester, size: size);
          final gridRect = tester.getRect(find.byType(GridView));
          final firstCardRect = tester.getRect(
            find.byType(BigCardChannels).first,
          );
          expect(
            firstCardRect.height,
            lessThanOrEqualTo(gridRect.height),
            reason:
                'First card height ${firstCardRect.height} exceeds grid viewport ${gridRect.height} at $size',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'at 568x320, Tab into Menu and ArrowDown to last card keeps each focused tile inside GridView',
      (tester) async {
        await pumpHome(tester, size: const Size(568, 320));

        // The shortcut chips come first on phones: start from the cards.
        final firstTileFinder = find
            .descendant(
              of: find.byType(Menu),
              matching: find.byType(FocusableTile),
            )
            .first;
        final firstTileFocus = Focus.of(
          tester.element(
            find.descendant(
              of: firstTileFinder,
              matching: find.byType(BigCardChannels),
            ),
          ),
        );
        var tabSteps = 0;
        while (!firstTileFocus.hasFocus && tabSteps < 12) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          tabSteps++;
        }
        expect(firstTileFocus.hasFocus, isTrue);

        final gridRect = tester.getRect(find.byType(GridView));

        bool isLastCardFocused() {
          final focusedNode = FocusManager.instance.primaryFocus;
          if (focusedNode == null) return false;
          final tileFinder = find.ancestor(
            of: find.byElementPredicate((e) => e == focusedNode.context),
            matching: find.byType(FocusableTile),
          );
          if (tileFinder.evaluate().isEmpty) return false;
          return find
              .descendant(of: tileFinder, matching: find.text('Shop'))
              .evaluate()
              .isNotEmpty;
        }

        var downSteps = 0;
        while (!isLastCardFocused() && downSteps < 15) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          downSteps++;

          final focusedNode = FocusManager.instance.primaryFocus;
          expect(focusedNode, isNotNull);
          final focusedTileFinder = find.ancestor(
            of: find.byElementPredicate((e) => e == focusedNode!.context),
            matching: find.byType(FocusableTile),
          );
          expect(focusedTileFinder, findsOneWidget);

          final tileRect = tester.getRect(focusedTileFinder);
          expect(
            tileRect.top,
            greaterThanOrEqualTo(gridRect.top - 1.0),
            reason:
                'Step $downSteps tile top ${tileRect.top} < ${gridRect.top}',
          );
          expect(
            tileRect.bottom,
            lessThanOrEqualTo(gridRect.bottom + 1.0),
            reason:
                'Step $downSteps tile bottom ${tileRect.bottom} > ${gridRect.bottom}',
          );
        }

        expect(isLastCardFocused(), isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keyboard Tab into Menu, Enter opens Live Tv once, arrows traverse and scroll grid into view',
      (tester) async {
        await pumpHome(tester, size: const Size(1280, 720));

        // Tab through the top bar into the first Menu FocusableTile.
        final cardTiles = find.descendant(
          of: find.byType(Menu),
          matching: find.byType(FocusableTile),
        );
        final firstTileFinder = cardTiles.first;
        final firstTileFocus = Focus.of(
          tester.element(
            find.descendant(
              of: firstTileFinder,
              matching: find.byType(BigCardChannels),
            ),
          ),
        );
        var steps = 0;
        while (!firstTileFocus.hasFocus && steps < 12) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          steps++;
        }
        expect(firstTileFocus.hasFocus, isTrue);

        // ArrowRight moves focus to the next card in the first row.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        final secondTileFocus = Focus.of(
          tester.element(
            find.descendant(
              of: cardTiles.at(1),
              matching: find.byType(BigCardChannels),
            ),
          ),
        );
        expect(secondTileFocus.hasFocus, isTrue);
        final firstRect = tester.getRect(firstTileFinder);
        final secondRect = tester.getRect(cardTiles.at(1));
        expect(secondRect.top, closeTo(firstRect.top, 0.1));
        expect(secondRect.left, greaterThan(firstRect.left));

        // ArrowLeft returns to the first card, then ArrowDown moves to row below.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(firstTileFocus.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        final focusedAfterDown = FocusManager.instance.primaryFocus;
        expect(focusedAfterDown, isNotNull);
        final downRect = tester.getRect(
          find.byElementPredicate(
            (e) => e == focusedAfterDown!.context,
          ),
        );
        expect(downRect.left, closeTo(firstRect.left, 0.1));
        expect(downRect.top, greaterThan(firstRect.top));

        // Repeated ArrowDown scrolls the Menu grid so off-screen cards enter viewport.
        final gridRect = tester.getRect(find.byType(GridView));
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        final scrolledNode = FocusManager.instance.primaryFocus!;
        final scrolledCardFinder = find.ancestor(
          of: find.byElementPredicate((e) => e == scrolledNode.context),
          matching: find.byType(FocusableTile),
        );
        final scrolledRect = tester.getRect(scrolledCardFinder);
        expect(scrolledRect.top, greaterThanOrEqualTo(gridRect.top - 0.5));
        expect(scrolledRect.bottom, lessThanOrEqualTo(gridRect.bottom + 0.5));

        // ArrowUp walks back to the first card, then Enter on it opens Live
        // Tv once. Stop there: one more Up leaves the grid for the top bar.
        var ups = 0;
        while (!firstTileFocus.hasFocus && ups < 5) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pumpAndSettle();
          ups++;
        }
        expect(firstTileFocus.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(SortedByCountryPage), findsOneWidget);
      },
    );

    testWidgets(
      'ArrowDown in Saved ChannelGrid scrolls off-screen tiles fully into view',
      (tester) async {
        final channels = List<ChannelEntity>.generate(
          45,
          (i) => _channel('Channel $i', 'US'),
        );
        final prefs = await mockPreferences({
          'favourite_channel_ids': [for (final c in channels) c.id],
        });

        await pumpHome(
          tester,
          size: const Size(1280, 720),
          preferences: prefs,
          channels: channels,
        );

        await tapHomeShortcut(tester, 'saved');
        await tester.pumpAndSettle();

        expect(find.byType(ChannelGrid), findsOneWidget);
        final firstTile = find
            .descendant(
              of: find.byType(ChannelGrid),
              matching: find.byType(FocusableTile),
            )
            .first;
        var steps = 0;
        while (FocusManager.instance.primaryFocus == null && steps < 15 ||
            (FocusManager.instance.primaryFocus != null &&
                find
                    .descendant(
                      of: firstTile,
                      matching: find.byElementPredicate(
                        (e) => e == FocusManager.instance.primaryFocus!.context,
                      ),
                    )
                    .evaluate()
                    .isEmpty &&
                steps < 15)) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          steps++;
        }

        final gridRect = tester.getRect(find.byType(ChannelGrid));
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          final node = FocusManager.instance.primaryFocus;
          expect(node, isNotNull);
          final tileRect = tester.getRect(
            find.byElementPredicate((e) => e == node!.context),
          );
          expect(tileRect.top, greaterThanOrEqualTo(gridRect.top - 0.5));
          expect(tileRect.bottom, lessThanOrEqualTo(gridRect.bottom + 0.5));
        }
      },
    );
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

    testWidgets(
      'has no overflow across review sizes at 1.0 and 1.5 text scale and caps width at 720',
      (tester) async {
        for (final size in _reviewSizes) {
          for (final scale in const [1.0, 1.5]) {
            setViewSize(tester, size);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(
                    await mockPreferences(),
                  ),
                ],
                child: MaterialApp(
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: child!,
                  ),
                  home: const Scaffold(body: Setting()),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 400));

            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow on Setting at $size scale $scale',
            );
          }
        }

        // Unmount the single-override scope before pumpApp installs its own
        // ProviderScope with a different override count.
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpAt(tester, const Size(1920, 1080), const Setting());
        final scrollRect = tester.getRect(find.byType(SingleChildScrollView));
        expect(scrollRect.width, lessThanOrEqualTo(720));
        expect(find.byType(SettingCard), findsNWidgets(7));
        expect(find.text('Check for update'), findsOneWidget);
      },
    );

    testWidgets('fits an iPhone in landscape without scrolling', (
      tester,
    ) async {
      // Room for the notch at both sides and the home bar below.
      tester.view.padding = const FakeViewPadding(
        left: 62,
        right: 62,
        bottom: 21,
      );
      addTearDown(tester.view.resetPadding);
      await _pumpAt(tester, const Size(874, 402), const SettingsPage());

      final position =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(position.maxScrollExtent, 0);
    });

    testWidgets('puts the small link tiles right of Parental Control', (
      tester,
    ) async {
      Rect tileAround(Finder child) => tester.getRect(
            find.ancestor(of: child, matching: find.byType(SettingCard)),
          );

      for (final size in const [
        Size(402, 874),
        Size(600, 960),
        Size(874, 402),
        Size(1920, 1080),
      ]) {
        await _pumpAt(tester, size, const Setting());

        final parental = tileAround(find.text('Parental'));
        final telegram = tileAround(find.byIcon(LineIcons.telegram));
        final github = tileAround(find.byIcon(LineIcons.github));
        for (final link in [telegram, github]) {
          expect(link.left, closeTo(parental.right + 8, 0.1), reason: '$size');
          expect(link.height, lessThan(parental.height / 2), reason: '$size');
        }
        expect(telegram.top, closeTo(parental.top, 0.1), reason: '$size');
        expect(github.bottom, closeTo(parental.bottom, 0.1), reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
        await tester.pumpWidget(const SizedBox.shrink());
      }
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
      // Below 600 wide Clear all is an icon button with this tooltip.
      expect(find.byTooltip('Clear all'), findsNothing);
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

      expect(find.byTooltip('Clear all'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('caps saved channel grid width at 840 at 1920x1080', (
      tester,
    ) async {
      setViewSize(tester, const Size(1920, 1080));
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
          ],
          child: const MaterialApp(home: SavedChannelsPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getRect(find.byType(ChannelGrid)).width,
        lessThanOrEqualTo(840),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('PlaylistsPage', () {
    testWidgets('caps playlist list width at 840 at 1920x1080', (
      tester,
    ) async {
      final repo = FakePlaylistRepository(
        initialPlaylists: [
          Playlist(
            id: 'p1',
            name: 'My List',
            url: 'https://example.com/list.m3u',
            addedAt: DateTime.utc(2026, 12, 5, 10),
            updatedAt: DateTime.utc(2026, 12, 5, 12),
            channelCount: 5,
          ),
        ],
      );
      await pumpApp(
        tester,
        const PlaylistsPage(),
        surfaceSize: const Size(1920, 1080),
        playlistRepository: repo,
        wrapInScaffold: false,
      );

      expect(
        tester.getRect(find.byType(ListView)).width,
        lessThanOrEqualTo(840),
      );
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
    Future<void> pumpCategory(
      WidgetTester tester,
      Size size, {
      List<NavigatorObserver> navigatorObservers = const [],
      List<ChannelEntity>? channelsOverride,
    }) async {
      setViewSize(tester, size);

      final channels = channelsOverride ??
          [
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
            navigatorObservers: navigatorObservers,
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

    testWidgets(
      'landscape channel rows use FocusableTile and Enter pushes player route once',
      (tester) async {
        final previousPlatform = BetterPlayerPlatform.instance;
        final fakePlatform = _FakeBetterPlayerPlatform();
        BetterPlayerPlatform.instance = fakePlatform;
        addTearDown(() => BetterPlayerPlatform.instance = previousPlatform);

        final observer = _PushCountingObserver();
        const mp4Channels = [
          ChannelEntity(
            id: 'Animax Asia',
            name: 'Animax Asia',
            altNames: [],
            country: 'SG',
            categories: ['general'],
            isNsfw: false,
            streams: [StreamEntity(url: 'https://a/live.mp4', title: 'a')],
          ),
          ChannelEntity(
            id: 'Cartoon Network',
            name: 'Cartoon Network',
            altNames: [],
            country: 'US',
            categories: ['general'],
            isNsfw: false,
            streams: [StreamEntity(url: 'https://b/live.mp4', title: 'b')],
          ),
        ];

        await pumpCategory(
          tester,
          _landscape,
          navigatorObservers: [observer],
          channelsOverride: mp4Channels,
        );

        final channelRowTile = find.ancestor(
          of: find.text('Animax Asia').first,
          matching: find.byType(FocusableTile),
        );
        expect(channelRowTile, findsOneWidget);

        // Tab past the back IconButton into the first carousel FocusableTile.
        final firstTileElement =
            tester.element(find.byType(FocusableTile).first);
        var steps = 0;
        while (steps < 10) {
          final focused = FocusManager.instance.primaryFocus?.context;
          if (focused != null) {
            var insideFirstTile = false;
            focused.visitAncestorElements((ancestor) {
              if (ancestor == firstTileElement) {
                insideFirstTile = true;
                return false;
              }
              return true;
            });
            if (insideFirstTile) break;
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          steps++;
        }
        expect(steps, lessThan(10));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump();

        expect(observer.pushCount, 1);
        expect(find.byType(Player), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CountryChannels', () {
    testWidgets(
      'landscape header scrolls away with the channels and floats back on scroll up',
      (tester) async {
        setViewSize(tester, _landscape);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(
                await mockPreferences(),
              ),
              channelRepositoryProvider.overrideWithValue(
                _FakeChannelRepository([
                  for (var i = 0; i < 120; i++) _channel('Channel$i', 'US'),
                ]),
              ),
              countryRepositoryProvider.overrideWithValue(
                _FakeCountryRepository(),
              ),
            ],
            child: const MaterialApp(
              home: CountryChannels(
                countryCode: 'US',
                countryName: 'United States',
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(SliverAppTopBar), findsOneWidget);
        expect(find.text('United States'), findsOneWidget);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(find.text('United States'), findsNothing);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
        await tester.pumpAndSettle();
        expect(find.text('United States'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('SortedByCountryPage', () {
    Future<void> pumpLiveTv(WidgetTester tester, Size size) async {
      setViewSize(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            channelRepositoryProvider.overrideWithValue(
              _FakeChannelRepository([
                for (var i = 0; i < 120; i++) _channel('Channel$i', 'US'),
              ]),
            ),
            countryRepositoryProvider.overrideWithValue(
              _FakeCountryRepository(),
            ),
          ],
          child: const MaterialApp(
            home: SortedByCountryPage(allChannelsCount: 120),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets(
      'in landscape the header scrolls away with the channels and floats back on scroll up',
      (tester) async {
        await pumpLiveTv(tester, _landscape);

        final title = find.text('Tiwee');
        expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
        expect(find.byType(SliverAppTopBar), findsOneWidget);
        expect(find.byType(SliverAppBar), findsOneWidget);

        // Scroll the page content up: header, country picker and the Fav/All
        // row all leave the screen so the channels get the whole window.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(title, findsNothing, reason: 'header scrolled out of the window');

        // A short pull back down brings the floating app bar back without
        // scrolling all the way to the top.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
        await tester.pumpAndSettle();
        expect(title, findsOneWidget);
        expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'short windows pin the Fav/All row to the top while scrolling, tall windows keep it at the bottom',
      (tester) async {
        await pumpLiveTv(tester, _landscape);
        final fav = find.byType(FavAllCard).first;
        expect(
          find.ancestor(of: fav, matching: find.byType(CustomScrollView)),
          findsOneWidget,
        );

        // Scroll far past the picker: the row stays stuck at the top of the
        // window (just under the 10px page padding) and stays tappable.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
        await tester.pumpAndSettle();
        expect(fav, findsOneWidget);
        final stuck = tester.getRect(fav);
        expect(stuck.top, inInclusiveRange(0, 30));
        expect(find.byType(TvCard), findsWidgets);

        // A short pull down floats the app bar back in above the pinned row,
        // not on top of it.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
        await tester.pumpAndSettle();
        final title = find.text('Tiwee');
        expect(title, findsOneWidget);
        expect(
          tester.getRect(fav).top,
          greaterThanOrEqualTo(tester.getRect(title).bottom),
        );

        await pumpLiveTv(tester, _portrait);
        expect(
          find.ancestor(
            of: find.byType(FavAllCard).first,
            matching: find.byType(CustomScrollView),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('landscape gives the channels more room than before', (
      tester,
    ) async {
      await pumpLiveTv(tester, _landscape);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      // With the header gone channel tiles reach the top of the window; before
      // this change ~250px of fixed chrome sat above them in landscape.
      final reachesTop = tester
          .widgetList<TvCard>(find.byType(TvCard))
          .map((card) => tester.getRect(find.byWidget(card)))
          .any((rect) => rect.top < 20 && rect.bottom > 20);
      expect(reachesTop, isTrue);
      expect(tester.takeException(), isNull);
    });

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

    testWidgets(
      'at 1280x720, Tab+Enter on FavAllCard pushes route once and carousel flags use FocusableTile',
      (tester) async {
        final observer = _PushCountingObserver();
        setViewSize(tester, const Size(1280, 720));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(
                await mockPreferences(),
              ),
              channelRepositoryProvider.overrideWithValue(
                _FakeChannelRepository([_channel('Alpha', 'US')]),
              ),
              countryRepositoryProvider.overrideWithValue(
                _FakeCountryRepository(),
              ),
            ],
            child: MaterialApp(
              navigatorObservers: [observer],
              home: const SortedByCountryPage(allChannelsCount: 1),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        // Carousel thumbnail and both FavAllCards wrap FocusableTile.
        final flagTile = find.ancestor(
          of: find.text('🇺🇸').first,
          matching: find.byType(FocusableTile),
        );
        expect(flagTile, findsOneWidget);
        final favTile = find.descendant(
          of: find.byType(FavAllCard).first,
          matching: find.byType(FocusableTile),
        );
        expect(favTile, findsOneWidget);

        // Tab past the top bar's bell and menu buttons to the carousel flag
        // and verify Enter does not push a route.
        final flagElement = tester.element(flagTile);
        var flagSteps = 0;
        while (flagSteps < 10) {
          final focused = FocusManager.instance.primaryFocus?.context;
          if (focused != null) {
            var insideFlag = false;
            focused.visitAncestorElements((ancestor) {
              if (ancestor == flagElement) {
                insideFlag = true;
                return false;
              }
              return true;
            });
            if (insideFlag) break;
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          flagSteps++;
        }
        expect(flagSteps, lessThan(10));
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(observer.pushCount, 0);

        // Continue tabbing to the FavAllCard ('Fav') and activate with Enter.
        final favElement = tester.element(favTile);
        var steps = 0;
        while (steps < 20) {
          final focused = FocusManager.instance.primaryFocus?.context;
          if (focused != null) {
            var insideFav = false;
            focused.visitAncestorElements((ancestor) {
              if (ancestor == favElement) {
                insideFav = true;
                return false;
              }
              return true;
            });
            if (insideFav) break;
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          steps++;
        }
        expect(steps, lessThan(20));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(observer.pushCount, 1);
        expect(find.byType(SavedChannelsPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Live TV page survives 568x320 and 360x800 at text scale 2, go button is reachable and opens country channels',
      (tester) async {
        for (final size in const [Size(568, 320), Size(360, 800)]) {
          setViewSize(tester, size);
          // Drop the previous size's navigator (it still holds the pushed page).
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(
                  await mockPreferences(),
                ),
                channelRepositoryProvider.overrideWithValue(
                  _FakeChannelRepository([
                    for (var i = 0; i < 50; i++) _channel('Channel$i', 'US'),
                  ]),
                ),
                countryRepositoryProvider.overrideWithValue(
                  _FakeCountryRepository(),
                ),
              ],
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!,
                ),
                home: const SortedByCountryPage(allChannelsCount: 50),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          final goButton = find.byKey(const Key('live-tv-go'));
          await tester.scrollUntilVisible(
            goButton,
            100,
            scrollable: find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(goButton, findsOneWidget);

          await tester.tap(goButton);
          await tester.pumpAndSettle();

          expect(find.byType(CountryChannels), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}

class _FakeBetterPlayerPlatform extends BetterPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _controllers = {};
  int _nextTextureId = 1;

  @override
  Future<int?> create({BufferingConfiguration? bufferingConfiguration}) async {
    final id = _nextTextureId++;
    _controllers[id] = StreamController<VideoEvent>.broadcast();
    return id;
  }

  @override
  Future<void> setDataSource(int? textureId, DataSource dataSource) async {}

  @override
  Stream<VideoEvent> videoEventsFor(int? textureId) =>
      _controllers[textureId]?.stream ?? const Stream.empty();

  @override
  Future<void> setLooping(int? textureId, bool looping) async {}

  @override
  Future<void> play(int? textureId) async {}

  @override
  Future<void> pause(int? textureId) async {}

  @override
  Future<void> setVolume(int? textureId, double volume) async {}

  @override
  Future<void> setSpeed(int? textureId, double speed) async {}

  @override
  Future<void> seekTo(int? textureId, Duration? position) async {}

  @override
  Future<Duration> getPosition(int? textureId) async => Duration.zero;

  @override
  Future<DateTime?> getAbsolutePosition(int? textureId) async => null;

  @override
  Future<void> setTrackParameters(
    int? textureId,
    int? width,
    int? height,
    int? bitrate,
  ) async {}

  @override
  Future<void> setAudioTrack(int? textureId, String? name, int? index) async {}

  @override
  Future<void> setTextTrack(int? textureId, String? name, int? index) async {}

  @override
  Future<void> setMixWithOthers(int? textureId, bool mixWithOthers) async {}

  @override
  Future<bool?> isPictureInPictureSupported(int? textureId) async => false;

  @override
  Future<void> dispose(int? textureId) async {
    await _controllers.remove(textureId)?.close();
  }

  @override
  Widget buildView(int? textureId) => const SizedBox();
}
