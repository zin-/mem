import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/overdue_mems.dart';
import 'package:mem/features/mems/home/upcoming_mems.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';

class HabitualMem {
  final MemEntity mem;
  final HabitualRank rank;

  HabitualMem._(this.mem, this.rank);

  static HabitualMem of(MemEntity mem, HabitualRank rank) =>
      HabitualMem._(mem, rank);
}

class HabitualRank {
  static const _halfDifference = 0.5;

  final Duration sameWeekdayTime;
  final int sameWeekdayCount;
  final Duration totalTime;
  final int totalCount;

  HabitualRank._(
    this.sameWeekdayTime,
    this.sameWeekdayCount,
    this.totalTime,
    this.totalCount,
  );

  static HabitualRank of({
    required Duration sameWeekdayTime,
    required int sameWeekdayCount,
    required Duration totalTime,
    required int totalCount,
  }) =>
      HabitualRank._(
        sameWeekdayTime,
        sameWeekdayCount,
        totalTime,
        totalCount,
      );

  int compareTo(HabitualRank other) {
    int byMagnitude(int value, int otherValue) {
      final larger = value > otherValue ? value : otherValue;
      if (larger == 0) return 0;
      final difference = (value - otherValue).abs() / larger;
      if (difference <= _halfDifference) return 0;
      return value.compareTo(otherValue);
    }

    final bySameWeekdayTime = byMagnitude(
      sameWeekdayTime.inMicroseconds,
      other.sameWeekdayTime.inMicroseconds,
    );
    if (bySameWeekdayTime != 0) return bySameWeekdayTime;

    final bySameWeekdayCount = byMagnitude(
      sameWeekdayCount,
      other.sameWeekdayCount,
    );
    if (bySameWeekdayCount != 0) return bySameWeekdayCount;

    final byTotalTime = byMagnitude(
      totalTime.inMicroseconds,
      other.totalTime.inMicroseconds,
    );
    if (byTotalTime != 0) return byTotalTime;

    return byMagnitude(totalCount, other.totalCount);
  }
}

class HabitualMems {
  final List<HabitualMem> mems;

  HabitualMems._(this.mems);

  static HabitualMems of(
    Iterable<Act> acts,
    Iterable<MemEntity> mems, {
    required DateTime now,
    required Duration timeRadius,
    Set<int> excludeMemIds = const {},
  }) {
    final ordered = acts.toList()
      ..sort((a, b) {
        final aEnd = a.period?.end;
        final bEnd = b.period?.end;
        if (aEnd == null) return 1;
        if (bEnd == null) return -1;
        return bEnd.compareTo(aEnd);
      });

    var day = DateTime(now.year, now.month, now.day);
    final windows = <DateAndTimePeriod>[_window(now, day, timeRadius)];
    final actsByMemId = <int, List<Act>>{};
    for (final act in ordered) {
      final period = act.period;
      final end = period?.end;
      if (period == null || period.start == null || end == null) continue;
      while (end.isBefore(windows.last.start!)) {
        day = DateTime(day.year, day.month, day.day - 1);
        windows.add(_window(now, day, timeRadius));
        if (windows.length == 3) windows.removeAt(0);
      }
      for (final window in windows) {
        if (!period.overlaps(window)) continue;
        (actsByMemId[act.memId] ??= []).add(act);
        break;
      }
    }

    final ranked = <HabitualMem>[];
    for (final mem in mems) {
      if (excludeMemIds.contains(mem.id)) continue;
      final matched = actsByMemId[mem.id];
      if (matched == null) continue;
      ranked.add(HabitualMem.of(mem, _rank(matched, now: now)));
    }

    ranked.sort((a, b) {
      final byRank = b.rank.compareTo(a.rank);
      if (byRank != 0) return byRank;
      return a.mem.id.compareTo(b.mem.id);
    });

    return HabitualMems._(ranked);
  }

  static HabitualRank _rank(
    Iterable<Act> acts, {
    required DateTime now,
  }) {
    var sameWeekdayTime = Duration.zero;
    var sameWeekdayCount = 0;
    var totalTime = Duration.zero;
    var totalCount = 0;
    for (final act in acts) {
      final duration = act.period?.duration ?? Duration.zero;
      totalTime += duration;
      totalCount += 1;
      if (act.period?.start?.weekday == now.weekday) {
        sameWeekdayTime += duration;
        sameWeekdayCount += 1;
      }
    }
    return HabitualRank.of(
      sameWeekdayTime: sameWeekdayTime,
      sameWeekdayCount: sameWeekdayCount,
      totalTime: totalTime,
      totalCount: totalCount,
    );
  }

  static DateAndTimePeriod _window(
    DateTime now,
    DateTime day,
    Duration timeRadius,
  ) {
    final center = DateTime(
      day.year,
      day.month,
      day.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
      now.microsecond,
    );
    return DateAndTimePeriod(
      start: _time(center.subtract(timeRadius)),
      end: _time(center.add(timeRadius)),
    );
  }

  static DateAndTime _time(DateTime value) => DateAndTime(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      );
}

final habitualMemsProvider =
    FutureProvider.autoDispose<List<HabitualMem>>((ref) {
  ref.listen(loadMemListProvider, (_, __) {});

  final mems = ref.watch(memEntitiesProvider);
  final excludeMemIds = ref.watch(activeMemsProvider)?.memIds ?? const <int>{};
  final timeRadius = Duration(
    hours: ref.watch(preferenceProvider(habitualMemsTimeRadiusKey)),
  );
  final lookback = Duration(
    days: ref.watch(preferenceProvider(habitualMemsLookbackKey)),
  );
  final now = DateTime.now();
  return v(
    () async {
      final acts = await ActQueryService().fetchFinishedStartedAround(
        since: now.subtract(lookback),
        until: now,
      );
      return HabitualMems.of(
        acts.map((act) => act.toDomain()),
        mems,
        now: now,
        timeRadius: timeRadius,
        excludeMemIds: excludeMemIds,
      ).mems;
    },
    {
      'mems': mems,
      'now': now,
      'timeRadius': timeRadius,
      'lookback': lookback,
      'excludeMemIds': excludeMemIds,
    },
  );
});

final shownHabitualMemsProvider = Provider.autoDispose<List<HabitualMem>>((
  ref,
) {
  final excludeMemIds = <int>{
    for (final mem in ref.watch(overdueMemsProvider(DateAndTime.now()))) mem.id,
    for (final mem in ref.watch(upcomingMemsProvider)) mem.id,
  };
  final count = ref.watch(preferenceProvider(habitualMemsCountKey));
  final habitualMems =
      ref.watch(habitualMemsProvider).value ?? const <HabitualMem>[];
  return v(
    () => [
      for (final habitual in habitualMems)
        if (!excludeMemIds.contains(habitual.mem.id)) habitual,
    ].take(count).toList(),
    {
      'habitualMems': habitualMems,
      'excludeMemIds': excludeMemIds,
      'count': count,
    },
  );
});
