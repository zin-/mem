import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_repeat.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/notify_rate.dart';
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
    DateTime startOfToday, {
    Routine? routine,
    Iterable<Rate> rates = const [],
  }) {
    final day = DateAndTime(at.year, at.month, at.day);
    final repeats = MemRepeat.of(routine: routine, rates: rates) != null;
    if (repeats &&
        TimeOfDay.fromDateTime(at)
            .isBefore(TimeOfDay.fromDateTime(startOfToday))) {
      return day.subtract(const Duration(days: 1));
    }
    return day;
  }

  String shortText(String Function(TimeOfDay time) formatTime) =>
      formatTime(TimeOfDay.fromDateTime(at));

  String text(
    String Function(TimeOfDay time) formatTime,
    String Function(int nDay) formatEveryNDay,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText, {
    Iterable<Rate> rates = const [],
    Routine? routine,
    Iterable<Reminder> reminders = const [],
  }) =>
      _text(
        formatTime,
        formatEveryNDay,
        formatWeekday,
        weekdayOrder,
        buildAfterActStartedNotificationText,
        rates,
        routine,
        reminders,
      );

  String _text(
    String Function(TimeOfDay time) formatTime,
    String Function(int nDay) formatEveryNDay,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText,
    Iterable<Rate> rates,
    Routine? routine,
    Iterable<Reminder> reminders,
  ) {
    final oneLine = _oneLine(
      routine,
      formatWeekday,
      weekdayOrder,
      buildAfterActStartedNotificationText,
      formatTime,
      reminders,
    );
    final parts = <String>[shortText(formatTime)];
    final everyNDays = NotifyRate.of(rates).everyNDays;
    if (everyNDays != null) {
      parts.add(formatEveryNDay(everyNDays));
    }
    if (oneLine != null) {
      parts.add(oneLine);
    }
    return parts.join(', ');
  }

  static String? _oneLine(
    Routine? routine,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
    String Function(String at) buildAfterActStartedNotificationText,
    String Function(TimeOfDay time) formatTime,
    Iterable<Reminder> reminders,
  ) =>
      v(
        () {
          final weekdays = routine?.weekdays ?? const <int>{};
          final afterActStarted = reminders.singleWhereOrNull(
            (reminder) => reminder.kind == ReminderKind.afterActStarted,
          );

          final text = [
            if (weekdays.isNotEmpty)
              _oneLineRepeatByDaysOfWeek(
                weekdays,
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
          'routine': routine,
          'reminders': reminders,
        },
      );

  static String _oneLineRepeatByDaysOfWeek(
    Set<int> weekdays,
    String Function(int weekday) formatWeekday,
    List<int> weekdayOrder,
  ) =>
      v(
        () =>
            weekdayOrder.where(weekdays.contains).map(formatWeekday).join(", "),
        {
          'weekdays': weekdays,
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
      _laterOf(_periodAtValue(period, startOfToday), derived),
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
        ? _nextSlotAfterSkip(
            latestAct!,
            startOfToday,
            startOfDay,
            routine,
            rates,
          )
        : now;
    if (candidate.isBefore(now)) candidate = now;
    var exact = false;
    DateTime settled() => exact
        ? candidate
        : _nextRoutineSlot(candidate, startOfToday, routine, rates);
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
          : _nextRoutineSlot(blocked.at, startOfToday, routine, rates);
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
    Iterable<Rate> rates,
  ) {
    final skipEnd = latestAct.period?.end;
    if (skipEnd == null) {
      return _nextRoutineSlot(startOfToday, startOfToday, routine, rates);
    }
    final skipDay =
        DateAndTime.from(skipEnd, timeOfDay: skipEnd).logicalDay(startOfDay);
    final nextDayStart = DateTime(skipDay.year, skipDay.month, skipDay.day)
        .atStartOfDay(startOfDay)
        .shiftCalendarDays(minimumNaturalAmount);
    return _nextRoutineSlot(nextDayStart, startOfToday, routine, rates);
  }

  static DateTime _nextRoutineSlot(
    DateTime from,
    DateTime startOfToday,
    Routine? routine,
    Iterable<Rate> rates,
  ) {
    final startOfDay = TimeOfDay.fromDateTime(startOfToday);
    var day = DateAndTime.from(from, timeOfDay: from).logicalDay(startOfDay);
    var slot = _slotOn(day, startOfDay, routine);
    while (slot.isBefore(from) || !_includesDay(slot, routine, rates)) {
      day = day.shiftCalendarDays(minimumNaturalAmount);
      slot = _slotOn(day, startOfDay, routine);
    }
    return slot;
  }

  // 対象の日は Routine の曜日か、その曜日の1日回数。どちらも曜日が空なら毎日
  static bool _includesDay(
    DateTime day,
    Routine? routine,
    Iterable<Rate> rates,
  ) {
    final rateDays = <int>{
      for (final rate in rates)
        if (rate.isOneDayCount) ...rate.weekdays,
    };
    if (rateDays.isEmpty) {
      return routine == null || routine.includes(day);
    }
    if (routine != null && routine.weekdays.isEmpty) return true;
    if (routine != null && routine.includes(day)) return true;
    return rateDays.contains(day.weekday);
  }

  static DateTime _slotOn(
    DateAndTime day,
    TimeOfDay startOfDay,
    Routine? routine,
  ) {
    final time = routine?.timeOn(day) ?? startOfDay;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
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
    final day =
        DateAndTime.from(candidate, timeOfDay: candidate).logicalDay(startOfDay);
    for (final rate in rates) {
      if (rate.periodUnit == PeriodUnit.all) {
        continue;
      }
      if (!rate.appliesOn(day)) continue;
      if (_skipsIntervalOn(rate, rates, day)) continue;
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

  static bool _skipsIntervalOn(
    Rate rate,
    Iterable<Rate> rates,
    DateTime day,
  ) {
    if (rate.periodUnit != PeriodUnit.hour &&
        rate.periodUnit != PeriodUnit.minute) {
      return false;
    }
    for (final daily in rates) {
      if (!daily.isOneDayCount || !daily.appliesOn(day)) continue;
      return daily.measure < minimumDailyCountForInterval;
    }
    return false;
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
    final end = latestAct!.period!.end!;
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

  static DateTime _laterOf(DateTime? a, DateTime b) => v(
        () {
          if (a == null) return b;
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
