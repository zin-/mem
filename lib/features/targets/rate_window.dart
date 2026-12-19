import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

class RateWindow {
  final WithStartAndEnd period;

  RateWindow._(this.period);

  DateTime get nextStart => period.end;

  static RateWindow? of({
    required Rate rate,
    required DateTime now,
    required TimeOfDay startOfDay,
    Act? latestAct,
    Act? scheduleAnchorAct,
  }) {
    final period = _period(
      rate: rate,
      now: now,
      startOfDay: startOfDay,
      latestAct: latestAct,
      scheduleAnchorAct: scheduleAnchorAct,
    );
    if (period == null) return null;
    return RateWindow._(period);
  }

  static WithStartAndEnd? _period({
    required Rate rate,
    required DateTime now,
    required TimeOfDay startOfDay,
    Act? latestAct,
    Act? scheduleAnchorAct,
  }) {
    final current = DateAndTime.from(now, timeOfDay: now);
    return switch (rate.periodUnit) {
      PeriodUnit.minute || PeriodUnit.hour => _afterLastAct(
          rate,
          latestAct,
        ),
      PeriodUnit.day when rate.periodUnitCount > minimumNaturalAmount =>
        _multiDayPeriod(
          rate.periodUnitCount,
          scheduleAnchorAct ?? latestAct,
          startOfDay,
          now,
        ),
      PeriodUnit.day => _trailingDays(current, startOfDay, minimumNaturalAmount),
      PeriodUnit.week => _trailingDays(
          current,
          startOfDay,
          rate.periodUnitCount * DateTime.daysPerWeek,
        ),
      PeriodUnit.month => _trailingMonths(
          current,
          startOfDay,
          rate.periodUnitCount,
        ),
      PeriodUnit.year => _trailingMonths(
          current,
          startOfDay,
          rate.periodUnitCount * DateTime.monthsPerYear,
        ),
      PeriodUnit.all => null,
    };
  }

  static WithStartAndEnd? _afterLastAct(Rate rate, Act? latestAct) {
    if (latestAct == null || !latestAct.isFinished) return null;
    final end = latestAct.period?.end;
    final minutes = rate.lengthInMinutes;
    if (end == null || minutes == null) return null;
    return WithStartAndEnd(end, end.add(Duration(minutes: minutes)));
  }

  static WithStartAndEnd _multiDayPeriod(
    int days,
    Act? anchor,
    TimeOfDay startOfDay,
    DateTime now,
  ) {
    DateAndTime dayStart(DateTime value) => _trailingDays(
          DateAndTime.from(value, timeOfDay: value),
          startOfDay,
          minimumNaturalAmount,
        ).start;

    final today = dayStart(now);
    final anchorDate = anchor?.period?.start;
    final anchorDay = anchorDate == null ? null : dayStart(anchorDate);
    final offset = anchorDay == null || anchorDay.isAfter(today)
        ? days - minimumNaturalAmount
        : anchorDay.calendarDaysUntil(today) % days;
    final start = today.shiftCalendarDays(-offset);
    return WithStartAndEnd(start, start.shiftCalendarDays(days));
  }

  static WithStartAndEnd _trailingDays(
    DateAndTime now,
    TimeOfDay startOfDay,
    int days,
  ) {
    final day = now.logicalDay(startOfDay);
    final base = DateTime(day.year, day.month, day.day).atStartOfDay(startOfDay);
    final end = base.shiftCalendarDays(minimumNaturalAmount);
    return WithStartAndEnd(end.shiftCalendarDays(-days), end);
  }

  static WithStartAndEnd _trailingMonths(
    DateAndTime now,
    TimeOfDay startOfDay,
    int months,
  ) {
    DateAndTime at(int year, int month, int day) =>
        DateTime(year, month, day).atStartOfDay(startOfDay);

    final day = now.logicalDay(startOfDay);
    final base = at(day.year, day.month, day.day);

    DateAndTime shiftMonths(DateAndTime date, int shiftedMonths) {
      final shifted = DateTime(date.year, date.month + shiftedMonths);
      final lastDay = DateTime(shifted.year, shifted.month + 1, 0).day;
      return at(
        shifted.year,
        shifted.month,
        date.day < lastDay ? date.day : lastDay,
      );
    }

    return WithStartAndEnd(
      shiftMonths(base, -months).shiftCalendarDays(minimumNaturalAmount),
      base.shiftCalendarDays(minimumNaturalAmount),
    );
  }
}
