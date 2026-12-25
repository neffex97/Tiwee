import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/multi_screen/channel_picker.dart';

import 'helpers.dart';

Playlist _playlist(String id, String name, {bool isAdult = false}) => Playlist(
  id: id,
  name: name,
  url: 'https://secret-host.example/$id.m3u',
  addedAt: DateTime(2026),
  isAdult: isAdult,
);

const _entry = PlaylistEntry(
  name: 'Playlist News',
  url: 'https://p.example/news.m3u8',
  kind: MediaKind.live,
);

class _Opened {
  ChannelEntity? result;
  bool closed = false;
}

/// Pumps a button that opens the picker, taps it and reports what came back.
Future<_Opened> _openPicker(
  WidgetTester tester, {
  FakePlaylistRepository? playlists,
  Map<String, Object> preferences = const {},
}) async {
  final opened = _Opened();
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final picked = await showChannelPicker(context);
          opened
            ..result = picked
            ..closed = true;
        },
        child: const Text('Open'),
      ),
    ),
    preferences: await mockPreferences(preferences),
    channelRepository: FakeChannelRepository([
      fakeChannel('Alpha', 'US'),
      fakeChannel('Bravo', 'US'),
    ]),
    playlistRepository: playlists ?? FakePlaylistRepository(),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return opened;
}

Finder _source(String name) => find.byKey(Key('picker-source-$name'));

void main() {
  testWidgets('lists catalog channels and returns the tapped one', (
    tester,
  ) async {
    final opened = await _openPicker(tester);

    expect(find.text('Choose channel'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    await tester.tap(find.byKey(const Key('picker-channel-Bravo')));
    await tester.pumpAndSettle();

    expect(opened.result?.id, 'Bravo');
  });

  testWidgets('search narrows by name, ignoring case', (tester) async {
    await _openPicker(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.text('Choose channel')),
    );
    final before = container.read(channelQueryProvider);

    await tester.enterText(find.byKey(const Key('picker-search')), ' bRa ');
    await tester.pumpAndSettle();

    expect(find.text('Bravo'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    expect(container.read(channelQueryProvider), before);
  });

  testWidgets('saved and each visible playlist are sources', (tester) async {
    await _openPicker(
      tester,
      playlists: FakePlaylistRepository(
        initialPlaylists: [_playlist('one', 'My list')],
        initialEntries: const {
          'one': [_entry],
        },
      ),
      preferences: const {
        'favourite_channel_ids': ['Bravo'],
      },
    );

    await tester.tap(_source('saved'));
    await tester.pumpAndSettle();
    expect(find.text('Bravo'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);

    await tester.tap(_source('one'));
    await tester.pumpAndSettle();
    expect(find.text('Playlist News'), findsOneWidget);
    expect(find.text('Bravo'), findsNothing);
  });

  testWidgets('an adult playlist is not offered while adult content is off', (
    tester,
  ) async {
    await _openPicker(
      tester,
      playlists: FakePlaylistRepository(
        initialPlaylists: [
          _playlist('adult', 'Night list', isAdult: true),
          _playlist('one', 'My list'),
        ],
      ),
    );

    expect(_source('one'), findsOneWidget);
    expect(_source('adult'), findsNothing);
    expect(find.text('Night list'), findsNothing);
  });

  testWidgets('an empty source says so', (tester) async {
    await _openPicker(tester);

    await tester.tap(_source('saved'));
    await tester.pumpAndSettle();

    expect(find.text('No channels here'), findsOneWidget);
  });

  testWidgets('a playlist that fails to load shows Retry and no URL', (
    tester,
  ) async {
    final repository = FakePlaylistRepository(
      initialPlaylists: [_playlist('one', 'My list')],
      initialEntries: const {
        'one': [_entry],
      },
    )..failingEntryIds.add('one');
    await _openPicker(tester, playlists: repository);

    await tester.tap(_source('one'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load this playlist'), findsOneWidget);
    expect(find.textContaining('secret-host'), findsNothing);

    repository.failingEntryIds.clear();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Playlist News'), findsOneWidget);
  });

  testWidgets('a remote can choose a channel with arrows and Select', (
    tester,
  ) async {
    final opened = await _openPicker(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    bool inSearch() =>
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<TextField>() !=
        null;
    Finder outlineOn(String id) => find.descendant(
      of: find.byKey(Key('picker-channel-$id')),
      matching: find.byKey(const Key('focusable-tile-highlight')),
    );

    // Straight to the channels: passing the search field would open the
    // on-screen keyboard.
    await press(LogicalKeyboardKey.arrowDown);
    expect(outlineOn('Alpha'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowDown);
    expect(outlineOn('Bravo'), findsOneWidget);

    // The search field is above, and does not keep the arrows.
    for (var i = 0; i < 4 && !inSearch(); i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    if (!inSearch()) await press(LogicalKeyboardKey.arrowRight);
    expect(inSearch(), isTrue);
    for (var i = 0; i < 3 && outlineOn('Alpha').evaluate().isEmpty; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.select);

    expect(opened.result?.id, 'Alpha');
  });

  for (final (size, keyboard) in const [
    (Size(874, 402), 270.0),
    (Size(402, 874), 336.0),
  ]) {
    testWidgets('at $size the keyboard does not cover the search field', (
      tester,
    ) async {
      setViewSize(tester, size);
      await _openPicker(tester);
      await tester.tap(find.byKey(const Key('picker-search')));

      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byKey(const Key('picker-search'))).bottom,
        lessThanOrEqualTo(size.height - keyboard),
      );
    });
  }

  testWidgets('Back returns null', (tester) async {
    final opened = await _openPicker(tester);

    // The Back of Android and of a TV remote.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(opened.closed, isTrue);
    expect(opened.result, isNull);
  });
}
