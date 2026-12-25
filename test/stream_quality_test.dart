import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/utils/stream_quality.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';

void main() {
  group('stream_quality utils', () {
    test('qualityLabel', () {
      expect(qualityLabel(0), 'Auto');
      expect(qualityLabel(720), '720p');
    });

    test('sourceOrder', () {
      expect(sourceOrder(3, 2), [2, 0, 1]);
      expect(sourceOrder(3, 5), [0, 1, 2]);
      expect(sourceOrder(0, 0), <int>[]);
      expect(sourceOrder(3, -1), [0, 1, 2]);
    });

    test('startIndexForCap', () {
      final streams = [
        const StreamEntity(url: 'a', title: '1080p', quality: '1080p'),
        const StreamEntity(url: 'b', title: '720p', quality: '720p'),
        const StreamEntity(url: 'c', title: '480p', quality: '480p'),
      ];

      expect(startIndexForCap(streams, 0), 0);
      expect(startIndexForCap([], 720), 0);
      expect(startIndexForCap([const StreamEntity(url: 'a', title: 'unknown')], 720), 0);
      expect(startIndexForCap(streams, 720), 1); // 720p stream is at index 1
      expect(startIndexForCap(streams, 500), 2); // 480p is first <= 500
      expect(startIndexForCap(streams, 200), 2); // none fits -> lowest rank (480p at index 2)
    });

    test('targetHeight', () {
      expect(targetHeight([1080, 720, 480], 600), 480);
      expect(targetHeight([1080, 720], 480), 720); // none fits -> smallest positive (720)
      expect(targetHeight([], 480), null);
      expect(targetHeight([1080, 720], 0), null);
    });

    test('trackHeights', () {
      expect(trackHeights([1080, 720, 720, null, 0, 480]), [1080, 720, 480]);
    });

    test('qualityChoices offers only what the channel has', () {
      expect(qualityChoices([720, 1080, 720]), [0, 1080, 720]);
      expect(qualityChoices([720]), [720]);
      expect(qualityChoices([0]), [0]);
      expect(qualityChoices([]), [0]);
    });

    test('sourceForHeight', () {
      const heights = [
        [1080, 720],
        [720],
        [360],
        <int>[],
      ];
      expect(sourceForHeight(heights, 0, 720), 0);
      expect(sourceForHeight(heights, 1, 720), 1, reason: 'it already plays');
      expect(sourceForHeight(heights, 1, 360), 2);
      expect(sourceForHeight(heights, 3, 480), 3, reason: 'nobody has it');
    });
  });
}
