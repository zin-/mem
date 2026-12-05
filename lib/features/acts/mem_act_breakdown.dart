import 'package:mem/features/acts/act_count.dart';
import 'package:mem/features/acts/act_duration.dart';

class MemActBreakdown {
  final ActCount ownCount;
  final ActDuration ownDuration;
  final List<ChildMemActTotal> children;

  MemActBreakdown._(this.ownCount, this.ownDuration, this.children);

  static MemActBreakdown? of({
    required int memId,
    required Map<int, List<int>> childIdsByParentId,
    required Iterable<ActCount> counts,
    required Iterable<ActDuration> durations,
  }) {
    final countByMemId = _singleByMemId(counts, (count) => count.memId);
    if (countByMemId == null) return null;
    final durationByMemId =
        _singleByMemId(durations, (duration) => duration.memId);
    if (durationByMemId == null) return null;

    final children = <ChildMemActTotal>[];
    for (final childId in childIdsByParentId[memId] ?? const <int>[]) {
      final total = _totalFrom(
        childId,
        childIdsByParentId,
        countByMemId,
        durationByMemId,
        <int>{},
      );
      children.add(ChildMemActTotal._(childId, total.count, total.duration));
    }

    return MemActBreakdown._(
      countByMemId[memId] ?? ActCount.from(memId: memId, value: 0),
      durationByMemId[memId] ??
          ActDuration.from(memId: memId, value: Duration.zero),
      children,
    );
  }

  static Map<int, T>? _singleByMemId<T>(
    Iterable<T> values,
    int Function(T value) memIdOf,
  ) {
    final byMemId = <int, T>{};
    for (final value in values) {
      final id = memIdOf(value);
      if (byMemId.containsKey(id)) return null;
      byMemId[id] = value;
    }
    return byMemId;
  }

  static ({int count, Duration duration}) _totalFrom(
    int memId,
    Map<int, List<int>> childIdsByParentId,
    Map<int, ActCount> counts,
    Map<int, ActDuration> durations,
    Set<int> seen,
  ) {
    if (!seen.add(memId)) {
      return (count: 0, duration: Duration.zero);
    }

    var count = counts[memId]?.value ?? 0;
    var duration = durations[memId]?.value ?? Duration.zero;
    for (final childId in childIdsByParentId[memId] ?? const <int>[]) {
      final child = _totalFrom(
        childId,
        childIdsByParentId,
        counts,
        durations,
        seen,
      );
      count += child.count;
      duration += child.duration;
    }
    return (count: count, duration: duration);
  }
}

// 和は子の ActCount にしない。孫の記録は孫の mem のものだから
class ChildMemActTotal {
  final int memId;
  final int count;
  final Duration duration;

  ChildMemActTotal._(this.memId, this.count, this.duration);
}
