import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/playlist_remote_data_source.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';

/// In-memory preferences for tests.
Future<SharedPreferences> mockPreferences([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Sizes the test viewport, and resets it when the test ends.
///
/// This has to go through tester.view: MediaQuery is built from the view's
/// physicalSize, which binding.setSurfaceSize does not touch. Using that
/// instead left every "portrait" test running at the default 800x600
/// landscape surface, so orientation-dependent layouts were never exercised.
void setViewSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Pumps [child] inside a scope with preferences wired up.
///
/// Widgets read favourites and parental settings synchronously, so the
/// preferences override is required almost everywhere.
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  Size? surfaceSize,
  SharedPreferences? preferences,
  IPlaylistRepository? playlistRepository,
  bool wrapInScaffold = true,
}) async {
  final prefs = preferences ?? await mockPreferences();

  if (surfaceSize != null) {
    setViewSize(tester, surfaceSize);
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (playlistRepository != null)
          playlistRepositoryProvider.overrideWithValue(playlistRepository),
      ],
      child: MaterialApp(
        home: wrapInScaffold ? Scaffold(body: child) : child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

/// Controllable remote data source for playlist repository and provider tests.
class FakePlaylistDataSource extends PlaylistRemoteDataSource {
  FakePlaylistDataSource({
    this.body = '',
    Map<String, String>? responses,
    this.error,
  }) : responses = responses ?? <String, String>{};

  String body;
  final Map<String, String> responses;
  Exception? error;
  int calls = 0;

  /// Optional handler for deterministic async control in concurrency tests.
  Future<String> Function(String url)? onFetch;

  @override
  Future<String> fetch(String url) async {
    calls++;
    final handler = onFetch;
    if (handler != null) {
      return handler(url);
    }
    final failure = error;
    if (failure != null) throw failure;
    return responses[url] ?? body;
  }
}

/// A container with preferences wired up, for testing providers directly.
///
/// Pass [channelRepository] or [playlistRepository] to fake those layers.
Future<ProviderContainer> testContainer({
  Map<String, Object> values = const {},
  IChannelRepository? channelRepository,
  IPlaylistRepository? playlistRepository,
}) async {
  final prefs = await mockPreferences(values);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (channelRepository != null)
        channelRepositoryProvider.overrideWithValue(channelRepository),
      if (playlistRepository != null)
        playlistRepositoryProvider.overrideWithValue(playlistRepository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}
