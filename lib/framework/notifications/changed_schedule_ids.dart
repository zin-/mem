import 'schedule.dart';

class ChangedScheduleIds {
  final List<int> ids;

  ChangedScheduleIds._(this.ids);

  static ChangedScheduleIds? of({
    required Iterable<Schedule> before,
    required Iterable<Schedule> after,
  }) {
    final changed = _changedIds(before, after);
    if (changed.isEmpty) return null;
    return ChangedScheduleIds._(changed);
  }

  static List<int> _changedIds(
    Iterable<Schedule> before,
    Iterable<Schedule> after,
  ) {
    final afterAt = _startAtById(after);
    final seen = <int>{};
    final changed = <int>[];
    for (final schedule in before) {
      seen.add(schedule.id);
      if (_startAt(schedule) != afterAt[schedule.id]) {
        changed.add(schedule.id);
      }
    }
    for (final schedule in after) {
      if (seen.contains(schedule.id)) continue;
      if (_startAt(schedule) != null) changed.add(schedule.id);
    }
    return changed;
  }

  static Map<int, DateTime?> _startAtById(Iterable<Schedule> schedules) => {
        for (final schedule in schedules) schedule.id: _startAt(schedule),
      };

  static DateTime? _startAt(Schedule schedule) =>
      schedule is TimedSchedule ? schedule.startAt : null;
}
