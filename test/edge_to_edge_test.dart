import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';

import 'helpers.dart';

class _ChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async => [
        fakeChannel('Alpha', 'US'),
      ];

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async => [
        fakeChannel('Alpha', 'US'),
      ];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async => [
        fakeChannel('Alpha', 'US'),
      ];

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

void main() {
  group('Edge-to-Edge and Safe Area tests', () {
    testWidgets('Home landscape phone (844x390) fills screen with gradient, content stays inset', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.padding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      tester.view.viewPadding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
            channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
            countryRepositoryProvider.overrideWithValue(_CountryRepository()),
            categoryRepositoryProvider.overrideWithValue(_CategoryRepository()),
            playlistRepositoryProvider.overrideWithValue(FakePlaylistRepository()),
          ],
          child: const MaterialApp(
            home: HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(MediaQuery.paddingOf(scaffoldContext).left, 48);

      final scaffoldRect = tester.getRect(find.byType(Scaffold).first);
      expect(scaffoldRect, Offset.zero & const Size(844, 390));

      final gradientBoxFinder = find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null,
      );
      // The logo carries a gradient too; the page gradient is the outermost.
      expect(gradientBoxFinder, findsWidgets);
      final gradientRect = tester.getRect(gradientBoxFinder.first);
      expect(gradientRect, Offset.zero & const Size(844, 390));

      // Content stays inside the safe area on the left, right and bottom.
      final topBarRect = tester.getRect(find.byType(AppTopBar));
      expect(topBarRect.left, greaterThanOrEqualTo(48));
      expect(topBarRect.right, lessThanOrEqualTo(844 - 48));
      final menuButtonFinder = find.byKey(const Key('top-bar-menu'));
      expect(menuButtonFinder, findsOneWidget);
      expect(tester.getRect(menuButtonFinder).right, lessThanOrEqualTo(844 - 48));
      final contentRect = tester.getRect(
        find
            .descendant(
              of: find.byType(SafeArea).first,
              matching: find.byType(Column),
            )
            .first,
      );
      // Home grid scrolls through the bottom inset, so the column reaches the
      // bottom edge; the grid padding keeps the last card clear at rest.
      expect(contentRect.bottom, 390);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings landscape phone (844x390) fills screen, content inside safe area', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.padding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      tester.view.viewPadding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
          ],
          child: const MaterialApp(
            home: SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scaffoldRect = tester.getRect(find.byType(Scaffold).first);
      expect(scaffoldRect, Offset.zero & const Size(844, 390));

      final topBar = find.byType(AppTopBar);
      expect(topBar, findsOneWidget);
      expect(tester.getRect(topBar).left, greaterThanOrEqualTo(48));
      expect(tester.getRect(topBar).right, lessThanOrEqualTo(844 - 48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Home portrait phone notch (390x844) fills screen, top bar respects top padding', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
            channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
            countryRepositoryProvider.overrideWithValue(_CountryRepository()),
            categoryRepositoryProvider.overrideWithValue(_CategoryRepository()),
            playlistRepositoryProvider.overrideWithValue(FakePlaylistRepository()),
          ],
          child: const MaterialApp(
            home: HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scaffoldRect = tester.getRect(find.byType(Scaffold).first);
      expect(scaffoldRect, Offset.zero & const Size(390, 844));

      final topBar = find.byType(AppTopBar);
      expect(topBar, findsOneWidget);
      expect(tester.getRect(topBar).top, greaterThanOrEqualTo(47));
      expect(tester.takeException(), isNull);
    });

    testWidgets('SortedByCategoryPage landscape phone (844x390) backdrop covers full surface', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.padding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      tester.view.viewPadding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
            channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
          ],
          child: MaterialApp(
            home: SortedByCategoryPage(
              categoryId: 'general',
              categoryTitle: 'General',
              preloadedChannels: [fakeChannel('Alpha', 'US')],
            ),
          ),
        ),
      );
      await tester.pump();

      final scaffoldRect = tester.getRect(find.byType(Scaffold).first);
      expect(scaffoldRect, Offset.zero & const Size(844, 390));

      final opacityFinder = find.byType(AnimatedOpacity);
      expect(opacityFinder, findsOneWidget);
      final opacityRect = tester.getRect(opacityFinder);
      expect(opacityRect, Offset.zero & const Size(844, 390));

      // The controls stay inside the safe area on the left, right and bottom.
      final topBarRect = tester.getRect(find.byType(AppTopBar));
      expect(topBarRect.left, greaterThanOrEqualTo(48));
      expect(topBarRect.right, lessThanOrEqualTo(844 - 48));
      final contentRect = tester.getRect(
        find
            .descendant(
              of: find.byType(SafeArea).first,
              matching: find.byType(Column),
            )
            .first,
      );
      expect(contentRect.bottom, lessThanOrEqualTo(390 - 21));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Home landscape grid scrolls through bottom inset and rests clear', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.padding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      tester.view.viewPadding = const FakeViewPadding(left: 48, right: 48, bottom: 21);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
            channelRepositoryProvider.overrideWithValue(_ChannelRepository()),
            countryRepositoryProvider.overrideWithValue(_CountryRepository()),
            categoryRepositoryProvider.overrideWithValue(_CategoryRepository()),
            playlistRepositoryProvider.overrideWithValue(FakePlaylistRepository()),
          ],
          child: const MaterialApp(
            home: HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gridFinder = find.byType(GridView).first;
      final gridRect = tester.getRect(gridFinder);
      // Grid viewport reaches the bottom edge: it scrolls through the 21px
      // inset, and its own end padding keeps the last card clear.
      expect(gridRect.bottom, 390);

      final scrollable = find.descendant(
        of: find.byType(Menu),
        matching: find.byType(Scrollable),
      );
      final state = tester.state<ScrollableState>(scrollable);
      expect(state.position.maxScrollExtent, greaterThan(0));

      // Scroll to the end; the last card's bottom + grid bottom padding
      // (4 + 4 + 21 = 29) should sit above
      // the screen bottom, i.e. the card itself clears the inset.
      state.position.jumpTo(state.position.maxScrollExtent);
      await tester.pumpAndSettle();

      final lastCardRect = tester.getRect(find.byType(BigCardChannels).last);
      expect(lastCardRect.bottom, lessThanOrEqualTo(390 - 21));
      expect(tester.takeException(), isNull);
    });
  });
}
