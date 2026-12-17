import 'package:material_ui/material_ui.dart';

class Routine {
  final TimeOfDay? timeOfDay;
  final Set<int> weekdays;

  Routine._(this.timeOfDay, this.weekdays);

  static Routine? of({
    TimeOfDay? timeOfDay,
    Iterable<int>? weekdays,
  }) {
    final days = Set<int>.unmodifiable(<int>{...?weekdays});
    if (timeOfDay == null && days.isEmpty) return null;
    return Routine._(timeOfDay, days);
  }

  // 曜日が空なのは、時刻だけの Routine がすべての日だから
  bool includes(DateTime day) =>
      weekdays.isEmpty || weekdays.contains(day.weekday);
}
