import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/count_reference_act.dart';
import 'package:mem/features/targets/notify_rate.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/date_and_time/period.dart';

class ClearedTargetDay {
  final DateTime at;

  ClearedTargetDay._(this.at);

  static ClearedTargetDay? of({
    required DateTime? notifyAt,
    required DateTime startOfToday,
    required Iterable<MemNotification>? scheduledNotifications,
    required Target? target,
    required Iterable<Rate> rates,
    required int periodCount,
  }) {
    if (notifyAt == null) return null;
    final targetRate = target == null ? null : Rate.ofTarget(target);
    final effectiveRates =
        rates.isNotEmpty ? rates : [if (targetRate != null) targetRate];
    if (!effectiveRates.any((rate) => _isReached(rate, periodCount))) {
      return null;
    }
    final startOfDay = TimeOfDay.fromDateTime(startOfToday);
    if (!_sameLogicalDay(notifyAt, startOfToday, startOfDay)) return null;

    final notifications = scheduledNotifications ?? const <MemNotification>[];
    final nextStart = startOfToday.add(const Duration(days: 1));
    final nextAt =
        notifications.isEmpty && !NotifyRate.of(rates).stepsByDays
            ? notifyAt.add(const Duration(days: 1))
            : MemNotification.nextNotifyAt(
                  notifications,
                  nextStart,
                  null,
                  rates: rates,
                ) ??
                notifyAt.add(const Duration(days: 1));
    return ClearedTargetDay._(nextAt);
  }

  static DateAndTimePeriod? countPeriod({
    required Iterable<Rate> rates,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    final rate = rates.firstWhereOrNull(_isTarget);
    if (rate == null) return null;
    final current = DateAndTime.from(now, timeOfDay: now);
    return switch (rate.periodUnit) {
      PeriodUnit.week => CountReferenceAct.of(
            latestAct: latestAct,
            scheduleAnchorAct: scheduleAnchorAct,
          )?.week(now, startOfDay) ??
          Period.aWeek.toPeriod(current, startOfDay),
      PeriodUnit.month => Period.aMonth.toPeriod(current, startOfDay),
      PeriodUnit.year => Period.aYear.toPeriod(current, startOfDay),
      PeriodUnit.day => _multiDayPeriod(
          rate.periodUnitCount,
          scheduleAnchorAct ?? latestAct,
          startOfDay,
          now,
        ),
      PeriodUnit.minute || PeriodUnit.hour || PeriodUnit.all => null,
    };
  }

  static bool _isTarget(Rate rate) =>
      rate.unit == TargetUnit.count &&
      switch (rate.periodUnit) {
        PeriodUnit.day =>
          rate.periodUnitCount > minimumNaturalAmount &&
              (rate.amount ?? 0) > minimumNaturalAmount,
        PeriodUnit.week || PeriodUnit.month || PeriodUnit.year => true,
        PeriodUnit.minute || PeriodUnit.hour || PeriodUnit.all => false,
      };

  static bool _isReached(Rate rate, int count) =>
      _isTarget(rate) && count >= rate.measure;

  static bool _sameLogicalDay(DateTime a, DateTime b, TimeOfDay startOfDay) {
    DateAndTime timed(DateTime value) =>
        value is DateAndTime ? value : DateAndTime.from(value, timeOfDay: value);
    final day = timed(a).logicalDay(startOfDay);
    return timed(b).isSameLogicalDay(day, startOfDay);
  }

  static DateAndTimePeriod _multiDayPeriod(
    int days,
    Act? anchor,
    TimeOfDay startOfDay,
    DateTime now,
  ) {
    DateTime dayStart(DateTime value) => Period.aDay
        .toPeriod(DateAndTime.from(value, timeOfDay: value), startOfDay)!
        .start
        .dateTime;

    final today = dayStart(now);
    final anchorDate = anchor?.period?.start?.dateTime;
    final anchorDay = anchorDate == null ? null : dayStart(anchorDate);
    final offset = anchorDay == null || anchorDay.isAfter(today)
        ? days - 1
        : today.difference(anchorDay).inDays % days;
    final start = today.subtract(Duration(days: offset));
    final end = start.add(Duration(days: days));
    return DateAndTimePeriod(
      start: DateAndTime.from(start, timeOfDay: start),
      end: DateAndTime.from(end, timeOfDay: end),
    );
  }
}
