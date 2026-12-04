import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/count_reference_act.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/period.dart';

class CountPeriod {
  final DateAndTimePeriod period;

  CountPeriod._(this.period);

  static CountPeriod? of({
    required Iterable<Rate> rates,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    final current = DateAndTime.from(now, timeOfDay: now);
    for (final rate in rates) {
      if (rate.unit != TargetUnit.count) continue;
      final period = switch (rate.periodUnit) {
        PeriodUnit.week => CountReferenceAct.of(
              latestAct: latestAct,
              scheduleAnchorAct: scheduleAnchorAct,
            )?.week(now, startOfDay) ??
            Period.aWeek.toPeriod(current, startOfDay),
        PeriodUnit.month => Period.aMonth.toPeriod(current, startOfDay),
        PeriodUnit.year => Period.aYear.toPeriod(current, startOfDay),
        PeriodUnit.day
            when rate.periodUnitCount > minimumNaturalAmount &&
                (rate.amount ?? 0) > minimumNaturalAmount =>
          _multiDayPeriod(
            rate.periodUnitCount,
            scheduleAnchorAct ?? latestAct,
            startOfDay,
            now,
          ),
        PeriodUnit.day ||
        PeriodUnit.minute ||
        PeriodUnit.hour ||
        PeriodUnit.all =>
          null,
      };
      if (period == null) continue;
      return CountPeriod._(period);
    }
    return null;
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
