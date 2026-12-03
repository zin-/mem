import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/cleared_target_day.dart';
import 'package:mem/features/targets/next_at_after_last_act.dart';
import 'package:mem/features/targets/notify_rate.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

class MemNotifyAt {
  final DateTime at;

  MemNotifyAt._(this.at);

  static MemNotifyAt? of({
    required DateAndTimePeriod? period,
    required Act? scheduleAnchor,
    required DateTime startOfToday,
    Iterable<MemNotification>? memNotifications,
    Act? latestAct,
    Target? target,
    Iterable<Rate> rates = const [],
    int todayCount = 0,
  }) {
    final scheduledNotifications = memNotifications?.where(
      (e) => e.isEnabled() && !e.isAfterActStarted(),
    );
    final chosen = _choose(
      withBase: _notificationAt(
        scheduledNotifications,
        startOfToday,
        scheduleAnchor,
        rates,
      ),
      withoutBase: _notificationAt(
        scheduledNotifications,
        startOfToday,
        null,
        rates,
      ),
      startOfDay: TimeOfDay.fromDateTime(startOfToday),
      target: target,
      rates: rates,
      todayCount: todayCount,
      latestAct: latestAct,
    );
    final candidate = _afterSkipFloor(
      _laterOf(_periodAt(period, startOfToday), chosen),
      latestAct,
      scheduledNotifications,
      rates,
    );
    final at = ClearedTargetDay.of(
          notifyAt: candidate,
          startOfToday: startOfToday,
          scheduledNotifications: scheduledNotifications,
          target: target,
          rates: rates,
          periodCount: todayCount,
        )?.at ??
        candidate;
    if (at == null) return null;
    return MemNotifyAt._(at);
  }

  static MemNotifyAt? repeat({
    required Iterable<MemNotification> memNotifications,
    required TimeOfDay startOfDay,
    required Act? latestAct,
    required Act? scheduleAnchor,
    required DateTime now,
    Target? target,
    Iterable<Rate> rates = const [],
    int todayCount = 0,
  }) {
    final span = NotifyDaySpan.of(memNotifications, rates: rates);
    if (latestAct?.isActive == true) return null;
    if (memNotifications.where((e) => !e.isAfterActStarted()).isEmpty &&
        !span.stepsPastSkip) {
      return null;
    }

    final repeatAt = memNotifications
        .singleWhereOrNull((e) => e.isRepeated() && e.isEnabled())
        ?.time;
    final timeOfDay = repeatAt == null
        ? startOfDay
        : TimeOfDay(hour: 0, minute: (repeatAt / 60).floor());

    DateTime atTime(DateTime base) => base.copyWith(
          hour: timeOfDay.hour,
          minute: timeOfDay.minute,
          second: 0,
          millisecond: 0,
          microsecond: 0,
        );

    final withoutBase = atTime(now);
    final withBase = scheduleAnchor == null || !scheduleAnchor.isScheduleAnchor
        ? withoutBase
        : atTime(scheduleAnchor.period?.end ?? now).add(
            Duration(days: span.days),
          );

    var notifyAt = _choose(
      withBase: withBase,
      withoutBase: withoutBase,
      startOfDay: startOfDay,
      target: target,
      rates: rates,
      todayCount: todayCount,
      latestAct: latestAct,
    );

    while (notifyAt != null && now.compareTo(notifyAt) > 0) {
      notifyAt = notifyAt.add(const Duration(days: 1));
    }

    final daysOfWeeks =
        memNotifications.where((e) => e.isRepeatByDayOfWeek() && e.isEnabled());

    while (daysOfWeeks.isNotEmpty &&
        !daysOfWeeks.map((e) => e.time).contains(notifyAt?.weekday)) {
      notifyAt = notifyAt?.add(const Duration(days: 1));
    }

    return MemNotifyAt._(notifyAt!);
  }

  static DateTime? _choose({
    required DateTime? withBase,
    required DateTime? withoutBase,
    required TimeOfDay startOfDay,
    required Target? target,
    required Iterable<Rate> rates,
    required int todayCount,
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
    if (todayCount >= goal || latestAct?.isSkipped == true) {
      return withBase;
    }

    final end = latestAct?.period?.end;
    final intervalAt = NextAtAfterLastAct.of(
      target: target,
      seconds: notify.intervalSeconds ?? target?.secondsAfterLastAct,
      latestAct: latestAct,
    )?.at;
    if (end != null &&
        intervalAt != null &&
        _sameLogicalDay(end, intervalAt, startOfDay)) {
      return intervalAt;
    }
    return withoutBase;
  }

  static DateTime? _notificationAt(
    Iterable<MemNotification>? scheduledNotifications,
    DateTime startOfToday,
    Act? anchor,
    Iterable<Rate> rates,
  ) {
    final notifications = scheduledNotifications ?? const <MemNotification>[];
    if (notifications.isEmpty && !NotifyRate.of(rates).stepsByDays) {
      return null;
    }
    return MemNotification.nextNotifyAt(
      notifications,
      startOfToday,
      anchor,
      rates: rates,
    );
  }

  static DateTime? _periodAt(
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
    if (notifications.isEmpty && !span.stepsPastSkip) {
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
}
