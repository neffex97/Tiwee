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
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_shell.dart';
import 'package:tiwee/presentation/widgets/main_appbar.dart';

import 'helpers.dart';

/// A portrait phone, close to the iPhone 17 Pro logical size.
const Size _phone = Size(402, 874);

const Key _menuButton = Key('shell-menu-button');
const Key _drawer = Key('app-shell-drawer');
const Key _sideMenu = Key('app-shell-side-menu');
const String _exitHint = 'Press back again to exit Tiwee.';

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
  Size size = _phone,
  DateTime Function()? now,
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
        home: HomePage(now: now),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomePage)));

/// The shell's own Scaffold (the one that owns the drawer).
ScaffoldState _shellScaffold(WidgetTester tester) => tester.state(
      find
          .descendant(
            of: find.byType(AppShell),
            matching: find.byType(Scaffold),
          )
          .first,
    );

AppDestination _destination(WidgetTester tester) =>
    _container(tester).read(appDestinationProvider);

Finder _inDrawer(String label) =>
    find.descendant(of: find.byKey(_drawer), matching: find.text(label));

Future<void> _openDrawer(WidgetTester tester) async {
  await tester.tap(find.byKey(_menuButton));
  await tester.pumpAndSettle();
  expect(find.byKey(_drawer), findsOneWidget);
}

Iterable<MethodCall> _exitCalls(List<MethodCall> calls) =>
    calls.where((call) => call.method == 'SystemNavigator.pop');

void main() {
  group('Phone shell drawer', () {
    testWidgets(
      'has no NavigationBar and shows the menu button on every destination',
      (tester) async {
        await _pumpHome(tester);

        final pages = <AppDestination, Type>{
          AppDestination.home: Menu,
          AppDestination.saved: SavedChannelsPage,
          AppDestination.playlists: PlaylistsPage,
          AppDestination.settings: Setting,
        };
        for (final entry in pages.entries) {
          _container(tester)
              .read(appDestinationProvider.notifier)
              .select(entry.key);
          await tester.pumpAndSettle();

          expect(find.byType(entry.value), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          expect(
            find.byKey(_menuButton),
            findsOneWidget,
            reason: 'Expected the menu button on ${entry.key}',
          );
          expect(find.byKey(_sideMenu), findsNothing);
        }
      },
    );

    testWidgets('MainAppbar in a plain Scaffold has no menu button', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const MainAppbar(widget: Text('clock')),
        surfaceSize: _phone,
      );

      expect(find.text('Tiwee'), findsOneWidget);
      expect(find.byKey(_menuButton), findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
    });

    testWidgets(
      'drawer lists the seven menu entries and Saved closes it on Saved',
      (tester) async {
        await _pumpHome(tester);
        expect(find.byKey(_drawer), findsNothing);

        await _openDrawer(tester);
        for (final label in _menuLabels) {
          expect(_inDrawer(label), findsOneWidget, reason: 'Missing $label');
        }

        await tester.tap(_inDrawer('Saved'));
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(SavedChannelsPage), findsOneWidget);
        expect(find.byType(Menu), findsNothing);
        expect(_destination(tester), AppDestination.saved);
      },
    );

    testWidgets(
      'Add playlist from Settings opens the add dialog and Cancel stays on Settings',
      (tester) async {
        await _pumpHome(tester);
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(Setting), findsOneWidget);

        await _openDrawer(tester);
        await tester.tap(_inDrawer('Add playlist'));
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byKey(const Key('add-playlist-url-field')), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('add-playlist-url-field')), findsNothing);
        expect(find.byType(Setting), findsOneWidget);
        expect(_destination(tester), AppDestination.settings);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Back with the drawer open on Home closes only the drawer',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        await _pumpHome(tester);
        platformCalls.clear();

        await _openDrawer(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);
        expect(find.byType(HomePage), findsOneWidget);
        expect(find.byType(Menu), findsOneWidget);

        // With the drawer closed, the double-back-to-exit rule applies again.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'Back with the drawer open on Settings keeps Settings, the next Back goes Home',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        await _pumpHome(tester);
        platformCalls.clear();
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Settings'));
        await tester.pumpAndSettle();

        await _openDrawer(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(Setting), findsOneWidget);
        expect(_destination(tester), AppDestination.settings);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Menu), findsOneWidget);
        expect(_destination(tester), AppDestination.home);
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'closing the drawer with Back disarms a pending exit confirmation',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);
        await _pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        // First Back on Home arms the exit confirmation.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);

        // Back that only closes the drawer hides the hint and disarms it.
        currentTime = currentTime.add(const Duration(milliseconds: 300));
        await _openDrawer(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(_drawer), findsNothing);
        expect(find.text(_exitHint), findsNothing);

        // So the next Back, still inside the 2 s window, asks again.
        currentTime = currentTime.add(const Duration(milliseconds: 300));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'closing the drawer with Back keeps an unrelated snackbar',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        await _pumpHome(tester);
        platformCalls.clear();

        ScaffoldMessenger.of(tester.element(find.byType(HomePage)))
            .showSnackBar(const SnackBar(content: Text('Playlist added')));
        await tester.pumpAndSettle();
        expect(find.text('Playlist added'), findsOneWidget);

        await _openDrawer(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.text('Playlist added'), findsOneWidget);
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'closing the drawer with Back after the exit hint expired keeps an unrelated snackbar',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        var currentTime = DateTime.utc(2026, 12, 6, 12);
        await _pumpHome(tester, now: () => currentTime);
        platformCalls.clear();

        // Arm the exit hint, then let it run out (the snackbar's own timer
        // starts once it has animated in).
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(_exitHint), findsOneWidget);
        currentTime = currentTime.add(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.text(_exitHint), findsNothing);

        ScaffoldMessenger.of(tester.element(find.byType(HomePage)))
            .showSnackBar(const SnackBar(content: Text('Playlist added')));
        await tester.pumpAndSettle();

        await _openDrawer(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.text('Playlist added'), findsOneWidget);
        expect(_exitCalls(platformCalls), isEmpty);
      },
    );

    testWidgets(
      'resizing to 1280x720 with the drawer open keeps the destination',
      (tester) async {
        await _pumpHome(tester);
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Playlists'));
        await tester.pumpAndSettle();
        await _openDrawer(tester);

        tester.view.physicalSize = const Size(1280, 720);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(_destination(tester), AppDestination.playlists);
        expect(find.byType(PlaylistsPage), findsOneWidget);
        expect(find.byKey(_sideMenu), findsOneWidget);
        expect(find.byKey(_drawer), findsNothing);
        expect(find.byKey(_menuButton), findsNothing);
        // The drawer was dismissed, not just hidden with its open flag set.
        expect(_shellScaffold(tester).isDrawerOpen, isFalse);

        // The drawer that vanished must not keep swallowing Back.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_destination(tester), AppDestination.home);
        expect(find.byType(Menu), findsOneWidget);
      },
    );

    testWidgets(
      'drawer open across a phone -> 1280x720 -> phone round trip comes back closed',
      (tester) async {
        final platformCalls = recordPlatformCalls(tester);
        await _pumpHome(tester);
        platformCalls.clear();

        Future<void> roundTrip() async {
          tester.view.physicalSize = const Size(1280, 720);
          await tester.pumpAndSettle();
          expect(find.byKey(_menuButton), findsNothing);
          expect(_shellScaffold(tester).isDrawerOpen, isFalse);
          tester.view.physicalSize = _phone;
          // One frame only: the drawer must not come back open and then
          // animate shut.
          await tester.pump();
          expect(find.byKey(_drawer), findsNothing);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(_sideMenu), findsNothing);
          expect(find.byKey(_menuButton), findsOneWidget);
        }

        // Leaving compact dismisses the open drawer, so the phone layout
        // does not bring back a stale open drawer.
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Playlists'));
        await tester.pumpAndSettle();
        await _openDrawer(tester);
        await roundTrip();
        expect(find.byKey(_drawer), findsNothing);
        expect(_shellScaffold(tester).isDrawerOpen, isFalse);
        expect(_destination(tester), AppDestination.playlists);

        // Back is not swallowed by a stale drawer: it goes Home as usual.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_destination(tester), AppDestination.home);
        expect(find.byType(Menu), findsOneWidget);
        expect(find.text(_exitHint), findsNothing);
        expect(_exitCalls(platformCalls), isEmpty);

        // After the round trip, activating an entry without a pointer
        // (TalkBack, keyboard) closes the drawer and never pops the HomePage
        // route underneath it.
        await roundTrip();
        await _openDrawer(tester);
        // Disposed in finally, so a failing expectation does not also leave
        // the handle open (Flutter checks handles before tear-downs run).
        final semantics = tester.ensureSemantics();
        try {
          await tester.pump();
          final settingsNode = tester.semantics.find(_inDrawer('Settings'));
          settingsNode.owner!
              .performAction(settingsNode.id, SemanticsAction.tap);
          await tester.pumpAndSettle();
        } finally {
          semantics.dispose();
        }

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(HomePage), findsOneWidget);
        expect(find.byType(Setting), findsOneWidget);
        expect(_destination(tester), AppDestination.settings);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('320x568 at text scale 2 opens the drawer without overflow', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(2),
      );
      expect(tester.takeException(), isNull);

      await _openDrawer(tester);
      expect(tester.takeException(), isNull);
      expect(_inDrawer('Home'), findsOneWidget);

      // The tall tiles push the last entries below the fold: they must still
      // be reachable by scrolling the drawer, without overflow on the way.
      await tester.scrollUntilVisible(
        _inDrawer('Settings'),
        100,
        scrollable: find.descendant(
          of: find.byKey(_drawer),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(_inDrawer('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Sleep timer from the drawer starts the timer through the shell context',
      (tester) async {
        await _pumpHome(tester);
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Sleep timer'));
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.text('Stop playback after'), findsOneWidget);

        await tester.tap(find.text('30 minutes'));
        await tester.pumpAndSettle();

        final container = _container(tester);
        expect(container.read(sleepTimerProvider).isActive, isTrue);
        expect(find.text('Playback stops in 30 minutes'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // The timer is real; cancel it so none is pending when the test ends.
        container.read(sleepTimerProvider.notifier).cancel();
      },
    );

    testWidgets(
      'Parental control from the drawer pushes the page and Back returns',
      (tester) async {
        await _pumpHome(tester);
        await _openDrawer(tester);
        await tester.tap(_inDrawer('Parental control'));
        await tester.pumpAndSettle();

        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(ParentalControlPage), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(ParentalControlPage), findsNothing);
        expect(find.byKey(_drawer), findsNothing);
        expect(find.byType(Menu), findsOneWidget);
        expect(_destination(tester), AppDestination.home);
      },
    );

    testWidgets(
      'embedded Saved header at 320x568 and text scale 2 stays on one line',
      (tester) async {
        await _pumpHome(
          tester,
          size: const Size(320, 568),
          textScaler: const TextScaler.linear(2),
          preferences: await mockPreferences({
            'favourite_channel_ids': ['Alpha'],
          }),
        );
        _container(tester)
            .read(appDestinationProvider.notifier)
            .select(AppDestination.saved);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SavedChannelsPage), findsOneWidget);
        // With a favourite saved, "Clear all" and the hamburger squeeze the
        // title: it must truncate on one line, not wrap mid-word.
        expect(find.text('Clear all'), findsOneWidget);
        expect(find.byKey(_menuButton), findsOneWidget);
        final title = find.text('Saved shows');
        expect(title, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(title);
        final boxes = paragraph.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 'Saved shows'.length),
        );
        expect(boxes, isNotEmpty);
        final lineTops = {for (final box in boxes) box.top};
        expect(lineTops, hasLength(1), reason: 'Title wrapped onto lines');
      },
    );
  });
}
