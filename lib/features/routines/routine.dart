import 'package:material_ui/material_ui.dart';

class Routine {
  final TimeOfDay? timeOfDay;
  final Set<int> weekdays;
  final Map<int, TimeOfDay> weekdayTimes;

  Routine._(this.timeOfDay, this.weekdays, this.weekdayTimes);

  static Routine? of({
    TimeOfDay? timeOfDay,
    Iterable<int>? weekdays,
    Map<int, TimeOfDay>? weekdayTimes,
  }) {
    final days = Set<int>.unmodifiable(<int>{...?weekdays});
    final times = Map<int, TimeOfDay>.unmodifiable({...?weekdayTimes});
    if (timeOfDay == null && days.isEmpty && times.isEmpty) return null;
    return Routine._(timeOfDay, days, times);
  }

  // 曜日が空なのは、時刻だけの Routine がすべての日だから
  bool includes(DateTime day) =>
      weekdays.isEmpty || weekdays.contains(day.weekday);

  TimeOfDay? timeOn(DateTime day) => weekdayTimes[day.weekday] ?? timeOfDay;

  // 対象の曜日だけ既定時刻を出す。対象外は空
  TimeOfDay? clockOn(int weekday) {
    final override = weekdayTimes[weekday];
    if (override != null) return override;
    if (timeOfDay == null) return null;
    if (weekdays.isEmpty || weekdays.contains(weekday)) return timeOfDay;
    return null;
  }

  static Routine? fromWeekdayClocks(Map<int, TimeOfDay> clocks) {
    if (clocks.isEmpty) return null;
    final days = clocks.keys.toSet();
    final unique = clocks.values.toSet();
    final everyDay = days.length == _weekdayCount;
    if (unique.length == 1) {
      return Routine.of(
        timeOfDay: unique.single,
        weekdays: everyDay ? const <int>{} : days,
      );
    }
    final fallback = clocks[days.reduce((a, b) => a < b ? a : b)]!;
    return Routine.of(
      timeOfDay: fallback,
      weekdays: days,
      weekdayTimes: {
        for (final entry in clocks.entries)
          if (entry.value != fallback) entry.key: entry.value,
      },
    );
  }
}

// 曜日。月曜から日曜まで
const _weekdayCount = 7;
