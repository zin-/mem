import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/count_period.dart';
import 'package:mem/features/mems/count_reference_act.dart';
import 'package:mem/features/mems/count_target.dart';
import 'package:mem/features/mems/today_act_count.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

class ListPeriodCount {
  final int value;

  ListPeriodCount._(this.value);

  static ListPeriodCount? of({
    required Target? target,
    required int value,
  }) {
    if (CountTarget.of(target, 0) == null) return null;
    return ListPeriodCount._(value);
  }

  static DateAndTimePeriod? period({
    required Target target,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    if (target.period == Period.aDay) {
      return Period.aDay.toPeriod(
        DateAndTime.from(now, timeOfDay: now),
        startOfDay,
      );
    }
    if (target.period == Period.aWeek) {
      return CountReferenceAct.of(
            latestAct: latestAct,
            scheduleAnchorAct: scheduleAnchorAct,
          )?.week(now, startOfDay) ??
          Period.aWeek.toPeriod(
            DateAndTime.from(now, timeOfDay: now),
            startOfDay,
          );
    }
    if (target.period == Period.aMonth ||
        target.period == Period.threeMonth ||
        target.period == Period.aYear) {
      return target.period.toPeriod(
        DateAndTime.from(now, timeOfDay: now),
        startOfDay,
      );
    }
    return null;
  }

  static DateAndTimePeriod? countedPeriod({
    required Target? target,
    required Iterable<Rate> rates,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    // CountTarget は件数を見ない。正の回数目標かどうかだけを見る
    const ignoredCount = 0;
    final countTarget = CountTarget.of(target, ignoredCount);
    if (countTarget != null) {
      final fromTarget = period(
        target: countTarget.target,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
        startOfDay: startOfDay,
        now: now,
      );
      if (fromTarget != null) return fromTarget;
    }
    final day = DateAndTime.from(now, timeOfDay: now).logicalDay(startOfDay);
    if (rates.any((rate) => rate.isOneDayCount && rate.appliesOn(day))) {
      return TodayActCount.period(now, startOfDay);
    }
    return CountPeriod.of(
      rates: rates,
      latestAct: latestAct,
      scheduleAnchorAct: scheduleAnchorAct,
      startOfDay: startOfDay,
      now: now,
    )?.period;
  }
}
