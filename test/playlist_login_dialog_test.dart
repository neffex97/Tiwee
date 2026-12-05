import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/presentation/widgets/playlist/edit_login_dialog.dart';

import 'helpers.dart';

const Size _smallPortrait = Size(360, 640);

Playlist _playlist({
  String id = 'p1',
  String name = 'My List',
  String url = 'https://example.com/list.m3u',
  PlaylistType type = PlaylistType.m3u,
  String? userAgent,
  bool hasCredentials = false,
}) {
  return Playlist(
    id: id,
    name: name,
    url: url,
    type: type,
    addedAt: DateTime.utc(2026, 12, 5, 10),
    updatedAt: DateTime.utc(2026, 12, 5, 12),
    channelCount: 4,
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

class _EditLoginHost extends ConsumerWidget {
  const _EditLoginHost({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: FilledButton(
        onPressed: () => showEditLoginDialog(context, ref, playlist),
        child: const Text('Open edit login'),
      ),
    );
  }
}

Future<void> _openEditDialog(
  WidgetTester tester, {
  required Playlist playlist,
  required FakePlaylistRepository repo,
}) async {
  await pumpApp(
    tester,
    _EditLoginHost(playlist: playlist),
    playlistRepository: repo,
    surfaceSize: _smallPortrait,
  );
  await tester.tap(find.text('Open edit login'));
  await tester.pumpAndSettle();
}

void main() {
  group('showEditLoginDialog', () {
    testWidgets(
      'prefills stored username, obscured password, and User-Agent, and saves changes',
      (tester) async {
        final playlist = _playlist(
          userAgent: 'OldAgent/1.0',
          hasCredentials: true,
        );
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialCredentials: {
            'p1': const PlaylistCredentials(
              username: 'alice',
              password: 'secretPassword',
            ),
          },
        );

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        final usernameField = tester.widget<TextField>(
          find.byKey(const Key('edit-login-username-field')),
        );
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('edit-login-password-field')),
        );
        final uaField = tester.widget<TextField>(
          find.byKey(const Key('edit-login-useragent-field')),
        );

        expect(usernameField.controller!.text, 'alice');
        expect(passwordField.controller!.text, 'secretPassword');
        expect(passwordField.obscureText, isTrue);
        expect(uaField.controller!.text, 'OldAgent/1.0');
        expect(find.text('Remove login'), findsOneWidget);
        _expectNoSecretAnywhere(tester, 'secretPassword');

        await tester.enterText(
          find.byKey(const Key('edit-login-username-field')),
          ' bob ',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          'newSecret',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-useragent-field')),
          'VLC/3.0.20',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(repo.updateAccessCalls, hasLength(1));
        final call = repo.updateAccessCalls.single;
        expect(call.id, 'p1');
        expect(
          call.credentials,
          const PlaylistCredentials(username: 'bob', password: 'newSecret'),
        );
        expect(call.userAgent, 'VLC/3.0.20');
      },
    );

    testWidgets(
      'M3U allows username with empty password and rejects password without username',
      (tester) async {
        final playlist = _playlist();
        final repo = FakePlaylistRepository(initialPlaylists: [playlist]);

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        expect(find.text('Remove login'), findsNothing);

        // Password without username -> inline error.
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          'orphanSecret',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pump();

        expect(find.text('Enter the username too.'), findsOneWidget);
        expect(repo.updateAccessCalls, isEmpty);
        _expectNoSecretAnywhere(tester, 'orphanSecret');

        // Username with empty password -> saves.
        await tester.enterText(
          find.byKey(const Key('edit-login-username-field')),
          'userOnly',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          '',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(repo.updateAccessCalls, hasLength(1));
        expect(
          repo.updateAccessCalls.single.credentials,
          const PlaylistCredentials(username: 'userOnly', password: ''),
        );
      },
    );

    testWidgets(
      'both empty with saved login shows Remove login error; both empty without saved login updates User-Agent',
      (tester) async {
        final withSaved = _playlist(hasCredentials: true);
        final repoWithSaved = FakePlaylistRepository(
          initialPlaylists: [withSaved],
          initialCredentials: {
            'p1': const PlaylistCredentials(username: 'u', password: 'p'),
          },
        );

        await _openEditDialog(tester, playlist: withSaved, repo: repoWithSaved);

        await tester.enterText(
          find.byKey(const Key('edit-login-username-field')),
          '',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          '',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pump();

        expect(
          find.text('Use Remove login to delete the saved login.'),
          findsOneWidget,
        );
        expect(repoWithSaved.updateAccessCalls, isEmpty);
        expect(find.byType(AlertDialog), findsOneWidget);

        // Dismiss and test without saved login.
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        final withoutSaved = _playlist();
        final repoWithoutSaved = FakePlaylistRepository(
          initialPlaylists: [withoutSaved],
        );

        await _openEditDialog(
          tester,
          playlist: withoutSaved,
          repo: repoWithoutSaved,
        );

        await tester.enterText(
          find.byKey(const Key('edit-login-useragent-field')),
          'CustomUA/2.0',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(repoWithoutSaved.updateAccessCalls, hasLength(1));
        expect(repoWithoutSaved.updateAccessCalls.single.credentials, isNull);
        expect(
          repoWithoutSaved.updateAccessCalls.single.userAgent,
          'CustomUA/2.0',
        );
      },
    );

    testWidgets(
      'Remove login calls clearLogin without download even when updateAccess would fail',
      (tester) async {
        final playlist = _playlist(hasCredentials: true);
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialCredentials: {
            'p1': const PlaylistCredentials(
              username: 'alice',
              password: 'brokenPassword',
            ),
          },
        )..updateAccessError = const PlaylistException(
            'The provider rejected the login. Check your username and password.',
          );

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        await tester.tap(find.widgetWithText(TextButton, 'Remove login'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(repo.clearLoginCalls, ['p1']);
        expect(repo.updateAccessCalls, isEmpty);
        expect(repo.playlists().single.hasCredentials, isFalse);
      },
    );

    testWidgets(
      'shows inline failure message and keeps dialog open on updateAccess error',
      (tester) async {
        final playlist = _playlist(hasCredentials: true);
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialCredentials: {
            'p1': const PlaylistCredentials(
              username: 'alice',
              password: 'oldPassword',
            ),
          },
        )..updateAccessError = const PlaylistException(
            'The provider rejected the login. Check your username and password.',
          );

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          'wrongSecret',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text(
            'The provider rejected the login. Check your username and password.',
          ),
          findsOneWidget,
        );
        _expectNoSecretAnywhere(tester, 'wrongSecret');
      },
    );

    testWidgets(
      'disables fields and buttons while saving',
      (tester) async {
        final playlist = _playlist(hasCredentials: true);
        final completer = Completer<Playlist>();
        final repo = _PendingUpdateRepository(
          initialPlaylists: [playlist],
          completer: completer,
        );

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        await tester.enterText(
          find.byKey(const Key('edit-login-username-field')),
          'alice',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          'pass',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pump();

        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('edit-login-username-field')),
              )
              .enabled,
          isFalse,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('edit-login-password-field')),
              )
              .enabled,
          isFalse,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('edit-login-useragent-field')),
              )
              .enabled,
          isFalse,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Remove login'),
              )
              .onPressed,
          isNull,
        );

        completer.complete(playlist);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets(
      'Xtream requires non-empty username and password in Edit dialog',
      (tester) async {
        final playlist = _playlist(
          type: PlaylistType.xtream,
          url: 'http://panel.example.com:8080',
          hasCredentials: true,
        );
        final repo = FakePlaylistRepository(
          initialPlaylists: [playlist],
          initialCredentials: {
            'p1': const PlaylistCredentials(username: 'alice', password: 'p'),
          },
        );

        await _openEditDialog(tester, playlist: playlist, repo: repo);

        await tester.enterText(
          find.byKey(const Key('edit-login-username-field')),
          '',
        );
        await tester.enterText(
          find.byKey(const Key('edit-login-password-field')),
          '',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pump();

        expect(find.text('Enter your username.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(repo.updateAccessCalls, isEmpty);
      },
    );
  });
}

class _PendingUpdateRepository extends FakePlaylistRepository {
  _PendingUpdateRepository({
    required super.initialPlaylists,
    required this.completer,
  });

  final Completer<Playlist> completer;

  @override
  Future<Playlist> updateAccess(
    String id, {
    PlaylistCredentials? credentials,
    String? userAgent,
  }) {
    return completer.future;
  }
}
