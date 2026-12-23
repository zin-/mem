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
}
