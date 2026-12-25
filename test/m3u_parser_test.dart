import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/m3u_parser.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';

void main() {
  group('parseM3u', () {
    test('keeps a channel with a stray quote in its attributes', () {
      const names = {
        '#EXTINF:-1 tvg-name="News 24" HD" group-title="News",News 24':
            'News 24',
        '#EXTINF:-1 tvg-name="A" HD" group-title="News",News, late':
            'News, late',
        '#EXTINF:-1 tvg-name="A" B" group-title="News",The "Best" TV':
            'The "Best" TV',
      };
      names.forEach((line, name) {
        final entries = parseM3u('#EXTM3U\n$line\nhttp://h/a.m3u8\n');
        expect(entries.map((entry) => entry.name), [name], reason: line);
        expect(entries.single.group, 'News');
      });
    });

    test('parses name, group, logo, tvg-id, tvg-country', () {
      const source = '''
#EXTM3U
#EXTINF:-1 tvg-id="a.us" tvg-logo="http://l/a.png" tvg-country="US" group-title="News",Alpha TV
http://h/a.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, const [
        PlaylistEntry(
          name: 'Alpha TV',
          url: 'http://h/a.m3u8',
          kind: MediaKind.live,
          group: 'News',
          logo: 'http://l/a.png',
          tvgId: 'a.us',
          country: 'US',
        ),
      ]);
    });

    test('keeps commas inside quoted attributes', () {
      const source = '''
#EXTM3U
#EXTINF:-1 group-title="News, Sports",Beta
http://h/beta.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, hasLength(1));
      expect(entries.first.group, 'News, Sports');
      expect(entries.first.name, 'Beta');
    });

    test('handles BOM, CRLF and blank lines', () {
      const source =
          '\uFEFF#EXTM3U\r\n\r\n#EXTINF:-1 group-title="Doc",Gamma\r\n\r\nhttps://h/gamma.m3u8\r\n\r\n';

      final entries = parseM3u(source);

      expect(entries, const [
        PlaylistEntry(
          name: 'Gamma',
          url: 'https://h/gamma.m3u8',
          kind: MediaKind.live,
          group: 'Doc',
        ),
      ]);
    });

    test('ignores orphan EXTVLCOPT before a valid entry', () {
      const source = '''
#EXTM3U
#EXTVLCOPT:http-referrer=http://x/
#EXTVLCOPT:http-user-agent=OrphanAgent/1.0
#EXTINF:-1,A
http://h/a.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, hasLength(1));
      expect(entries.first.name, 'A');
      expect(entries.first.referrer, isNull);
      expect(entries.first.userAgent, isNull);
    });

    test('options after EXTINF still apply', () {
      const source = '''
#EXTM3U
#EXTINF:-1,First
#EXTVLCOPT:http-user-agent=CustomAgent/2.0
#EXTVLCOPT:http-referrer=https://ref.example.com/
http://h/first.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, hasLength(1));
      expect(entries[0].userAgent, 'CustomAgent/2.0');
      expect(entries[0].referrer, 'https://ref.example.com/');
    });

    test('options do not leak into the next entry', () {
      const source = '''
#EXTM3U
#EXTINF:-1,First
#EXTVLCOPT:http-user-agent=CustomAgent/2.0
#EXTVLCOPT:http-referrer=https://ref.example.com/
http://h/first.m3u8
#EXTINF:-1,Second
http://h/second.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, hasLength(2));
      expect(entries[0].userAgent, 'CustomAgent/2.0');
      expect(entries[0].referrer, 'https://ref.example.com/');
      expect(entries[1].userAgent, isNull);
      expect(entries[1].referrer, isNull);
    });

    test('skips orphan and malformed lines', () {
      const source = '''
#EXTM3U
http://h/orphan-before.m3u8
#EXTINF:-1,Stray With No Url
#EXTINF:-1 group-title="Broken
#EXTINF:-1,Valid Channel
http://h/valid.m3u8
#EXTINF:-1,Trailing Stray
''';

      final entries = parseM3u(source);

      expect(entries, const [
        PlaylistEntry(
          name: 'Valid Channel',
          url: 'http://h/valid.m3u8',
          kind: MediaKind.live,
        ),
      ]);
    });

    test('display name may contain quotes', () {
      const source = '''
#EXTM3U
#EXTINF:-1 group-title="News",Channel "HD" 1, Plus
http://h/hd.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, hasLength(1));
      expect(entries.first.group, 'News');
      expect(entries.first.name, 'Channel "HD" 1, Plus');
    });

    test('drops non-http urls', () {
      const source = '''
#EXTM3U
#EXTINF:-1,RTMP Stream
rtmp://h/live
#EXTINF:-1,Local File
file:///tmp/video.mp4
#EXTINF:-1,Script
javascript:alert(1)
#EXTINF:-1,HTTP Stream
http://h/http.m3u8
#EXTINF:-1,HTTPS Stream
https://h/https.m3u8
''';

      final entries = parseM3u(source);

      expect(entries.map((e) => e.name).toList(), [
        'HTTP Stream',
        'HTTPS Stream',
      ]);
    });

    test('infers kind from URL alone regardless of group', () {
      const source = '''
#EXTM3U
#EXTINF:-1 group-title="Action",Film Path
http://h/movie/123.mp4
#EXTINF:-1 group-title="Drama",Series Path
http://h/series/9/1.mkv
#EXTINF:-1 group-title="News",Live Path
http://h/live/user/pass/55.ts
#EXTINF:-1 group-title="Movies",VOD Movie
http://h/film.mkv
#EXTINF:-1 group-title="TV Series",VOD In Series Group
http://h/film.mkv
#EXTINF:-1 group-title="Movies",Live In Movies Group
http://h/a.m3u8
#EXTINF:-1 group-title="Film News",Live In Film News Group
http://h/a.m3u8
#EXTINF:-1 group-title="Series",Live In Series Group
http://h/a.m3u8
#EXTINF:-1 group-title="VOD",Live In VOD Group
http://h/a.m3u8
''';

      final entries = parseM3u(source);

      expect(entries.map((e) => e.kind).toList(), [
        MediaKind.movie,
        MediaKind.series,
        MediaKind.live,
        MediaKind.movie,
        MediaKind.movie,
        MediaKind.live,
        MediaKind.live,
        MediaKind.live,
        MediaKind.live,
      ]);
    });

    test('skips entries with an empty display name even if tvg-name is set',
        () {
      const source = '''
#EXTM3U
#EXTINF:-1 tvg-name="Alpha",
http://h/streams/fallback_channel.m3u8
''';

      expect(parseM3u(source), isEmpty);
    });

    test('ignores malformed directives such as #EXTINFX', () {
      const source = '''
#EXTM3U
#EXTINFX:-1,Fake
http://h/fake.m3u8
#EXTINF:-1,Real
http://h/real.m3u8
''';

      final entries = parseM3u(source);

      expect(entries.map((e) => e.name), ['Real']);
      expect(looksLikeM3u('#EXTINFX:-1,Fake\nhttp://h/a.m3u8'), isFalse);
    });

    test('skips entries with no name at all', () {
      const source = '''
#EXTM3U
#EXTINF:-1,
http://h/user/pass/
#EXTINF:-1 tvg-name="   ",   
http://h/user/pass/stream.m3u8
''';

      final entries = parseM3u(source);

      expect(entries, isEmpty);
      expect(
        entries.where((e) => e.name == 'pass' || e.name == 'user'),
        isEmpty,
      );
    });
  });

  group('looksLikeM3u', () {
    test('looksLikeM3u rejects html', () {
      expect(looksLikeM3u('<html><body>Login</body></html>'), isFalse);
      expect(looksLikeM3u(''), isFalse);
      expect(
        looksLikeM3u('\uFEFF   \n#EXTM3U\n#EXTINF:-1,A\nhttp://h/a'),
        isTrue,
      );
      expect(looksLikeM3u('#EXTINF:-1,A\nhttp://h/a'), isTrue);
    });
  });

  group('looksLikeHlsManifest', () {
    test('detects HLS manifests', () {
      const mediaManifest = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:10
#EXT-X-MEDIA-SEQUENCE:0
#EXTINF:10.0,
http://h/seg1.ts
''';
      const masterManifest = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1280000
http://h/low.m3u8
''';
      const channelList = '''
#EXTM3U
#EXTINF:-1 group-title="News",Alpha TV
http://h/a.m3u8
''';

      expect(looksLikeHlsManifest(mediaManifest), isTrue);
      expect(looksLikeHlsManifest(masterManifest), isTrue);
      expect(looksLikeHlsManifest(channelList), isFalse);
    });
  });

  group('parseM3uInBackground', () {
    test('parseM3uInBackground matches parseM3u', () async {
      const source = '''
#EXTM3U
#EXTINF:-1 tvg-id="a.us" group-title="News",Alpha TV
#EXTVLCOPT:http-user-agent=Agent/1
http://h/a.m3u8
#EXTINF:-1,Movie
http://h/movie/1.mp4
''';

      final syncResult = parseM3u(source);
      final asyncResult = await parseM3uInBackground(source);

      expect(asyncResult, syncResult);
    });
  });
}
