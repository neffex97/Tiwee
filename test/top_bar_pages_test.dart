import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';

import 'helpers.dart';

const Size _portrait = Size(402, 874);

final Playlist _playlist = Playlist(
  id: 'p1',
  name: 'My List',
  url: 'https://example.com/list.m3u',
  addedAt: DateTime.utc(2026, 12, 5, 10),
  updatedAt: DateTime.utc(2026, 12, 5, 12),
  channelCount: 1,
);

const List<PlaylistEntry> _entries = [
  PlaylistEntry(
    name: 'Goal TV',
    url: 'https://example.com/goal.m3u8',
    kind: MediaKind.live,
    group: 'Sports',
  ),
];

/// The page's header, fixed or floating.
final Finder _topBar = find.byWidgetPredicate(
  (widget) => widget is AppTopBar || widget is SliverAppTopBar,
);

/// A page under test: how to build it and which drawer entry it marks.
class _PageCase {
  const _PageCase(this.name, this.build, {this.current});

  final String name;
  final Widget Function() build;
  final AppMenuItem? current;
}

final List<_PageCase> _pages = [
  _PageCase(
    'Live TV',
    () => const SortedByCountryPage(allChannelsCount: 3),
  ),
  _PageCase(
    'Country channels',
    () => const CountryChannels(
      countryCode: 'US',
      countryName: 'United States',
    ),
  ),
  _PageCase('All channels', () => const AllChannelsPage()),
  _PageCase(
    'Category',
    () => SortedByCategoryPage(
      categoryId: 'general',
      categoryTitle: 'Animation',
      preloadedChannels: [fakeChannel('Alpha', 'US')],
    ),
  ),
  _PageCase(
    'Playlist channels',
    () => PlaylistChannelsPage(playlist: _playlist),
    current: AppMenuItem.playlists,
  ),
  _PageCase(
    'Parental control',
    () => const ParentalControlPage(),
    current: AppMenuItem.parental,
  ),
];

/// Pumps a root route and pushes [page] over it, as the app does.
Future<void> _pushPage(
  WidgetTester tester,
  Widget page, {
  List<Playlist>? playlists,
}) async {
  setViewSize(tester, _portrait);
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
        channelRepositoryProvider.overrideWithValue(
          FakeChannelRepository([
            fakeChannel('Alpha', 'US'),
            fakeChannel('Beta', 'US'),
            fakeChannel('Gamma', 'US'),
          ]),
        ),
        countryRepositoryProvider.overrideWithValue(FakeCountryRepository()),
        playlistRepositoryProvider.overrideWithValue(
          FakePlaylistRepository(
            initialPlaylists: playlists ?? [_playlist],
            initialEntries: {'p1': _entries},
          ),
        ),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('root page')),
      ),
    ),
  );
  unawaited(
    navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final page in _pages) {
    group('${page.name} top bar', () {
      testWidgets('shows the shared bar and its menu opens the drawer', (
        tester,
      ) async {
        await _pushPage(tester, page.build());

        expect(_topBar, findsOneWidget);
        expect(find.byKey(const Key('top-bar-bell')), findsOneWidget);
        expect(find.byKey(const Key('app-drawer')), findsNothing);

        await tester.tap(find.byKey(const Key('top-bar-menu')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app-drawer')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('marks ${page.current?.label ?? 'nothing'} in the drawer', (
        tester,
      ) async {
        await _pushPage(tester, page.build());
        await tester.tap(find.byKey(const Key('top-bar-menu')));
        await tester.pumpAndSettle();

        final selected = [
          for (final item in AppMenuItem.values)
            if (tester
                .widget<AppMenuEntry>(find.byKey(Key('menu-item-${item.name}')))
                .selected)
              item,
        ];
        expect(selected, [?page.current]);
      });

      testWidgets('has no back arrow and Back still pops the page', (
        tester,
      ) async {
        await _pushPage(tester, page.build());

        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(find.text('root page'), findsNothing);

        final popped = await tester
            .state<NavigatorState>(find.byType(Navigator))
            .maybePop();
        await tester.pumpAndSettle();

        expect(popped, isTrue);
        expect(find.text('root page'), findsOneWidget);
        expect(_topBar, findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }

  group('Floating header pages', () {
    testWidgets('Live TV uses SliverAppTopBar', (tester) async {
      await _pushPage(tester, const SortedByCountryPage(allChannelsCount: 3));

      expect(find.byType(SliverAppTopBar), findsOneWidget);
      expect(find.byType(AppTopBar), findsNothing);
    });

    testWidgets('country channels use SliverAppTopBar titled with the country', (
      tester,
    ) async {
      await _pushPage(
        tester,
        const CountryChannels(countryCode: 'US', countryName: 'United States'),
      );

      expect(find.byType(SliverAppTopBar), findsOneWidget);
      expect(find.byType(AppTopBar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SliverAppTopBar),
          matching: find.text('United States'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Live TV', () {
    testWidgets('top bar spans the window like on every other page', (
      tester,
    ) async {
      await _pushPage(tester, const SortedByCountryPage(allChannelsCount: 3));

      // The menu button ends at the bar's own 12px compact padding. Page
      // padding around the scroll view used to push it 10px further in.
      final menu = tester.getRect(find.byKey(const Key('top-bar-menu')));
      expect(menu.right, _portrait.width - 12);
    });
  });

  group('All channels', () {
    testWidgets('keeps the search field directly under the titled bar', (
      tester,
    ) async {
      await _pushPage(tester, const AllChannelsPage());

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('All channels'),
        ),
        findsOneWidget,
      );
      final bar = tester.getRect(find.byType(AppTopBar));
      final search = tester.getRect(
        find.widgetWithText(TextField, 'Search channels'),
      );
      expect(search.top, greaterThanOrEqualTo(bar.bottom));
      expect(
        search.top - bar.bottom,
        lessThan(24),
        reason: 'the search field sits right under the bar',
      );
    });
  });

  group('Category page', () {
    testWidgets('titles the bar with the category and shows the count', (
      tester,
    ) async {
      await _pushPage(
        tester,
        SortedByCategoryPage(
          categoryId: 'general',
          categoryTitle: 'Animation',
          preloadedChannels: [fakeChannel('Alpha', 'US')],
        ),
      );

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('Animation'),
        ),
        findsOneWidget,
      );
      // The fake repository answers with three channels.
      expect(find.text('3 channels'), findsOneWidget);
    });
  });

  group('Playlist channels', () {
    testWidgets('titles the bar with the playlist name', (tester) async {
      await _pushPage(tester, PlaylistChannelsPage(playlist: _playlist));

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('My List'),
        ),
        findsOneWidget,
      );
    });
  });
}
