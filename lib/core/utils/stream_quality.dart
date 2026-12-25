import 'dart:math' as math;

import 'package:tiwee/domain/entities/channel_entity.dart';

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

/// The rows of the quality menu for a channel that comes in [heights]: Auto (0)
/// and every height, or the only one it has, or just Auto when none is known.
List<int> qualityChoices(Iterable<int> heights) {
  final known = trackHeights(heights);
  return known.length == 1 ? known : [0, ...known];
}

/// The source to play for [height], given the [heights] each source comes in:
/// [current] when it has it, or when no source does, so that nothing restarts
/// without need.
int sourceForHeight(List<List<int>> heights, int current, int height) {
  if (heights[current].contains(height)) return current;
  final other = heights.indexWhere((own) => own.contains(height));
  return other < 0 ? current : other;
}

/// The source with the greatest height, [current] unless another beats it.
int bestSource(List<List<int>> heights, int current) {
  int top(int source) => heights[source].fold(0, math.max);
  var best = current;
  for (var i = 0; i < heights.length; i++) {
    if (top(i) > top(best)) best = i;
  }
  return best;
}
