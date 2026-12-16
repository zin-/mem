import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/list/list_period_count.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/period.dart';

class ListActsPeriod {
  final DateAndTimePeriod period;

  ListActsPeriod._(this.period);

  static ListActsPeriod? of({
    required Target? target,
    required Iterable<Rate> rates,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    if (!_needsActs(rates)) return null;
    final period = _period(
      target: target,
      rates: rates,
      latestAct: latestAct,
      scheduleAnchorAct: scheduleAnchorAct,
      startOfDay: startOfDay,
      now: now,
    );
    if (period == null) return null;
    return ListActsPeriod._(period);
  }

  static bool _needsActs(Iterable<Rate> rates) => rates.any(
        (rate) =>
            rate.unit == TargetUnit.time ||
            (rate.unit == TargetUnit.count && !rate.isOneDayCount),
      );

  static DateAndTimePeriod? _period({
    required Target? target,
    required Iterable<Rate> rates,
    required Act? latestAct,
    Act? scheduleAnchorAct,
    required TimeOfDay startOfDay,
    required DateTime now,
  }) {
    final current = DateAndTime.from(now, timeOfDay: now);
    // countedPeriod は回数集計用。時間目標は Target の期間へ落とす
    return ListPeriodCount.countedPeriod(
          target: target,
          rates: rates,
          latestAct: latestAct,
          scheduleAnchorAct: scheduleAnchorAct,
          startOfDay: startOfDay,
          now: now,
        ) ??
        (target == null
            ? null
            : ListPeriodCount.period(
                  target: target,
                  latestAct: latestAct,
                  scheduleAnchorAct: scheduleAnchorAct,
                  startOfDay: startOfDay,
                  now: now,
                ) ??
                target.period.toPeriod(current, startOfDay)) ??
        Period.aDay.toPeriod(current, startOfDay);
  }
}
