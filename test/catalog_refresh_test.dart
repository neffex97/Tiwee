import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';

import 'helpers.dart';

class _Channels extends FakeChannelRepository {
  _Channels() : super([fakeChannel('One', 'US')]);

  @override
  bool needsRefresh = false;
  bool failLoad = false;
  bool failRefresh = false;
  int loads = 0;
  final refreshes = <bool>[];
  Completer<void>? pending;
  final offline = Exception('offline');

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    loads++;
    if (failLoad) throw offline;
    return channels.where((it) => includeNsfw || !it.isNsfw).toList();
  }

  @override
  Future<void> refresh({bool reuseRecent = false}) async {
    refreshes.add(reuseRecent);
    await pending?.future;
    if (failRefresh) throw offline;
    needsRefresh = false;
  }
}

class _Categories implements ICategoryRepository {
  int loads = 0;
  int refreshes = 0;

  @override
  bool get needsRefresh => false;

  @override
  Future<List<CategoryEntity>> getCategories() async {
    loads++;
    return const [];
  }

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {
    refreshes++;
  }
}

class _Countries extends FakeCountryRepository {
  bool failLoad = false;
  int loads = 0;

  @override
  Future<List<CountryEntity>> getCountries() async {
    loads++;
    if (failLoad) throw Exception('offline');
    return super.getCountries();
  }
}

void main() {
  late _Countries countries;
  late ProviderContainer container;
  late _Channels channels;
  late _Categories categories;
  late CatalogRefresher refresher;

  setUp(() async {
    countries = _Countries();
    channels = _Channels();
    categories = _Categories();
    container = ProviderContainer.test(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
        channelRepositoryProvider.overrideWithValue(channels),
        categoryRepositoryProvider.overrideWithValue(categories),
        countryRepositoryProvider.overrideWithValue(countries),
      ],
    );
    refresher = container.read(catalogRefresherProvider);
  });

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: Menu())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Home keeps its count until the background refresh finishes',
      (tester) async {
    final pending = Completer<void>();
    channels
      ..needsRefresh = true
      ..pending = pending;
    await pumpHome(tester);

    final update = refresher.refreshStale();
    await tester.pump();
    expect(channels.refreshes, [true]);
    expect(find.text('1 Channels'), findsWidgets);
    expect(find.byType(LottieBuilder), findsNothing);

    channels.channels.add(fakeChannel('Two', 'US'));
    pending.complete();
    await update;
    await tester.pumpAndSettle();
    expect(find.text('2 Channels'), findsWidgets);
  });

  test('fresh lists are left alone and a failed refresh keeps old channels',
      () async {
    await refresher.refreshStale();
    expect(channels.refreshes, isEmpty);
    final old = container.read(channelsProvider).requireValue;
    channels
      ..needsRefresh = true
      ..failRefresh = true;
    await refresher.refreshStale();
    expect(channels.refreshes, [true]);
    expect(container.read(channelsProvider).requireValue, same(old));
    expect(categories.refreshes, 0);
  });

  testWidgets('failed pull requests new data and leaves Home cards visible',
      (tester) async {
    await pumpHome(tester);
    channels.failRefresh = true;
    await tester.drag(find.byType(GridView), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(channels.refreshes, [false]);
    expect(categories.refreshes, 1);
    expect(find.text('1 Channels'), findsWidgets);
    expect(
      find.text('Could not refresh. Your saved channels are still here.'),
      findsOneWidget,
    );
  });

  testWidgets('Try again loads only the failed channels', (tester) async {
    channels.failLoad = true;
    await pumpHome(tester);
    channels.failLoad = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('1 Channels'), findsWidgets);
    expect(channels.loads, 2);
    expect(categories.loads, 1);
    expect(categories.refreshes, 0);
    expect(channels.refreshes, isEmpty);
  });

  testWidgets('only a failed preload is retried on first use', (tester) async {
    countries.failLoad = true;
    channels.failLoad = true;
    await pumpHome(tester);
    await refresher.refreshStale();
    await tester.pump();
    expect(countries.loads, 1);
    expect(channels.loads, 1);
    expect(find.text('Try again'), findsOneWidget);

    countries.failLoad = false;
    final loaded = await container.read(countriesProvider.future);
    expect(loaded.single.code, 'US');
    expect(countries.loads, 2);
  });

  test('retry skips lists no page has requested', () async {
    channels.failLoad = true;
    await expectLater(
      container.read(channelsProvider.future),
      throwsA(same(channels.offline)),
    );
    channels.failLoad = false;
    await refresher.retry();
    expect(channels.loads, 2);
    expect(container.exists(categoriesProvider), isFalse);
    expect(container.exists(countriesProvider), isFalse);
  });

  test('first load and derived lists fail without waiting for retries', () async {
    channels.failLoad = true;
    await Future.wait([
      for (final future in [
        container.read(channelsProvider.future),
        container.read(channelsByCategoryProvider.future),
        container.read(channelsByCountryProvider.future),
        container.read(channelsForCategoryProvider('general').future),
        container.read(channelsForCountryProvider('US').future),
      ])
        expectLater(
          future.timeout(const Duration(seconds: 1)),
          throwsA(same(channels.offline)),
        ),
    ]);
    expect(container.read(channelsProvider).hasError, isTrue);
    expect(channels.loads, 1);
  });

  testWidgets('Try again follows incomplete channels with one logo refresh',
      (tester) async {
    channels.failLoad = true;
    await pumpHome(tester);
    channels
      ..failLoad = false
      ..needsRefresh = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(channels.refreshes, [true]);
    expect(find.text('1 Channels'), findsWidgets);
  });

  test('parental filtering still reacts after a background refresh', () async {
    final settings = container.read(parentalSettingsProvider.notifier)
      ..setAllowAdultChannels(allow: true);
    await container.read(channelsProvider.future);
    channels
      ..needsRefresh = true
      ..channels.add(fakeChannel('Adult', 'US').copyWith(isNsfw: true));
    await refresher.refreshStale();
    expect(await container.read(channelsProvider.future), hasLength(2));

    settings.setAllowAdultChannels(allow: false);
    final visible = await container.read(channelsProvider.future);
    expect(visible.single.id, 'One');
  });
}
