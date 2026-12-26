import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/splash/splash_screen.dart';

import 'helpers.dart';

class _Channels extends FakeChannelRepository {
  _Channels() : super([fakeChannel('One', 'US')]);

  bool failLoad = false;
  int refreshes = 0;

  @override
  bool needsRefresh = false;

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    if (failLoad) throw Exception('offline');
    return channels;
  }

  @override
  Future<void> refresh({bool reuseRecent = false}) async {
    refreshes++;
    needsRefresh = false;
  }
}

class _Categories extends Fake implements ICategoryRepository {
  bool pending = false;

  @override
  bool get needsRefresh => false;

  @override
  Future<List<CategoryEntity>> getCategories() async {
    if (pending) return Completer<List<CategoryEntity>>().future;
    return const [];
  }
}

void main() {
  late _Channels channels;
  late _Categories categories;

  setUp(() {
    channels = _Channels();
    categories = _Categories();
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await mockPreferences()),
          channelRepositoryProvider.overrideWithValue(channels),
          categoryRepositoryProvider.overrideWithValue(categories),
          countryRepositoryProvider.overrideWithValue(FakeCountryRepository()),
        ],
        child: const MaterialApp(home: SplashScreen()),
      ),
    );
  }

  Future<void> finishTransition(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  }

  testWidgets('ready data opens Home without a minimum delay', (tester) async {
    await start(tester);
    await finishTransition(tester);
    expect(find.text('1 Channels'), findsWidgets);
    expect(channels.refreshes, 0);
  });

  testWidgets('a failure opens Home even while categories are pending', (
    tester,
  ) async {
    channels.failLoad = true;
    categories.pending = true;
    await start(tester);
    await finishTransition(tester);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('a pending load leaves the splash at eight seconds', (
    tester,
  ) async {
    categories.pending = true;
    await start(tester);
    await tester.pump(const Duration(milliseconds: 7999));
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await finishTransition(tester);
  });

  testWidgets('expired channels refresh once after splash', (tester) async {
    channels.needsRefresh = true;
    await start(tester);
    await finishTransition(tester);
    expect(channels.refreshes, 1);
  });
}
