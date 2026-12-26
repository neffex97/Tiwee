import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_channel_repository.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';
import 'package:tiwee/presentation/screens/home/menu.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';

import 'helpers.dart';

const Size _smallPortrait = Size(360, 640);

Playlist _samplePlaylist({
  String id = 'p1',
  String name = 'My IPTV',
  String url = 'http://u:secret@example.com/list.m3u?password=secret',
  PlaylistType type = PlaylistType.m3u,
  bool isAdult = false,
  int channelCount = 5,
  DateTime? updatedAt,
  String? userAgent,
  bool hasCredentials = false,
}) {
  return Playlist(
    id: id,
    name: name,
    url: url,
    type: type,
    isAdult: isAdult,
    addedAt: DateTime.utc(2026, 12, 5, 10),
    updatedAt: updatedAt ?? DateTime.utc(2026, 12, 5, 12),
    channelCount: channelCount,
    userAgent: userAgent,
    hasCredentials: hasCredentials,
  );
}

void _expectNoSecretAnywhere(WidgetTester tester, String secret) {
  expect(
    find.byWidgetPredicate((widget) {
      if (widget is Text) {
        return widget.data?.contains(secret) ?? false;
      }
      if (widget is RichText) {
        return widget.text.toPlainText().contains(secret);
      }
      if (widget is EditableText) {
        return !widget.obscureText && widget.controller.text.contains(secret);
      }
      return false;
    }),
    findsNothing,
  );
  final root = tester.binding.renderViews.first.debugSemantics;
  if (root != null) {
    void visit(SemanticsNode node) {
      expect(node.label, isNot(contains(secret)));
      expect(node.value, isNot(contains(secret)));
      expect(node.hint, isNot(contains(secret)));
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(root);
  }
}

class _MenuChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async =>
      const [
        ChannelEntity(
          id: 'Alpha.us',
          name: 'Alpha',
          altNames: [],
          country: 'US',
          categories: ['news'],
          isNsfw: false,
          streams: [StreamEntity(url: 'https://a/live.m3u8', title: 'a')],
        ),
      ];

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

class _MenuCategoryRepository implements ICategoryRepository {
  @override
  Future<List<CategoryEntity>> getCategories() async => const [
        CategoryEntity(id: 'news', name: 'News'),
      ];

  @override
  Future<CategoryEntity?> getCategoryById(String categoryId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

class _PendingChannelRepository implements IChannelRepository {
  final Completer<List<ChannelEntity>> _completer =
      Completer<List<ChannelEntity>>();

  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) =>
      _completer.future;

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

class _FailingChannelRepository implements IChannelRepository {
  @override
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false}) async {
    throw ApiException('No internet connection.');
  }

  @override
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId) async =>
      const [];

  @override
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode) async =>
      const [];

  @override
  Future<ChannelEntity?> getChannelById(String channelId) async => null;

  @override
  bool get needsRefresh => false;

  @override
  Future<void> refresh({bool reuseRecent = false}) async {}
}

void main() {
  group('PlaylistsPage', () {
    testWidgets('shows empty state with explanation and add button', (
      tester,
    ) async {
      final repo = FakePlaylistRepository();

      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: _smallPortrait,
        wrapInScaffold: false,
      );

      expect(find.textContaining('Add a playlist'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add playlist'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'lists playlist name, host only, and channel count without exposing credentials',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'Home List', channelCount: 12),
          ],
        )..failingEntryIds.add('p1');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        expect(find.text('Home List'), findsOneWidget);
        expect(find.textContaining('example.com'), findsOneWidget);
        expect(find.textContaining('12 channels'), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secret');
        expect(repo.entriesCalls, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'add dialog validates empty and non-http URLs without calling repository',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(find.textContaining('URL'), findsWidgets);
        expect(repo.addCalls, isEmpty);

        final urlField = find.byKey(const Key('add-playlist-url-field'));
        await tester.enterText(urlField, 'ftp://x');
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(
          find.text('Enter an http or https URL with a valid host.'),
          findsOneWidget,
        );
        expect(repo.addCalls, isEmpty);

        await tester.enterText(urlField, 'http://');
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(repo.addCalls, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'add dialog shows PlaylistException and stays open on failure',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = const PlaylistException(
            'This does not look like an M3U playlist.',
          );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'Broken List',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/not-m3u.html',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(
          find.text('This does not look like an M3U playlist.'),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(repo.playlists(), isEmpty);
      },
    );

    testWidgets(
      'add dialog shows ApiException message verbatim and stays open on failure',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = ApiException('No internet connection.');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(find.text('No internet connection.'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(repo.playlists(), isEmpty);
      },
    );

    testWidgets(
      'add dialog hides raw details for unexpected errors and never leaks URL',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = Exception(
            'DioException for https://user:secret@example.com/list.m3u',
          );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not add this playlist right now.'),
          findsOneWidget,
        );
        _expectNoSecretAnywhere(tester, 'secret');
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets(
      'add dialog shows loading indicator while adding, passes isAdult, and lists playlist on success',
      (tester) async {
        final completer = Completer<Playlist>();
        final repo = FakePlaylistRepository()
          ..onAdd = ({
            required String name,
            required String url,
            required bool isAdult,
          }) =>
              completer.future;

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'Late Night',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://late.example.com/list.m3u',
        );
        await tester.tap(find.text('Contains adult content'));
        await tester.pump();

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        final loader = tester.widget<LottieBuilder>(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.byType(LottieBuilder),
          ),
        );
        expect(
          (loader.lottie as AssetLottie).assetName,
          'assets/animation/loading.json',
        );
        final cancelButton = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Cancel'),
        );
        expect(cancelButton.onPressed, isNull);

        expect(repo.addCalls.single.name, 'Late Night');
        expect(repo.addCalls.single.url, 'https://late.example.com/list.m3u');
        expect(repo.addCalls.single.isAdult, isTrue);

        // Complete with a non-adult playlist so it is visible when parental
        // switch is off in this test.
        final created = _samplePlaylist(
          id: 'added_1',
          name: 'Late Night',
          url: 'https://late.example.com/list.m3u',
          channelCount: 4,
        );
        // Simulate persistence in fake repo.
        repo.onAdd = null;
        await repo.add(
          name: 'Late Night',
          url: 'https://late.example.com/list.m3u',
          isAdult: false,
        );
        completer.complete(created);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Late Night'), findsOneWidget);
        expect(find.textContaining('late.example.com'), findsOneWidget);
      },
    );

    testWidgets(
      'row menu supports Refresh, Rename, and Delete with confirmation',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [_samplePlaylist(name: 'Initial Name')],
          initialEntries: {
            'p1': [
              const PlaylistEntry(
                name: 'One',
                url: 'https://example.com/1.m3u8',
                kind: MediaKind.live,
              ),
              const PlaylistEntry(
                name: 'Two',
                url: 'https://example.com/2.m3u8',
                kind: MediaKind.live,
              ),
            ],
          },
        );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        // Refresh
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, ['p1']);
        expect(find.textContaining('2 channels'), findsOneWidget);

        // Rename
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('rename-playlist-field')),
          'Renamed List',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(repo.renameCalls, [(id: 'p1', name: 'Renamed List')]);
        expect(find.text('Renamed List'), findsOneWidget);

        // Delete: cancel first
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Renamed List'), findsWidgets);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(repo.removeCalls, isEmpty);
        expect(find.text('Renamed List'), findsOneWidget);

        // Delete: confirm
        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(repo.removeCalls, ['p1']);
        expect(find.textContaining('Add a playlist'), findsOneWidget);
      },
    );

    testWidgets(
      'pull-to-refresh refreshes visible playlists and swallows failures into one snackbar',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(id: 'good', name: 'Good List', channelCount: 3),
            _samplePlaylist(
              id: 'bad',
              name: 'Bad List',
              url: 'http://u:secret@bad.example.com/a.m3u?password=secret',
              channelCount: 2,
            ),
          ],
        )..failingRefreshIds.add('bad');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.fling(
          find.text('Good List'),
          const Offset(0, 300),
          1000,
        );
        await tester.pumpAndSettle();

        expect(repo.refreshCalls, containsAll(['good', 'bad']));
        expect(find.byType(SnackBar), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secret');
      },
    );

    testWidgets(
      'row refresh shows ApiException message verbatim in snackbar',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [_samplePlaylist(name: 'Offline List')],
        )..refreshErrors['p1'] = ApiException('No internet connection.');

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.byKey(const Key('playlist-menu-p1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();

        expect(find.text('No internet connection.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pasting userinfo in URL moves credentials, cleans URL, expands login, and shows http warning',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('add-playlist-username-field')),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'http://u:secretPass@h/l.m3u',
        );
        await tester.pumpAndSettle();

        final urlField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-url-field')),
        );
        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );

        expect(urlField.controller!.text, 'http://h/l.m3u');
        expect(
          urlField.controller!.selection,
          const TextSelection.collapsed(offset: 'http://h/l.m3u'.length),
        );
        expect(usernameField.controller!.text, 'u');
        expect(passwordField.controller!.text, 'secretPass');
        expect(passwordField.obscureText, isTrue);
        expect(
          find.byKey(const Key('add-playlist-insecure-note')),
          findsOneWidget,
        );
        expect(
          find.text('This login will be sent without encryption.'),
          findsOneWidget,
        );
        _expectNoSecretAnywhere(tester, 'secretPass');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pasting userinfo preserves already-typed password while stripping userinfo',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Login (optional)'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          'typedSecret',
        );
        await tester.pump();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://pastedUser:pastedSecret@example.com/list.m3u',
        );
        await tester.pumpAndSettle();

        final urlField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-url-field')),
        );
        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );

        expect(urlField.controller!.text, 'https://example.com/list.m3u');
        expect(usernameField.controller!.text, 'pastedUser');
        expect(passwordField.controller!.text, 'typedSecret');
        expect(
          find.byKey(const Key('add-playlist-insecure-note')),
          findsNothing,
        );
        _expectNoSecretAnywhere(tester, 'typedSecret');
        _expectNoSecretAnywhere(tester, 'pastedSecret');
      },
    );

    testWidgets(
      'pasting second URL with login overwrites previously imported login and submits second login',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://a:pwA@hostA/l.m3u',
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://b:pwB@hostB/l.m3u',
        );
        await tester.pumpAndSettle();

        final urlField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-url-field')),
        );
        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );

        expect(urlField.controller!.text, 'https://hostb/l.m3u');
        expect(usernameField.controller!.text, 'b');
        expect(passwordField.controller!.text, 'pwB');

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        final call = repo.addCalls.single;
        expect(call.url, 'https://hostb/l.m3u');
        expect(
          call.credentials,
          const PlaylistCredentials(username: 'b', password: 'pwB'),
        );
        expect(call.credentials?.password, isNot(contains('pwA')));
        expect(call.url, isNot(contains('pwA')));
      },
    );

    testWidgets(
      'pasting second URL keeps hand-edited login after initial URL import while stripping userinfo',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://a:pwA@hostA/l.m3u',
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          'handUser',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          'handSecret',
        );
        await tester.pump();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://b:pwB@hostB/l.m3u',
        );
        await tester.pumpAndSettle();

        final urlField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-url-field')),
        );
        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );

        expect(urlField.controller!.text, 'https://hostb/l.m3u');
        expect(usernameField.controller!.text, 'handUser');
        expect(passwordField.controller!.text, 'handSecret');
        _expectNoSecretAnywhere(tester, 'handSecret');
        _expectNoSecretAnywhere(tester, 'pwB');
      },
    );

    testWidgets(
      'replacing pasted URL with plain address keeps imported login on same origin and clears it on different origin',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://a:pwA@hosta.example/l.m3u',
        );
        await tester.pumpAndSettle();

        // Same origin, different path -> keeps imported login.
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://hosta.example/other.m3u',
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-username-field')),
              )
              .controller!
              .text,
          'a',
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .controller!
              .text,
          'pwA',
        );

        // Different origin without userinfo -> clears imported login.
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://other.example/l.m3u',
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-username-field')),
              )
              .controller!
              .text,
          isEmpty,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .controller!
              .text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'pasting malformed userinfo strips it from URL field, shows error, leaves login empty, and allows submit after editing',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://u:secretPass%FF@h/l.m3u',
        );
        await tester.pumpAndSettle();

        final urlField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-url-field')),
        );
        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );

        expect(urlField.controller!.text, 'https://h/l.m3u');
        expect(urlField.controller!.text, isNot(contains('secretPass')));
        expect(urlField.controller!.text, isNot(contains('u:')));
        expect(usernameField.controller!.text, isEmpty);
        expect(passwordField.controller!.text, isEmpty);
        expect(
          find.text(
            'The login in that address could not be read. Enter it in the Login fields instead.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('secretPass'), findsNothing);
        _expectNoSecretAnywhere(tester, 'secretPass');

        // Submission is blocked while the error is shown.
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();
        expect(repo.addCalls, isEmpty);
        expect(
          find.text(
            'The login in that address could not be read. Enter it in the Login fields instead.',
          ),
          findsOneWidget,
        );

        // Editing the URL clears the error and allows normal submission.
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://h/l2.m3u',
        );
        await tester.pump();
        expect(
          find.text(
            'The login in that address could not be read. Enter it in the Login fields instead.',
          ),
          findsNothing,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();
        expect(repo.addCalls, hasLength(1));
        expect(repo.addCalls.single.url, 'https://h/l2.m3u');
        expect(repo.addCalls.single.credentials, isNull);
      },
    );

    testWidgets(
      'mode switch shows/hides fields, clears errors, preserves text, and submits Xtream',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        expect(find.text('Playlist URL'), findsOneWidget);
        expect(
          find.byKey(const Key('add-playlist-username-field')),
          findsNothing,
        );

        // Trigger validation error in M3U mode after typing name.
        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'My Server',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();
        expect(find.text('Enter a playlist URL.'), findsOneWidget);

        // Switch to Xtream Codes: errors clear, name stays, login fields show.
        await tester.tap(find.text('Xtream Codes'));
        await tester.pumpAndSettle();

        expect(find.text('Enter a playlist URL.'), findsNothing);
        expect(find.text('Server address'), findsOneWidget);
        expect(
          find.byKey(const Key('add-playlist-username-field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('add-playlist-password-field')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-name-field')),
              )
              .controller!
              .text,
          'My Server',
        );

        // Missing username & password in Xtream shows inline errors, no repo call.
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'http://panel.example.com:8080',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();

        expect(find.text('Enter your username.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(repo.addCalls, isEmpty);

        // Fill username and password -> insecure note appears for http://.
        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          ' alice ',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          'xtreamSecret',
        );
        await tester.pump();

        expect(
          find.byKey(const Key('add-playlist-insecure-note')),
          findsOneWidget,
        );
        _expectNoSecretAnywhere(tester, 'xtreamSecret');

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        final call = repo.addCalls.single;
        expect(call.name, 'My Server');
        expect(call.url, 'http://panel.example.com:8080');
        expect(call.type, PlaylistType.xtream);
        expect(
          call.credentials,
          const PlaylistCredentials(
            username: 'alice',
            password: 'xtreamSecret',
          ),
        );
      },
    );

    testWidgets(
      'M3U login forwards credentials, supports empty password, toggles visibility, and rejects password without username',
      (tester) async {
        final repo = FakePlaylistRepository();

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.text('Login (optional)'));
        await tester.pumpAndSettle();

        // Password without username -> inline error.
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          'onlyPass',
        );
        await tester.pump();
        expect(
          find.byKey(const Key('add-playlist-insecure-note')),
          findsNothing,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pump();
        expect(find.text('Enter the username too.'), findsOneWidget);
        expect(repo.addCalls, isEmpty);

        // Eye toggle reveals password, then hides it again.
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .obscureText,
          isTrue,
        );
        await tester.ensureVisible(find.byTooltip('Show password'));
        await tester.tap(find.byTooltip('Show password'));
        await tester.pump();
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .obscureText,
          isFalse,
        );
        await tester.ensureVisible(find.byTooltip('Hide password'));
        await tester.tap(find.byTooltip('Hide password'));
        await tester.pump();
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .obscureText,
          isTrue,
        );

        // Username with empty password is valid in M3U mode.
        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          ' user1 ',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          '',
        );
        await tester.ensureVisible(find.text('Advanced'));
        await tester.tap(find.text('Advanced'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add-playlist-useragent-field')),
          'VLC/3.0.20',
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        final call = repo.addCalls.single;
        expect(call.type, PlaylistType.m3u);
        expect(
          call.credentials,
          const PlaylistCredentials(username: 'user1', password: ''),
        );
        expect(call.userAgent, 'VLC/3.0.20');
      },
    );

    testWidgets(
      'add dialog keeps typed fields on failure and never exposes password',
      (tester) async {
        final repo = FakePlaylistRepository()
          ..addError = const PlaylistException(
            'The provider rejected the login. Check your username and password.',
          );

        await pumpApp(
          tester,
          const PlaylistsPage(),
          playlistRepository: repo,
          surfaceSize: _smallPortrait,
          wrapInScaffold: false,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('add-playlist-name-field')),
          'Private List',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/list.m3u',
        );
        await tester.tap(find.text('Login (optional)'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          'bob',
        );
        await tester.enterText(
          find.byKey(const Key('add-playlist-password-field')),
          'secretBob',
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'The provider rejected the login. Check your username and password.',
          ),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-username-field')),
              )
              .controller!
              .text,
          'bob',
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .controller!
              .text,
          'secretBob',
        );
        _expectNoSecretAnywhere(tester, 'secretBob');
      },
    );

    testWidgets(
      'row shows lock icon when hasCredentials, Xtream suffix, Edit login menu item, and auth refresh snackbar',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final repo = FakePlaylistRepository(
            initialPlaylists: [
              _samplePlaylist(
                name: 'Protected Xtream',
                url: 'https://panel.example.com:8080',
                type: PlaylistType.xtream,
                hasCredentials: true,
              ),
              _samplePlaylist(
                id: 'p2',
                name: 'Open M3U',
                url: 'https://open.example.com/list.m3u',
              ),
            ],
            initialCredentials: {
              'p1': const PlaylistCredentials(
                username: 'alice',
                password: 'xtreamPassword',
              ),
            },
          )..refreshErrors['p1'] = const PlaylistException(
              'The saved login for this playlist is missing. Choose Edit login to enter it again.',
            );

          await pumpApp(
            tester,
            const PlaylistsPage(),
            playlistRepository: repo,
            surfaceSize: _smallPortrait,
            wrapInScaffold: false,
          );

          expect(find.byIcon(Icons.lock_outline), findsOneWidget);
          expect(
            tester.widget<Icon>(find.byIcon(Icons.lock_outline)).semanticLabel,
            'Login saved',
          );
          expect(find.bySemanticsLabel(RegExp('Login saved')), findsOneWidget);
          expect(find.text('panel.example.com • Xtream'), findsOneWidget);
          expect(find.text('open.example.com'), findsOneWidget);
          _expectNoSecretAnywhere(tester, 'xtreamPassword');

          // Refresh error snackbar shows missing-login guidance verbatim.
          await tester.tap(find.byKey(const Key('playlist-menu-p1')));
          await tester.pumpAndSettle();
          expect(find.text('Edit login'), findsOneWidget);
          await tester.tap(find.text('Refresh'));
          await tester.pumpAndSettle();

          expect(
            find.text(
              'The saved login for this playlist is missing. Choose Edit login to enter it again.',
            ),
            findsOneWidget,
          );

          // Edit login opens dialog prefilled.
          await tester.tap(find.byKey(const Key('playlist-menu-p1')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Edit login'));
          await tester.pumpAndSettle();

          expect(find.text('Edit login'), findsOneWidget);
          expect(
            tester
                .widget<TextField>(
                  find.byKey(const Key('edit-login-username-field')),
                )
                .controller!
                .text,
            'alice',
          );
          _expectNoSecretAnywhere(tester, 'xtreamPassword');
        } finally {
          semantics.dispose();
        }
      },
    );
  });

  group('Menu playlist cards', () {
    Future<ProviderContainer> pumpMenu(
      WidgetTester tester,
      FakePlaylistRepository repo, {
      Size size = const Size(402, 874),
      IChannelRepository? channels,
    }) async {
      setViewSize(tester, size);
      final prefs = await mockPreferences();
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          channelRepositoryProvider.overrideWithValue(
            channels ?? _MenuChannelRepository(),
          ),
          categoryRepositoryProvider.overrideWithValue(
            _MenuCategoryRepository(),
          ),
          playlistRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Menu()),
        ),
      );
      return container;
    }

    testWidgets(
      'shows no permanent My playlists card and no playlist cards when none are added',
      (tester) async {
        await pumpMenu(tester, FakePlaylistRepository());
        await tester.pumpAndSettle();

        expect(find.text('My playlists'), findsNothing);
        expect(find.text('Tv'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('menu-playlist-'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'shows one card per visible playlist, hides adult ones until allowed, and opens the playlist',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'One', channelCount: 3),
            _samplePlaylist(id: 'p2', name: 'Two', channelCount: 7),
            _samplePlaylist(
              id: 'adult',
              name: 'Adult',
              isAdult: true,
              channelCount: 99,
            ),
          ],
        );
        final container = await pumpMenu(tester, repo);
        await tester.pumpAndSettle();

        Finder card(String id) => find.byKey(ValueKey('menu-playlist-$id'));
        expect(find.text('My playlists'), findsNothing);
        expect(card('p1'), findsOneWidget);
        expect(card('p2'), findsOneWidget);
        expect(card('adult'), findsNothing);
        expect(
          find.descendant(of: card('p1'), matching: find.text('One')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card('p1'), matching: find.text('3 Channels')),
          findsOneWidget,
        );
        expect(repo.entriesCalls, isEmpty);

        container
            .read(parentalSettingsProvider.notifier)
            .setAllowAdultChannels(allow: true);
        await tester.pumpAndSettle();
        expect(card('adult'), findsOneWidget);
        expect(repo.entriesCalls, isEmpty);

        await tester.tap(card('p1'));
        await tester.pumpAndSettle();
        expect(find.byType(PlaylistChannelsPage), findsOneWidget);
      },
    );

    testWidgets('playlist cards come right after Live Tv', (tester) async {
      final repo = FakePlaylistRepository(
        initialPlaylists: [_samplePlaylist(name: 'One', channelCount: 3)],
      );
      await pumpMenu(tester, repo);
      await tester.pumpAndSettle();

      final live = tester.getTopLeft(find.text('Tv'));
      final mine = tester.getTopLeft(
        find.descendant(
          of: find.byKey(const ValueKey('menu-playlist-p1')),
          matching: find.text('One'),
        ),
      );
      final movies = tester.getTopLeft(find.text('Movies'));
      // Portrait grid is row-major: Live Tv, One / Movies, ...
      expect(mine.dx, greaterThan(live.dx));
      expect(movies.dy, greaterThan(mine.dy));
    });

    for (final entry in <String, Size>{
      'small portrait': const Size(320, 568),
      'landscape': const Size(874, 402),
      'small landscape': const Size(568, 320),
    }.entries) {
      testWidgets(
        'loading and error menu states lay out without overflow in ${entry.key}',
        (tester) async {
          final repo = FakePlaylistRepository(
            initialPlaylists: [_samplePlaylist(name: 'One', channelCount: 2)],
          );

          await pumpMenu(
            tester,
            repo,
            size: entry.value,
            channels: _PendingChannelRepository(),
          );
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);

          await pumpMenu(
            tester,
            repo,
            size: entry.value,
            channels: _FailingChannelRepository(),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CatalogErrorView), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('Playlists from the Home hub', () {
    Future<void> pumpHome(
      WidgetTester tester,
      FakePlaylistRepository repo, {
      Size size = const Size(402, 874),
    }) async {
      setViewSize(tester, size);
      final prefs = await mockPreferences();
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            channelRepositoryProvider
                .overrideWithValue(_MenuChannelRepository()),
            categoryRepositoryProvider
                .overrideWithValue(_MenuCategoryRepository()),
            playlistRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openDrawer(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('top-bar-menu')));
      await tester.pumpAndSettle();
    }

    /// [count] shown in the badge on the drawer's Playlists entry.
    Finder playlistsBadgeText(String count) => find.descendant(
          of: find.descendant(
            of: find.byKey(const Key('menu-item-playlists')),
            matching: find.byType(Badge),
          ),
          matching: find.text(count),
        );

    testWidgets(
      'shows visible playlist count badge, opens PlaylistsPage from the drawer, and adds a playlist',
      (tester) async {
        final repo = FakePlaylistRepository(
          initialPlaylists: [
            _samplePlaylist(name: 'One'),
            _samplePlaylist(id: 'p2', name: 'Two'),
            _samplePlaylist(id: 'adult', name: 'Adult', isAdult: true),
          ],
        );
        await pumpHome(tester, repo);

        await openDrawer(tester);
        expect(playlistsBadgeText('2'), findsOneWidget);

        await tester.tap(find.byKey(const Key('menu-item-playlists')));
        await tester.pumpAndSettle();

        expect(find.byType(PlaylistsPage), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(find.text('One'), findsOneWidget);
        expect(find.text('Two'), findsOneWidget);

        await tester.tap(find.byTooltip('Add playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://example.com/third.m3u',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        await openDrawer(tester);
        expect(playlistsBadgeText('3'), findsOneWidget);
      },
    );

    testWidgets('has no count badge when there are no playlists', (
      tester,
    ) async {
      await pumpHome(tester, FakePlaylistRepository());

      await openDrawer(tester);
      final drawer = find.byKey(const Key('app-drawer'));
      expect(drawer, findsOneWidget);
      expect(
        find.descendant(of: drawer, matching: find.text('Playlists')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: drawer, matching: find.byType(Badge)),
        findsNothing,
      );
      expect(
        find.descendant(of: drawer, matching: find.text('0')),
        findsNothing,
      );
    });

    testWidgets('Settings no longer contains Playlists or Saved show tiles', (
      tester,
    ) async {
      await pumpHome(tester, FakePlaylistRepository());

      await openFromHome(tester, 'settings');
      await tester.pumpAndSettle();

      expect(find.byType(Setting), findsOneWidget);
      expect(
        find.byKey(const Key('settings-playlists-tile')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(Setting),
          matching: find.text('Playlists'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(Setting),
          matching: find.text('Saved show'),
        ),
        findsNothing,
      );
    });
  });

  group('pasted login binding per field', () {
    Future<FakePlaylistRepository> openAddDialog(WidgetTester tester) async {
      final repo = FakePlaylistRepository();
      await pumpApp(
        tester,
        const PlaylistsPage(),
        playlistRepository: repo,
        surfaceSize: _smallPortrait,
        wrapInScaffold: false,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add playlist'));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets(
      'hand-editing only the username keeps the imported password bound to its origin',
      (tester) async {
        final repo = await openAddDialog(tester);
        final urlFinder = find.byKey(const Key('add-playlist-url-field'));

        await tester.enterText(urlFinder, 'https://a:pwA@hosta.example/l.m3u');
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          'a2',
        );
        await tester.pumpAndSettle();

        // Move to another origin: the still-bound password must not follow.
        await tester.enterText(urlFinder, 'https://hostb.example/l.m3u');
        await tester.pumpAndSettle();

        final username = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-username-field')),
        );
        final password = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );
        expect(username.controller!.text, 'a2');
        expect(password.controller!.text, isEmpty);

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        expect(repo.addCalls.single.url, 'https://hostb.example/l.m3u');
        expect(repo.addCalls.single.credentials?.username, 'a2');
        expect(repo.addCalls.single.credentials?.password, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a password imported from a pasted URL is masked even after Show password',
      (tester) async {
        await openAddDialog(tester);
        final urlFinder = find.byKey(const Key('add-playlist-url-field'));

        await tester.enterText(urlFinder, 'https://a:pwA@hosta.example/l.m3u');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Show password'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('add-playlist-password-field')),
              )
              .obscureText,
          isFalse,
        );

        await tester.enterText(urlFinder, 'https://b:pwB@hostb.example/l.m3u');
        await tester.pumpAndSettle();

        final password = tester.widget<TextField>(
          find.byKey(const Key('add-playlist-password-field')),
        );
        expect(password.controller!.text, 'pwB');
        expect(password.obscureText, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'entering a login by hand resolves the malformed-login error',
      (tester) async {
        final repo = await openAddDialog(tester);

        await tester.enterText(
          find.byKey(const Key('add-playlist-url-field')),
          'https://u:secretPass%FF@h.example/l.m3u',
        );
        await tester.pumpAndSettle();

        const message =
            'The login in that address could not be read. Enter it in the Login fields instead.';
        expect(find.text(message), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secretPass');

        await tester.enterText(
          find.byKey(const Key('add-playlist-username-field')),
          'user',
        );
        await tester.pumpAndSettle();
        expect(find.text(message), findsNothing);

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(repo.addCalls, hasLength(1));
        expect(repo.addCalls.single.url, 'https://h.example/l.m3u');
        expect(repo.addCalls.single.credentials?.username, 'user');
        expect(tester.takeException(), isNull);
      },
    );
  });
}
