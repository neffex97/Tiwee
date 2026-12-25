import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/playlist_channel_mapper.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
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
      expect(nullablePlaylist.userAgent, isNull);
      expect(nullablePlaylist.hasCredentials, isFalse);
    });

    test('loads old json without userAgent, hasCredentials, or xtream', () {
      final oldJson = <String, dynamic>{
        'id': 'legacy-1',
        'name': 'Legacy List',
        'url': 'https://example.com/legacy.m3u',
        'type': 'm3u',
        'isAdult': false,
        'addedAt': '2026-12-05T10:30:00.000Z',
        'updatedAt': null,
        'channelCount': 5,
      };

      final loaded = Playlist.fromJson(oldJson);

      expect(loaded.userAgent, isNull);
      expect(loaded.hasCredentials, isFalse);
      expect(loaded.type, PlaylistType.m3u);
    });

    test('round-trips xtream, userAgent, and hasCredentials without secrets',
        () {
      final playlist = Playlist(
        id: 'x1',
        name: 'Provider X',
        url: 'https://panel.example.com:8443',
        type: PlaylistType.xtream,
        addedAt: DateTime.utc(2026, 12, 5, 10),
        userAgent: 'TiweePlayer/2.0',
        hasCredentials: true,
      );

      final json = playlist.toJson();
      expect(json.containsKey('username'), isFalse);
      expect(json.containsKey('password'), isFalse);
      expect(Playlist.fromJson(json), playlist);
    });

    test('copyWith clears userAgent when clearUserAgent is true', () {
      final playlist = Playlist(
        id: 'p1',
        name: 'My IPTV',
        url: 'https://example.com/list.m3u',
        addedAt: DateTime.utc(2026, 12, 5),
        userAgent: 'CustomUA/1.0',
        hasCredentials: true,
      );

      final kept = playlist.copyWith(name: 'Renamed');
      expect(kept.userAgent, 'CustomUA/1.0');
      expect(kept.hasCredentials, isTrue);

      final cleared = playlist.copyWith(clearUserAgent: true);
      expect(cleared.userAgent, isNull);
      expect(cleared.hasCredentials, isTrue);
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

  group('PlaylistCredentials', () {
    test('round-trips through json and redacts toString', () {
      const creds = PlaylistCredentials(
        username: 'alice',
        password: 'hunter2',
      );

      expect(PlaylistCredentials.fromJson(creds.toJson()), creds);
      expect(creds.stringify, isFalse);
      expect(creds.toString(), 'PlaylistCredentials(***)');
      expect(creds.toString(), isNot(contains('hunter2')));
      expect(creds.toString(), isNot(contains('alice')));

      final playlist = Playlist(
        id: 'p1',
        name: 'Test',
        url: 'https://alice:hunter2@example.com/list.m3u',
        addedAt: DateTime.utc(2026, 12, 5),
        hasCredentials: true,
      );
      expect(playlist.toString(), isNot(contains('hunter2')));
      expect(playlist.toString(), isNot(contains('alice')));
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
    String idOf(String url) => entryToChannel(
          'p1',
          PlaylistEntry(name: 'News', url: url, kind: MediaKind.live),
        ).id;

    test('a new provider login keeps the id', () {
      const pairs = {
        'http://h:8080/live/ann/old/12.m3u8':
            'http://h:8080/live/bob/n3w/12.m3u8',
        'http://h/ann/old/12': 'http://h/bob/n3w/12',
        'http://h/panel/live/ann/old/12.ts': 'http://h/panel/live/bob/n3w/12.ts',
        'http://ann:old@h/news.m3u8': 'http://bob:n3w@h/news.m3u8',
        'http://h/news.m3u8?token=1&expires=2':
            'http://h/news.m3u8?token=8&expires=9',
        'http://h/play?username=ann&password=old&id=5':
            'http://h/play?username=bob&password=n3w&id=5',
      };
      pairs.forEach((before, after) => expect(idOf(after), idOf(before)));
    });

    test('channels that differ in more than the login keep their own ids', () {
      const pairs = {
        'http://h/live/ann/pw/12.ts': 'http://h/live/ann/pw/13.ts',
        'http://h/play?token=1&id=5': 'http://h/play?token=1&id=6',
        'http://h/news/hd/index.m3u8': 'http://h/news/sd/index.m3u8',
        'http://a/news.m3u8': 'http://b/news.m3u8',
      };
      pairs.forEach((one, other) => expect(idOf(one), isNot(idOf(other))));
    });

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
