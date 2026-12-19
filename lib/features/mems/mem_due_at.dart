import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_window.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/time_of_day.dart';

class MemDueAt {
  final DateTime at;

  MemDueAt._(this.at);

  static MemDueAt? from(DateTime? at) => at == null ? null : MemDueAt._(at);

  DateAndTime sectionDate(
    DateTime startOfToday,
    Iterable<MemNotification>? memNotifications,
  ) {
    final day = DateAndTime(at.year, at.month, at.day);
    final scheduled = memNotifications?.where((e) => !e.isAfterActStarted());
    if (scheduled != null &&
        scheduled.isNotEmpty &&
        TimeOfDay.fromDateTime(at)
            .isBefore(TimeOfDay.fromDateTime(startOfToday))) {
      return day.subtract(const Duration(days: 1));
    }
    return day;
  }

  String shortText(String Function(TimeOfDay time) formatTime) =>
      formatTime(TimeOfDay.fromDateTime(at));

  String text(
    Iterable<MemNotification> notifications,
    String Function(TimeOfDay time) formatTime,
    String Function(int nDay) formatEveryNDay,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText, {
    Iterable<Reminder> reminders = const [],
  }) =>
      _text(
        notifications,
        formatTime,
        formatEveryNDay,
        formatWeekday,
        weekdayOrder,
        buildAfterActStartedNotificationText,
        reminders,
      );

  String _text(
    Iterable<MemNotification> notifications,
    String Function(TimeOfDay time) formatTime,
    String Function(int nDay) formatEveryNDay,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText,
    Iterable<Reminder> reminders,
  ) {
    final oneLine = _oneLine(
      notifications,
      formatWeekday,
      weekdayOrder,
      buildAfterActStartedNotificationText,
      formatTime,
      reminders,
    );
    final parts = <String>[shortText(formatTime)];
    for (final notification in notifications) {
      if (notification.isEnabled() && notification.isRepeatByNDay()) {
        parts.add(formatEveryNDay(notification.time!));
      }
    }
    if (oneLine != null) {
      parts.add(oneLine);
    }
    return parts.join(', ');
  }

  static String? _oneLine(
    Iterable<MemNotification> memNotifications,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText,
    String Function(TimeOfDay time) formatTime,
    Iterable<Reminder> reminders,
  ) =>
      v(
        () {
          final enables =
              memNotifications.where((element) => element.isEnabled());
          final repeatByDayOfWeeks =
              enables.where((element) => element.isRepeatByDayOfWeek());
          final afterActStarted = reminders.singleWhereOrNull(
            (reminder) => reminder.kind == ReminderKind.afterActStarted,
          );

          final text = [
            if (repeatByDayOfWeeks.isNotEmpty)
              _oneLineRepeatByDaysOfWeek(
                repeatByDayOfWeeks,
                formatWeekday,
                weekdayOrder,
              ),
            if (afterActStarted != null)
              _oneLineAfterAct(
                afterActStarted,
                buildAfterActStartedNotificationText,
                formatTime,
              ),
          ].join(", ");

          return text.isEmpty ? null : text;
        },
        {
          'memNotifications': memNotifications,
          'reminders': reminders,
        },
      );

  static String _oneLineRepeatByDaysOfWeek(
    Iterable<MemNotification> repeatByDayOfWeeks,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
  ) =>
      v(
        () {
          final selected = repeatByDayOfWeeks.map((e) => e.time!).toSet();
          return weekdayOrder
              .where(selected.contains)
              .map(formatWeekday)
              .join(", ");
        },
        {
          'repeatByDayOfWeeks': repeatByDayOfWeeks,
        },
      );

  static String _oneLineAfterAct(
    Reminder afterActStarted,
    String Function(String at) buildAfterActStartedNotificationText,
    String Function(TimeOfDay time) formatTime,
  ) =>
      buildAfterActStartedNotificationText(
        formatTime(TimeOfDayExt.fromSeconds(afterActStarted.elapsed.inSeconds)),
      );

  static MemDueAt? of({
    required DateTime startOfToday,
    Routine? routine,
    DateTime? now,
    Iterable<Rate> rates = const [],
    Iterable<Act> acts = const [],
    Act? latestAct,
    Act? scheduleAnchorAct,
    DateAndTimePeriod? period,
  }) {
    final derived = _derivedAt(
      startOfToday: startOfToday,
      now: now ?? startOfToday,
      routine: routine,
      rates: rates,
      acts: acts,
      latestAct: latestAct,
      scheduleAnchorAct: scheduleAnchorAct,
    );
    return MemDueAt._(
      _laterOf(_periodAtValue(period, startOfToday), derived) ?? derived,
    );
  }

  // 日。年の窓でも、渡した実績が外れるまで候補を進められる上限
  static const _maxDueAtSteps = 400;

  static DateTime _derivedAt({
    required DateTime startOfToday,
    required DateTime now,
    required Routine? routine,
    required Iterable<Rate> rates,
    required Iterable<Act> acts,
    required Act? latestAct,
    required Act? scheduleAnchorAct,
  }) {
    final startOfDay = TimeOfDay.fromDateTime(startOfToday);
    var candidate = latestAct?.isSkipped == true
        ? _nextSlotAfterSkip(latestAct!, startOfToday, startOfDay, routine)
        : now;
    if (candidate.isBefore(now)) candidate = now;
    var exact = false;
    DateTime settled() =>
        exact ? candidate : _nextRoutineSlot(candidate, startOfToday, routine);
    for (var step = 0; step < _maxDueAtSteps; step++) {
      final blocked = _blockedUntil(
        candidate: candidate,
        startOfDay: startOfDay,
        rates: rates,
        acts: acts,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
      );
      if (blocked == null) return settled();
      final next = blocked.exact
          ? blocked.at
          : _nextRoutineSlot(blocked.at, startOfToday, routine);
      if (!next.isAfter(candidate)) return settled();
      candidate = next;
      exact = blocked.exact;
    }
    return settled();
  }

  static DateTime _nextSlotAfterSkip(
    Act latestAct,
    DateTime startOfToday,
    TimeOfDay startOfDay,
    Routine? routine,
  ) {
    final skipEnd = latestAct.period?.end;
    if (skipEnd == null) {
      return _nextRoutineSlot(startOfToday, startOfToday, routine);
    }
    final skipDay =
        DateAndTime.from(skipEnd, timeOfDay: skipEnd).logicalDay(startOfDay);
    final nextDayStart = DateTime(skipDay.year, skipDay.month, skipDay.day)
        .atStartOfDay(startOfDay)
        .shiftCalendarDays(minimumNaturalAmount);
    return _nextRoutineSlot(nextDayStart, startOfToday, routine);
  }

  static DateTime _nextRoutineSlot(
    DateTime from,
    DateTime startOfToday,
    Routine? routine,
  ) {
    final startOfDay = TimeOfDay.fromDateTime(startOfToday);
    final time = routine?.timeOfDay ?? startOfDay;
    final day = DateAndTime.from(from, timeOfDay: from).logicalDay(startOfDay);
    var slot = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (slot.isBefore(from)) {
      slot = DateAndTime.from(slot, timeOfDay: slot)
          .shiftCalendarDays(minimumNaturalAmount);
    }
    if (routine == null) return slot;
    return _onIncludedDay(slot, routine);
  }

  static ({DateTime at, bool exact})? _blockedUntil({
    required DateTime candidate,
    required TimeOfDay startOfDay,
    required Iterable<Rate> rates,
    required Iterable<Act> acts,
    required Act? latestAct,
    required Act? scheduleAnchorAct,
  }) {
    ({DateTime at, bool exact})? blocked;
    for (final rate in rates) {
      if (rate.periodUnit == PeriodUnit.all) {
        continue;
      }
      final next = _rateBlockedUntil(
        rate: rate,
        candidate: candidate,
        startOfDay: startOfDay,
        acts: acts,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
      );
      if (next == null) continue;
      if (blocked == null || next.at.isAfter(blocked.at)) {
        blocked = next;
      }
    }
    return blocked;
  }

  static ({DateTime at, bool exact})? _rateBlockedUntil({
    required Rate rate,
    required DateTime candidate,
    required TimeOfDay startOfDay,
    required Iterable<Act> acts,
    required Act? latestAct,
    required Act? scheduleAnchorAct,
  }) {
    final window = rate.window(
      now: candidate,
      startOfDay: startOfDay,
      latestAct: latestAct,
      scheduleAnchorAct: scheduleAnchorAct,
    );
    if (window == null) return null;
    if (rate.periodUnit == PeriodUnit.hour ||
        rate.periodUnit == PeriodUnit.minute) {
      return _hourBlockedUntil(
        rate: rate,
        window: window,
        candidate: candidate,
        startOfDay: startOfDay,
        acts: acts,
        latestAct: latestAct,
      );
    }
    if (!rate.isAchieved(_actualIn(rate, window, acts))) return null;
    return (at: window.nextStart, exact: false);
  }

  static ({DateTime at, bool exact})? _hourBlockedUntil({
    required Rate rate,
    required RateWindow window,
    required DateTime candidate,
    required TimeOfDay startOfDay,
    required Iterable<Act> acts,
    required Act? latestAct,
  }) {
    if (!candidate.isBefore(window.nextStart)) return null;
    if (!rate.isAchieved(
      _actualIn(rate, window, acts, latestAct: latestAct),
    )) {
      return null;
    }
    final end = latestAct?.period?.end;
    if (end == null) return null;
    if (_sameLogicalDay(end, window.nextStart, startOfDay)) {
      return (at: window.nextStart, exact: true);
    }
    final endDay = DateAndTime.from(end, timeOfDay: end).logicalDay(startOfDay);
    final nextDayStart = DateTime(endDay.year, endDay.month, endDay.day)
        .atStartOfDay(startOfDay)
        .shiftCalendarDays(minimumNaturalAmount);
    return (at: nextDayStart, exact: false);
  }

  static int _actualIn(
    Rate rate,
    RateWindow window,
    Iterable<Act> acts, {
    Act? latestAct,
  }) =>
      rate.unit == TargetUnit.time
          ? _durationSecondsIn(window, acts, latestAct: latestAct)
          : _countIn(window, acts, latestAct: latestAct);

  static int _durationSecondsIn(
    RateWindow window,
    Iterable<Act> acts, {
    Act? latestAct,
  }) {
    final inWindow = [
      for (final act in acts)
        if (_actStartsIn(act, window)) act,
      if (_latestActEndsAtWindowStart(latestAct, window)) latestAct!,
    ];
    if (inWindow.isEmpty) return 0;
    return ActDuration(memId: inWindow.first.memId, acts: inWindow)
        .value
        .inSeconds;
  }

  static int _countIn(
    RateWindow window,
    Iterable<Act> acts, {
    Act? latestAct,
  }) {
    var count = acts.where((act) => _actStartsIn(act, window)).length;
    if (_latestActEndsAtWindowStart(latestAct, window)) {
      count += minimumNaturalAmount;
    }
    return count;
  }

  static bool _latestActEndsAtWindowStart(Act? latestAct, RateWindow window) =>
      latestAct != null &&
      latestAct.isFinished &&
      !latestAct.isSkipped &&
      latestAct.period?.end?.compareTo(window.period.start) == 0 &&
      !_actStartsIn(latestAct, window);

  static bool _actStartsIn(Act act, RateWindow window) {
    final start = act.period?.start;
    if (start == null || act.isSkipped) return false;
    return window.period.includesStart(start);
  }

  static DateTime? nextNotifyAt(
    Iterable<MemNotification> memNotifications,
    DateTime startOfToday,
    Act? scheduleAnchor, {
    Iterable<Rate> rates = const [],
    Routine? routine,
  }) =>
      v(
        () {
          final enabled = memNotifications
              .where((notification) => notification.isEnabled());
          // 移した Rate の N を、今の repeatByNDay.time として使う
          final span = NotifyDaySpan.of(enabled, rates: rates);
          if (routine == null && enabled.isEmpty && !span.stepsPastSkip) {
            return null;
          } else {
            var notifyAt = startOfToday;

            final time = routine?.timeOfDay;
            if (time != null) {
              notifyAt = _onProcessingDay(startOfToday, time);
            } else if (routine == null) {
              final repeat = enabled.singleWhereOrNull(
                (e) => e.isRepeated(),
              );
              if (repeat != null) {
                notifyAt = _onProcessingDay(
                  startOfToday,
                  TimeOfDayExt.fromSeconds(repeat.time!),
                );
              }
            }

            if (scheduleAnchor != null && scheduleAnchor.isScheduleAnchor) {
              final scheduleAnchorStartIsLessThanToday = scheduleAnchor
                  .period!.start!.dateTime
                  .add(Duration(days: span.days))
                  .compareTo(startOfToday);
              if (scheduleAnchorStartIsLessThanToday > -1) {
                notifyAt = DateTime(
                  scheduleAnchor.period!.start!.dateTime.year,
                  scheduleAnchor.period!.start!.dateTime.month,
                  scheduleAnchor.period!.start!.dateTime.day + span.days,
                  notifyAt.hour,
                  notifyAt.minute,
                );
              }
            }

            if (routine != null) return _onIncludedDay(notifyAt, routine);
            return _onSelectedWeekday(notifyAt, enabled);
          }
        },
        {
          'memNotifications': memNotifications,
          'startOfToday': startOfToday,
          'scheduleAnchor': scheduleAnchor,
          'routine': routine,
        },
      );

  static DateTime _onIncludedDay(DateTime at, Routine routine) {
    var notifyAt = at;
    while (!routine.includes(notifyAt)) {
      notifyAt = notifyAt.add(const Duration(days: 1));
    }
    return notifyAt;
  }

  static DateTime _onSelectedWeekday(
    DateTime at,
    Iterable<MemNotification> notifications,
  ) {
    final weekdays = notifications
        .where((e) => e.isEnabled() && e.isRepeatByDayOfWeek())
        .map((e) => e.time)
        .sorted((a, b) => a!.compareTo(b!));
    if (weekdays.isEmpty) return at;
    var notifyAt = at;
    while (!weekdays.contains(notifyAt.weekday)) {
      notifyAt = notifyAt.add(const Duration(days: 1));
    }
    return notifyAt;
  }

  static DateTime _onProcessingDay(DateTime startOfToday, TimeOfDay time) {
    final onStartDate = DateAndTime(
      startOfToday.year,
      startOfToday.month,
      startOfToday.day,
      time.hour,
      time.minute,
    );
    if (!onStartDate.isBefore(startOfToday)) {
      return onStartDate;
    }
    return onStartDate.shiftCalendarDays(1);
  }

  static DateTime? _periodAtValue(
    DateAndTimePeriod? period,
    DateTime startOfToday,
  ) =>
      period?.start != null || period?.end != null
          ? period?.start != null && period?.end != null
              ? period!.start!.compareTo(startOfToday) < 0
                  ? period.end
                  : period.start
              : period?.start ?? period?.end
          : null;

  static DateTime? _laterOf(DateTime? a, DateTime? b) => v(
        () {
          if (a == null) return b;
          if (b == null) return a;
          return a.compareTo(b) > 0 ? a : b;
        },
        {
          'a': a,
          'b': b,
        },
      );

  static DateAndTime _timed(DateTime value) =>
      value is DateAndTime ? value : DateAndTime.from(value, timeOfDay: value);

  static bool _sameLogicalDay(DateTime a, DateTime b, TimeOfDay startOfDay) {
    final day = _timed(a).logicalDay(startOfDay);
    return _timed(b).isSameLogicalDay(day, startOfDay);
  }
}
