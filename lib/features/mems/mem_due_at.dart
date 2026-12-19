import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/count_target.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/next_at_after_last_act.dart';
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

  static DateTime? choose({
    required DateTime? withBase,
    required DateTime? withoutBase,
    required TimeOfDay startOfDay,
    required Target? target,
    required Iterable<Rate> rates,
    required int periodCount,
    required Act? latestAct,
  }) {
    final notify = NotifyRate.of(rates);
    final goal = notify.dailyCount ??
        (target != null && target.acceptsSecondsAfterLastAct
            ? target.value
            : null);
    if (goal == null) {
      return withBase;
    }
    if (periodCount >= goal || latestAct?.isSkipped == true) {
      return withBase;
    }

    final end = latestAct?.period?.end;
    final intervalAt = NextAtAfterLastAct.of(
      target: target,
      seconds: notify.intervalSeconds ?? target?.secondsAfterLastAct,
      latestAct: latestAct,
    )?.at;
    if (end == null ||
        intervalAt == null ||
        !_sameLogicalDay(end, intervalAt, startOfDay)) {
      return withoutBase;
    }
    if (_shouldReplaceIntervalWithFirstFixedTime(
      end: end,
      intervalAt: intervalAt,
      startOfDay: startOfDay,
      firstFixedAt: withoutBase,
    )) {
      return withoutBase;
    }
    return intervalAt;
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

  static DateTime _dateOnly(DateTime dateTime) =>
      DateTime(dateTime.year, dateTime.month, dateTime.day);

  static DateTime? _afterSkipFloor(
    DateTime? notifyAt,
    Act? latestAct,
    Iterable<MemNotification>? scheduledNotifications,
    Iterable<Rate> rates,
    Routine? routine,
  ) {
    if (notifyAt == null || latestAct?.isSkipped != true) {
      return notifyAt;
    }
    final skipEnd = latestAct!.period?.end;
    if (skipEnd == null) {
      return notifyAt;
    }
    final skipDay = _dateOnly(skipEnd.dateTime);
    if (_dateOnly(notifyAt).compareTo(skipDay) > 0) {
      return notifyAt;
    }
    final notifications = scheduledNotifications ?? const <MemNotification>[];
    final span = NotifyDaySpan.of(notifications, rates: rates);
    if (routine == null && notifications.isEmpty && !span.stepsPastSkip) {
      return notifyAt;
    }

    var result = notifyAt;
    if (span.stepsPastSkip) {
      while (_dateOnly(result).compareTo(skipDay) <= 0) {
        result = DateTime(
          result.year,
          result.month,
          result.day + span.days,
          result.hour,
          result.minute,
        );
      }
      return result;
    }

    if (routine != null) {
      while (_dateOnly(result).compareTo(skipDay) <= 0 ||
          !routine.includes(result)) {
        result = result.add(const Duration(days: 1));
      }
      return result;
    }

    final repeatByDayOfWeekWeekdays = notifications
        .where((e) => e.isRepeatByDayOfWeek())
        .map((e) => e.time)
        .whereType<int>()
        .toList();
    if (repeatByDayOfWeekWeekdays.isNotEmpty) {
      while (_dateOnly(result).compareTo(skipDay) <= 0 ||
          !repeatByDayOfWeekWeekdays.contains(result.weekday)) {
        result = result.add(const Duration(days: 1));
      }
      return result;
    }

    if (notifications.any((e) => e.isRepeated())) {
      while (_dateOnly(result).compareTo(skipDay) <= 0) {
        result = result.add(const Duration(days: 1));
      }
    }

    return result;
  }

  static DateAndTime _timed(DateTime value) =>
      value is DateAndTime ? value : DateAndTime.from(value, timeOfDay: value);

  static bool _sameLogicalDay(DateTime a, DateTime b, TimeOfDay startOfDay) {
    final day = _timed(a).logicalDay(startOfDay);
    return _timed(b).isSameLogicalDay(day, startOfDay);
  }

  static bool _shouldReplaceIntervalWithFirstFixedTime({
    required DateTime end,
    required DateTime intervalAt,
    required TimeOfDay startOfDay,
    required DateTime? firstFixedAt,
  }) {
    if (firstFixedAt == null) return false;
    final timedInterval = _timed(intervalAt);
    if (timedInterval.isBefore(timedInterval.atStartOfDay(startOfDay))) {
      return false;
    }
    if (!intervalAt.isBefore(firstFixedAt)) return false;
    final timedEnd = _timed(end);
    return !timedEnd.isAfter(
      timedEnd.logicalDay(startOfDay).atStartOfDay(startOfDay),
    );
  }
}

class MemDueAtSchedule {
  final DateTime? at;
  final Mem _mem;
  final DateTime? _withBase;
  final DateTime? _withoutBase;
  final DateTime? _periodAt;
  final DateTime _startOfToday;
  final Iterable<MemNotification>? _scheduledNotifications;
  final Target? _target;
  final Iterable<Rate> _rates;
  final Routine? _routine;

  MemDueAtSchedule._(
    this.at, {
    required Mem mem,
    required DateTime? withBase,
    required DateTime? withoutBase,
    required DateTime? periodAt,
    required DateTime startOfToday,
    required Iterable<MemNotification>? scheduledNotifications,
    required Target? target,
    required Iterable<Rate> rates,
    required Routine? routine,
  })  : _mem = mem,
        _withBase = withBase,
        _withoutBase = withoutBase,
        _periodAt = periodAt,
        _startOfToday = startOfToday,
        _scheduledNotifications = scheduledNotifications,
        _target = target,
        _rates = rates,
        _routine = routine;

  static MemDueAtSchedule of({
    required Mem mem,
    required DateTime startOfToday,
    Iterable<MemNotification>? memNotifications,
    Target? target,
    Iterable<Rate> rates = const [],
    Routine? routine,
  }) {
    final scheduleAnchor = mem.resolvedScheduleAnchor;
    final scheduledNotifications = memNotifications
        ?.where((e) => e.isEnabled() && !e.isAfterActStarted())
        .toList();
    final notifications = scheduledNotifications ?? const <MemNotification>[];
    final withBase = MemDueAt.nextNotifyAt(
      notifications,
      startOfToday,
      scheduleAnchor,
      rates: rates,
      routine: routine,
    );
    final withoutBase = MemDueAt.nextNotifyAt(
      notifications,
      startOfToday,
      null,
      rates: rates,
      routine: routine,
    );
    final periodAt = MemDueAt._periodAtValue(mem.period, startOfToday);
    return MemDueAtSchedule._(
      MemDueAt._laterOf(periodAt, withBase),
      mem: mem,
      withBase: withBase,
      withoutBase: withoutBase,
      periodAt: periodAt,
      startOfToday: startOfToday,
      scheduledNotifications: scheduledNotifications,
      target: target,
      rates: rates,
      routine: routine,
    );
  }

  DateTime? atFor(int? periodCount) {
    // 取得前の 0 は未達になり、間隔の時刻へ変わる。件数が出るまでずらさない
    const ignoredCount = 0;
    if (periodCount == null && CountTarget.of(_target, ignoredCount) != null) {
      return at;
    }
    return after(periodCount: periodCount ?? ignoredCount);
  }

  // 一覧はここから期間・skip・目標達成へ進む。通知はここで止める
  DateTime? chosen({required int periodCount}) => MemDueAt.choose(
        withBase: _withBase,
        withoutBase: _withoutBase,
        startOfDay: TimeOfDay.fromDateTime(_startOfToday),
        target: _target,
        rates: _rates,
        periodCount: periodCount,
        latestAct: _mem.latestAct,
      );

  DateTime onSelectedWeekday(DateTime at) {
    final routine = _routine;
    if (routine != null) return MemDueAt._onIncludedDay(at, routine);
    return MemDueAt._onSelectedWeekday(
      at,
      _scheduledNotifications ?? const <MemNotification>[],
    );
  }

  DateTime? after({required int periodCount}) {
    final latestAct = _mem.latestAct;
    final candidate = MemDueAt._afterSkipFloor(
      MemDueAt._laterOf(_periodAt, chosen(periodCount: periodCount)),
      latestAct,
      _scheduledNotifications,
      _rates,
      _routine,
    );
    return _afterClearedTargetDay(candidate, periodCount);
  }

  DateTime? _afterClearedTargetDay(DateTime? notifyAt, int periodCount) {
    if (notifyAt == null) return null;
    final targetRate = _target == null ? null : Rate.ofTarget(_target);
    final effectiveRates =
        _rates.isNotEmpty ? _rates : [if (targetRate != null) targetRate];
    if (!effectiveRates.any((rate) => _isReached(rate, periodCount))) {
      return notifyAt;
    }
    final startOfDay = TimeOfDay.fromDateTime(_startOfToday);
    if (!MemDueAt._sameLogicalDay(notifyAt, _startOfToday, startOfDay)) {
      return notifyAt;
    }

    final notifications = _scheduledNotifications ?? const <MemNotification>[];
    final nextStart = _startOfToday.add(const Duration(days: 1));
    final routine = _routine;
    final next = routine == null &&
            notifications.isEmpty &&
            !NotifyRate.of(_rates).stepsByDays
        ? null
        : MemDueAt.nextNotifyAt(
            notifications,
            nextStart,
            null,
            rates: _rates,
            routine: routine,
          );
    return next ?? notifyAt.add(const Duration(days: 1));
  }

  static bool _isClearedTarget(Rate rate) =>
      rate.unit == TargetUnit.count &&
      switch (rate.periodUnit) {
        PeriodUnit.day => rate.periodUnitCount > minimumNaturalAmount &&
            (rate.amount ?? 0) > minimumNaturalAmount,
        PeriodUnit.week || PeriodUnit.month || PeriodUnit.year => true,
        PeriodUnit.minute || PeriodUnit.hour || PeriodUnit.all => false,
      };

  static bool _isReached(Rate rate, int count) =>
      _isClearedTarget(rate) && count >= rate.measure;
}
