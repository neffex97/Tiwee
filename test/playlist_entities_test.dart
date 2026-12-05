import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/playlist_channel_mapper.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';

void main() {
  group('Playlist', () {
    test('round-trips through json', () {
      final playlist = Playlist(
        id: 'p1',
        name: 'My IPTV',
        url: 'https://example.com/list.m3u',
        isAdult: true,
        addedAt: DateTime.utc(2026, 12, 5, 10, 30),
        updatedAt: DateTime.utc(2026, 12, 5, 11, 15),
        channelCount: 42,
      );

      expect(Playlist.fromJson(playlist.toJson()), playlist);

      final nullablePlaylist = Playlist(
        id: playlist.id,
        name: playlist.name,
        url: playlist.url,
        addedAt: playlist.addedAt,
      );
      expect(Playlist.fromJson(nullablePlaylist.toJson()), nullablePlaylist);
      expect(nullablePlaylist.type, PlaylistType.m3u);
      expect(nullablePlaylist.isAdult, isFalse);
      expect(nullablePlaylist.channelCount, 0);
    });

    test('host strips credentials, port, path, and query', () {
      final playlist = Playlist(
        id: 'p1',
        name: 'Creds',
        url: 'http://user:pw@example.com:8080/x?password=s3',
        addedAt: DateTime.utc(2026, 12, 5),
      );

      expect(playlist.host, 'example.com');
    });

    test('host returns empty string for unparsable url', () {
      final playlist = Playlist(
        id: 'p1',
        name: 'Bad',
        url: '://[invalid',
        addedAt: DateTime.utc(2026, 12, 5),
      );

      expect(playlist.host, '');
    });
  });

  group('entryToChannel', () {
    test('maps fields and defaults accurately', () {
      const ungrouped = PlaylistEntry(
        name: 'Alpha TV',
        url: 'http://stream.example.com/a.m3u8',
        kind: MediaKind.live,
        logo: 'http://logo.example.com/a.png',
        tvgId: 'alpha.us',
        userAgent: 'Tiwee/1.0',
        referrer: 'https://ref.example.com',
      );

      final channel = entryToChannel('p1', ungrouped);

      expect(channel.id, startsWith('pl:p1:'));
      expect(channel.name, 'Alpha TV');
      expect(channel.categories, ['Ungrouped']);
      expect(channel.country, '');
      expect(channel.isNsfw, isFalse);
      expect(channel.logo, 'http://logo.example.com/a.png');
      expect(channel.streams, [
        const StreamEntity(
          url: 'http://stream.example.com/a.m3u8',
          title: 'Alpha TV',
          userAgent: 'Tiwee/1.0',
          referrer: 'https://ref.example.com',
        ),
      ]);

      const grouped = PlaylistEntry(
        name: 'News TV',
        url: 'http://stream.example.com/news.m3u8',
        kind: MediaKind.live,
        group: 'News',
        country: 'US',
      );

      final groupedChannel = entryToChannel('p1', grouped);
      expect(groupedChannel.categories, ['News']);
      expect(groupedChannel.country, 'US');
    });

    test('produces stable ids and differentiates duplicate occurrences', () {
      const entry = PlaylistEntry(
        name: 'Dup TV',
        url: 'http://stream.example.com/dup.m3u8',
        kind: MediaKind.live,
      );

      final first = entryToChannel('p1', entry);
      final firstAgain = entryToChannel('p1', entry);
      final second = entryToChannel('p1', entry, occurrence: 1);

      expect(firstAgain.id, first.id);
      expect(second.id, isNot(first.id));
    });
  });

  group('debug output', () {
    test('never prints the playlist url or entry url', () {
      final playlist = Playlist(
        id: 'p1',
        name: 'My IPTV',
        url: 'http://u:secret@example.com/list.m3u?password=secret',
        addedAt: DateTime.utc(2026, 12, 5),
      );
      const entry = PlaylistEntry(
        name: 'Alpha',
        url: 'http://example.com/live/user/secret/1.ts',
        kind: MediaKind.live,
      );

      expect(playlist.toString(), isNot(contains('secret')));
      expect('$playlist', isNot(contains('example.com')));
      expect(entry.toString(), isNot(contains('secret')));
      expect(playlist, playlist.copyWith());
    });
  });

  group('channel id stability', () {
    test('rows differing in group keep their ids when reordered', () {
      const inNews = PlaylistEntry(
        name: 'Dup TV',
        url: 'http://h/dup.m3u8',
        kind: MediaKind.live,
        group: 'News',
      );
      const inSports = PlaylistEntry(
        name: 'Dup TV',
        url: 'http://h/dup.m3u8',
        kind: MediaKind.live,
        group: 'Sports',
      );

      // Each is the first of its own identity in either file order.
      final newsId = entryToChannel('p1', inNews).id;
      final sportsId = entryToChannel('p1', inSports).id;
      expect(newsId, isNot(sportsId));
      expect(
        playlistEntryIdentity(inNews),
        isNot(playlistEntryIdentity(inSports)),
      );
    });

    test('rows differing only in playback headers get different ids', () {
      const plain = PlaylistEntry(
        name: 'Dup TV',
        url: 'http://h/dup.m3u8',
        kind: MediaKind.live,
      );
      const withReferrer = PlaylistEntry(
        name: 'Dup TV',
        url: 'http://h/dup.m3u8',
        kind: MediaKind.live,
        referrer: 'http://r/',
      );

      final plainId = entryToChannel('p1', plain).id;
      final referrerId = entryToChannel('p1', withReferrer).id;
      expect(plainId, isNot(referrerId));
    });
  });

  group('playlist channel id helpers', () {
    test('identifies playlist channel ids and extracts playlistId', () {
      expect(isPlaylistChannelId('pl:p1:abc'), isTrue);
      expect(isPlaylistChannelId('Alpha.us'), isFalse);
      expect(playlistIdOfChannel('pl:p1:abc'), 'p1');
      expect(playlistIdOfChannel('Alpha.us'), isNull);
    });
  });
}
