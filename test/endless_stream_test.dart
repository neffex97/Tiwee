import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/utils/endless_stream.dart';

void main() {
  test('a plain stream gets a length', () {
    for (final url in [
      'http://a.example/live/u/p/12.ts',
      'http://a.example:8080/u/p/12',
      'https://a.example/stream.php?id=4',
      'http://a.example/live.ts?next=list.m3u8',
    ]) {
      expect(endlessStreamDuration(url), isNotNull, reason: url);
    }
  });

  test('a stream with a playlist, or of another kind, does not', () {
    for (final url in [
      'http://a.example/live/12.m3u8',
      'http://a.example/live/12.M3U8?token=1',
      'http://a.example/live/12.mpd',
      'http://a.example/live.ism/Manifest',
      'http://a.example/live.isml/manifest(format=m3u8-aapl)',
      'rtsp://a.example/live',
      'http://[broken',
    ]) {
      expect(endlessStreamDuration(url), isNull, reason: url);
    }
  });
}
