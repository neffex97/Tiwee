import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/screens/home/playlists_page.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/screens/home/setting.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';

import 'helpers.dart';

// Page titles measured in real Roboto rather than the test font, whose
// square glyphs are far wider than real text and so hide (or invent)
// truncation. This file loads Roboto for all of its tests, so it is kept
// apart from the other layout tests.

/// The SDK's copy of Roboto: `<flutter>/bin/cache/artifacts/material_fonts`.
Directory _materialFonts() {
  // flutter_tester runs from <flutter>/bin/cache/artifacts/engine/<host>/.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final candidates = <String>[
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      '$root/bin/cache/artifacts/material_fonts',
    '${artifacts.path}/material_fonts',
  ];
  for (final path in candidates) {
    if (File('$path/Roboto-Bold.ttf').existsSync()) return Directory(path);
  }
  throw StateError('Roboto not found in any of $candidates');
}

Future<void> _loadRoboto() async {
  final fonts = _materialFonts();
  final loader = FontLoader('Roboto');
  for (final weight in const ['Regular', 'Medium', 'Bold']) {
    final bytes = File('${fonts.path}/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

final Playlist _playlist = Playlist(
  id: 'p1',
  name: 'My IPTV list',
  url: 'https://example.com/list.m3u',
  addedAt: DateTime.utc(2026, 12, 5, 10),
  updatedAt: DateTime.utc(2026, 12, 5, 12),
  channelCount: 1,
);

enum _Page {
  saved('Saved shows'),
  playlists('My playlists'),
  settings('Settings'),
  parental('Parental control'),
  allChannels('All channels'),
  category('Entertainment'),
  countryChannels('United States'),
  playlistChannels('My IPTV list'),
  // The Live TV title is a red "Live" pill and the word "Tv": the word is
  // what gets squeezed.
  liveTv('Tv');

  const _Page(this.title);

  final String title;

  Widget get widget => switch (this) {
    _Page.saved => const SavedChannelsPage(),
    _Page.playlists => const PlaylistsPage(),
    _Page.settings => const SettingsPage(),
    _Page.parental => const ParentalControlPage(),
    _Page.allChannels => const AllChannelsPage(),
    _Page.category => SortedByCategoryPage(
      categoryId: 'general',
      categoryTitle: title,
      preloadedChannels: [fakeChannel('Alpha', 'US')],
    ),
    _Page.countryChannels => CountryChannels(
      countryCode: 'US',
      countryName: title,
    ),
    _Page.playlistChannels => PlaylistChannelsPage(playlist: _playlist),
    _Page.liveTv => const SortedByCountryPage(allChannelsCount: 3),
  };
}

Future<void> _pumpPage(
  WidgetTester tester,
  _Page page, {
  required Size size,
  double textScale = 1,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: page.widget,
      ),
    ),
    surfaceSize: size,
    wrapInScaffold: false,
    // A saved channel, so Saved shows its Clear all action next to the title.
    preferences: await mockPreferences({
      'favourite_channel_ids': ['Alpha.us'],
    }),
    playlistRepository: FakePlaylistRepository(
      initialPlaylists: [_playlist],
      initialEntries: {
        'p1': const [
          PlaylistEntry(
            name: 'Goal TV',
            url: 'https://example.com/goal.m3u8',
            kind: MediaKind.live,
          ),
        ],
      },
    ),
    channelRepository: FakeChannelRepository([fakeChannel('Alpha.us', 'US')]),
    countryRepository: FakeCountryRepository(),
  );
  // Saved keeps a progress indicator spinning while its channels load, so
  // the page never settles; the header is laid out by now.
  await tester.pump(const Duration(milliseconds: 400));
}

RenderParagraph _title(WidgetTester tester, _Page page) {
  final title = find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is AppTopBar || widget is SliverAppTopBar,
    ),
    matching: find.text(page.title),
  );
  expect(title, findsOneWidget, reason: page.title);
  return tester.renderObject<RenderParagraph>(title);
}

void main() {
  setUpAll(_loadRoboto);

  group('Page titles in Roboto', () {
    for (final (size, scale) in const [
      (Size(360, 800), 1.0),
      (Size(402, 874), 1.0),
      (Size(430, 932), 1.0),
      (Size(568, 320), 2.0),
    ]) {
      for (final page in _Page.values) {
        testWidgets(
          '${page.title} is shown whole at $size, text scale $scale',
          (tester) async {
            await _pumpPage(tester, page, size: size, textScale: scale);

            expect(tester.takeException(), isNull);
            final paragraph = _title(tester, page);
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason:
                  '${page.title} is cut off: it has '
                  '${paragraph.constraints.maxWidth.toStringAsFixed(1)} px',
            );
          },
        );
      }
    }

    testWidgets('Settings is shown whole at 360x800, text scale 1.3', (
      tester,
    ) async {
      await _pumpPage(
        tester,
        _Page.settings,
        size: const Size(360, 800),
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(_title(tester, _Page.settings).didExceedMaxLines, isFalse);
    });

    for (final page in _Page.values) {
      testWidgets('${page.title} keeps at least 60 px at 320x568, text scale 2', (
        tester,
      ) async {
        await _pumpPage(
          tester,
          page,
          size: const Size(320, 568),
          textScale: 2,
        );

        expect(tester.takeException(), isNull);
        // Accepted: at this size and text scale the title may end in an
        // ellipsis, but it keeps enough room to show its first letters.
        expect(
          _title(tester, page).constraints.maxWidth,
          greaterThanOrEqualTo(60),
          reason: page.title,
        );
      });
    }
  });
}
