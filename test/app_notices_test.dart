import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/datasources/update_checker.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';

import 'helpers.dart';

class _FixedUpdateChecker extends UpdateChecker {
  _FixedUpdateChecker(this.latest);

  final String latest;

  @override
  Future<UpdateStatus> check({required String currentVersion}) async =>
      UpdateStatus(
        currentVersion: currentVersion,
        latestVersion: latest,
        releaseUrl: 'https://example.com/release',
      );
}

ProviderContainer _containerOf(WidgetTester tester, Type widget) =>
    ProviderScope.containerOf(tester.element(find.byType(widget).first));

const _a = AppNotice(id: 'a', title: 'A title', message: 'A message');
const _b = AppNotice(id: 'b', title: 'B title', message: 'B message');

void main() {
  group('AppNoticesNotifier', () {
    test('starts empty and posts notices in order', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(appNoticesProvider), isEmpty);

      container.read(appNoticesProvider.notifier)
        ..post(_a)
        ..post(_b);

      expect(container.read(appNoticesProvider), [_a, _b]);
    });

    test('posting the same id replaces the notice in place', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(appNoticesProvider.notifier)
        ..post(_a)
        ..post(_b)
        ..post(const AppNotice(id: 'a', title: 'New', message: 'Newer'));

      final notices = container.read(appNoticesProvider);
      expect(notices.map((n) => n.id), ['a', 'b']);
      expect(notices.first.title, 'New');
    });

    test('dismiss removes one notice, clear removes all', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(appNoticesProvider.notifier)
        ..post(_a)
        ..post(_b)
        ..dismiss('a');
      expect(container.read(appNoticesProvider), [_b]);

      notifier
        ..dismiss('missing')
        ..clear();
      expect(container.read(appNoticesProvider), isEmpty);
    });
  });

  group('posters', () {
    Future<void> pumpSetting(WidgetTester tester, UpdateChecker checker) async {
      setViewSize(tester, const Size(400, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              await mockPreferences(),
            ),
            appVersionProvider.overrideWith((ref) async => '1.0.0'),
            updateCheckerProvider.overrideWithValue(checker),
          ],
          child: const MaterialApp(home: Scaffold(body: Setting())),
        ),
      );
      await tester.pump();
    }

    testWidgets('an available update posts the update notice', (tester) async {
      await pumpSetting(tester, _FixedUpdateChecker('2.0.0'));

      await tester.tap(find.text('Check for update'));
      await tester.pumpAndSettle();

      expect(_containerOf(tester, Setting).read(appNoticesProvider), [
        const AppNotice(
          id: 'update',
          title: 'Update available',
          message: 'Version 2.0.0 is available',
        ),
      ]);
    });

    testWidgets('no notice when already on the latest version', (tester) async {
      await pumpSetting(tester, _FixedUpdateChecker('1.0.0'));

      await tester.tap(find.text('Check for update'));
      await tester.pumpAndSettle();

      expect(_containerOf(tester, Setting).read(appNoticesProvider), isEmpty);
    });

    testWidgets('a failed refresh posts a notice without URL or error text', (
      tester,
    ) async {
      const url = 'http://user:password@secret.example.com/a.m3u?token=abc';
      final repo = FakePlaylistRepository(
        initialPlaylists: [
          Playlist(
            id: 'bad',
            name: 'Bad List',
            url: url,
            addedAt: DateTime.utc(2026),
          ),
        ],
      )..refreshErrors['bad'] = ApiException('GET $url failed: user/password');

      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: const Size(360, 640),
        wrapInScaffold: false,
      );

      await tester.tap(find.byKey(const Key('playlist-menu-bad')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();

      final notices = _containerOf(
        tester,
        PlaylistsPage,
      ).read(appNoticesProvider);
      expect(notices, hasLength(1));
      expect(notices.single.id, 'refresh-bad');
      expect(notices.single.title, 'Refresh failed');
      expect(notices.single.message, 'Bad List could not be refreshed');
      for (final text in [notices.single.title, notices.single.message]) {
        expect(text, isNot(contains('secret.example.com')));
        expect(text, isNot(contains('user')));
        expect(text, isNot(contains('password')));
        expect(text, isNot(contains('token')));
      }
    });

    testWidgets('pull-to-refresh posts one notice per failed playlist', (
      tester,
    ) async {
      final repo = FakePlaylistRepository(
        initialPlaylists: [
          Playlist(
            id: 'good',
            name: 'Good List',
            url: 'http://example.com/g.m3u',
            addedAt: DateTime.utc(2026),
          ),
          Playlist(
            id: 'bad',
            name: 'Bad List',
            url: 'http://u:password@example.com/b.m3u',
            addedAt: DateTime.utc(2026),
          ),
        ],
      )..failingRefreshIds.add('bad');

      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: const Size(360, 640),
        wrapInScaffold: false,
      );
      await tester.fling(find.text('Good List'), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      final notices = _containerOf(
        tester,
        PlaylistsPage,
      ).read(appNoticesProvider);
      expect(notices.map((n) => n.id), ['refresh-bad']);
      expect(notices.single.message, 'Bad List could not be refreshed');
    });
  });
}
