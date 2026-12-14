import 'package:tiwee/domain/entities/channel_entity.dart';

const List<int> kQualityPresets = [720, 480, 360, 240];

String qualityLabel(int maxHeight) => maxHeight == 0 ? 'Auto' : '${maxHeight}p';

/// The order sources are tried in, starting at [start] and continuing down the
/// list, then wrapping round to the ones before it. Trying the lighter sources
/// that follow a fitting one first is what a poor connection wants.
List<int> sourceOrder(int count, int start) {
  if (count <= 0) return const [];
  final first = (start >= 0 && start < count) ? start : 0;
  return [for (var k = 0; k < count; k++) (first + k) % count];
}

int startIndexForCap(List<StreamEntity> streams, int maxHeight) {
  if (maxHeight <= 0 || streams.isEmpty) return 0;
  var hasValidRank = false;
  for (final stream in streams) {
    if (stream.qualityRank > 0) {
      hasValidRank = true;
      break;
    }
  }
  if (!hasValidRank) return 0;

  // First index whose qualityRank is > 0 and <= maxHeight
  for (var i = 0; i < streams.length; i++) {
    final rank = streams[i].qualityRank;
    if (rank > 0 && rank <= maxHeight) {
      return i;
    }
  }

  // If none fits, the index of the stream with the lowest rank > 0 (first one on ties)
  int? bestIndex;
  int? lowestRank;
  for (var i = 0; i < streams.length; i++) {
    final rank = streams[i].qualityRank;
    if (rank > 0) {
      if (lowestRank == null || rank < lowestRank) {
        lowestRank = rank;
        bestIndex = i;
      }
    }
  }

  return bestIndex ?? 0;
}

int? targetHeight(List<int> heights, int maxHeight) {
  if (maxHeight <= 0) return null;
  final positive = heights.where((h) => h > 0).toList();
  if (positive.isEmpty) return null;

  // Largest height <= maxHeight
  int? largestUnder;
  for (final h in positive) {
    if (h <= maxHeight) {
      if (largestUnder == null || h > largestUnder) {
        largestUnder = h;
      }
    }
  }
  if (largestUnder != null) return largestUnder;

  // If none fits, the smallest positive height
  int? smallest;
  for (final h in positive) {
    if (smallest == null || h < smallest) {
      smallest = h;
    }
  }
  return smallest;
}

List<int> trackHeights(Iterable<int?> heights) {
  final distinct = <int>{};
  for (final h in heights) {
    if (h != null && h > 0) {
      distinct.add(h);
    }
  }
  final sorted = distinct.toList()..sort((a, b) => b.compareTo(a));
  return sorted;
}

List<int> qualityChoices(List<int> trackHeights) {
  final distinct = <int>{};
  for (final h in kQualityPresets) {
    if (h > 0) distinct.add(h);
  }
  for (final h in trackHeights) {
    if (h > 0) distinct.add(h);
  }
  final sorted = distinct.toList()..sort((a, b) => b.compareTo(a));
  return [0, ...sorted];
}
