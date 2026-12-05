import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/data/xtream_url.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';

void main() {
  group('normalizeXtreamServer', () {
    test('normalizes valid http and https server URLs', () {
      expect(normalizeXtreamServer('http://h:8080'), 'http://h:8080');
      expect(normalizeXtreamServer('http://h:8080/'), 'http://h:8080');
      expect(
        normalizeXtreamServer('http://h:8080/get.php?username=a&password=b'),
        'http://h:8080',
      );
      expect(normalizeXtreamServer('https://h/panel/'), 'https://h/panel');
      expect(
        normalizeXtreamServer('https://u:p@h/panel/get.php?foo=bar#frag'),
        'https://h/panel',
      );
    });

    test('returns null for non-http or invalid inputs', () {
      expect(normalizeXtreamServer(''), isNull);
      expect(normalizeXtreamServer('ftp://h:8080'), isNull);
      expect(normalizeXtreamServer('http:///path'), isNull);
      expect(normalizeXtreamServer('not a url'), isNull);
    });
  });

  group('xtreamPlaylistUrl', () {
    test('builds get.php request URL for supported server formats', () {
      const creds = PlaylistCredentials(username: 'alice', password: 'secret');

      expect(
        xtreamPlaylistUrl('http://h:8080', creds),
        'http://h:8080/get.php?username=alice&password=secret&type=m3u_plus&output=m3u8',
      );
      expect(
        xtreamPlaylistUrl('http://h:8080/', creds),
        'http://h:8080/get.php?username=alice&password=secret&type=m3u_plus&output=m3u8',
      );
      expect(
        xtreamPlaylistUrl('http://h:8080/get.php?username=a&password=b', creds),
        'http://h:8080/get.php?username=alice&password=secret&type=m3u_plus&output=m3u8',
      );
      expect(
        xtreamPlaylistUrl('https://h/panel/', creds),
        'https://h/panel/get.php?username=alice&password=secret&type=m3u_plus&output=m3u8',
      );
    });

    test('percent-encodes special characters in credentials accurately', () {
      const specialPassword = 'p@ss:w/rd#&+ %ü';
      const specialUsername = 'u@x:1/2';
      const creds = PlaylistCredentials(
        username: specialUsername,
        password: specialPassword,
      );

      final result = xtreamPlaylistUrl('https://h:8443/panel/', creds);
      final parsed = Uri.parse(result);

      expect(parsed.queryParameters['username'], specialUsername);
      expect(parsed.queryParameters['password'], specialPassword);
      expect(parsed.queryParameters['type'], 'm3u_plus');
      expect(parsed.queryParameters['output'], 'm3u8');
    });
  });

  group('splitUserInfo', () {
    test('extracts and decodes userinfo from URL', () {
      final result = splitUserInfo('https://u%40x:p%3Aw@h/l.m3u');

      expect(result.url, 'https://h/l.m3u');
      expect(
        result.credentials,
        const PlaylistCredentials(username: 'u@x', password: 'p:w'),
      );
    });

    test('allows empty password when colon is omitted', () {
      final result = splitUserInfo('https://alice@h/l.m3u?x=1');

      expect(result.url, 'https://h/l.m3u?x=1');
      expect(
        result.credentials,
        const PlaylistCredentials(username: 'alice', password: ''),
      );
    });

    test('returns input unchanged and null credentials when no userinfo', () {
      const input = 'https://h/l.m3u?token=abc';
      final result = splitUserInfo(input);

      expect(result.url, input);
      expect(result.credentials, isNull);
    });

    test('strips userinfo and returns null credentials when username is empty',
        () {
      final result = splitUserInfo('https://:pw@h/l.m3u');

      expect(result.url, 'https://h/l.m3u');
      expect(result.credentials, isNull);
    });

    test('throws fixed FormatException on malformed percent-encoding', () {
      expect(
        () => splitUserInfo('https://u:%FF@h/l.m3u'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              'Malformed login in address.',
              isNot(contains('u')),
              isNot(contains('%FF')),
              isNot(contains('h')),
            ),
          ),
        ),
      );
    });
  });
}
