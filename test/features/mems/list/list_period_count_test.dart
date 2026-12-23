import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/list/list_period_count.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';

void main() {
  group('ListPeriodCount', () {
    const startOfDay = TimeOfDay(hour: 5, minute: 0);
    final now = DateTime(2026, 11, 9, 10);

    Target countTarget({
      required Period period,
      int value = 2,
    }) =>
        Target(
          memId: 1,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          value: value,
          period: period,
        );

    final latestAct = Act.by(
      1,
      startWhen: DateAndTime(2026, 11, 8, 12),
      endWhen: DateAndTime(2026, 11, 8, 13),
    );

    // 回。1日2回以上なので日次の回数になり、週の目標値にもなる
    const threeTimes = 3;

    Rate countRate({required PeriodUnit periodUnit}) => Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: threeTimes,
          periodUnit: periodUnit,
        );

    final dailyCount = countRate(periodUnit: PeriodUnit.day);
    final weekly = countRate(periodUnit: PeriodUnit.week);

    DateAndTimePeriod? counted({
      Target? target,
      Iterable<Rate> rates = const [],
      Act? act,
      DateTime? at,
    }) =>
        ListPeriodCount.countedPeriod(
          target: target,
          rates: rates,
          latestAct: act,
          startOfDay: startOfDay,
          now: at ?? now,
        );

    test('of is null when the target is not a positive count', () {
      expect(
        ListPeriodCount.of(target: null, value: 1),
        isNull,
      );
      expect(
        ListPeriodCount.of(
          target: countTarget(period: Period.aDay, value: 0),
          value: 1,
        ),
        isNull,
      );
    });

    test('of keeps a positive count target value', () {
      expect(
        ListPeriodCount.of(
          target: countTarget(period: Period.aDay),
          value: 3,
        )?.value,
        3,
      );
    });

    test('period for a day is the logical day of now', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.aDay),
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2026, 11, 9, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('period for a week ends on startOfToday', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.aWeek),
        latestAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('period for a week without a reference act uses toPeriod', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.aWeek),
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('period for a month ends on the logical day of now', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.aMonth),
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2026, 10, 10, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('period for three months ends on the logical day of now', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.threeMonth),
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2026, 8, 10, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('period for a year ends on the logical day of now', () {
      final period = ListPeriodCount.period(
        target: countTarget(period: Period.aYear),
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      );

      expect(period?.start, DateAndTime(2025, 11, 10, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod uses a day count target and ignores rates', () {
      final period = counted(
        target: countTarget(period: Period.aDay),
        rates: [weekly],
        act: latestAct,
      );

      expect(period?.start, DateAndTime(2026, 11, 9, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod uses a week count target and ignores rates', () {
      final period = counted(
        target: countTarget(period: Period.aWeek),
        rates: [dailyCount],
        act: latestAct,
      );

      expect(period?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod uses a month count target and ignores rates', () {
      final period = counted(
        target: countTarget(period: Period.aMonth),
        rates: [weekly],
        act: latestAct,
      );

      expect(period?.start, DateAndTime(2026, 10, 10, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod falls through a time target to rates', () {
      // 分。時間目標なので、日の期間があっても回数には使わない
      const sixtyMinutes = 60;
      final period = counted(
        target: Target(
          memId: 1,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.time,
          value: sixtyMinutes,
          period: Period.aDay,
        ),
        rates: [weekly],
        act: latestAct,
      );

      expect(period?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod uses the daily count before other rates', () {
      final period = counted(
        rates: [weekly, dailyCount],
      );

      expect(period?.start, DateAndTime(2026, 11, 9, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod uses today when that weekday has a daily count of one',
        () {
      // 回。月曜の1日回数。2回未満でもその日の件数を数える
      const mondayCount = 1;
      final mondayOnce = Rate(
        type: TargetType.equalTo,
        periodUnitCount: minimumNaturalAmount,
        unit: TargetUnit.count,
        amount: mondayCount,
        periodUnit: PeriodUnit.day,
        weekdays: const {DateTime.monday},
      );

      final period = counted(rates: [mondayOnce]);

      expect(period?.start, DateAndTime(2026, 11, 9, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod skips a daily count that does not apply today', () {
      // 回。火曜の1日回数。月曜には使わない
      const tuesdayCount = 2;
      // 2026-11-11 は水曜。月火の回数だけがある
      final wednesday = DateTime(2026, 11, 11, 10);
      final tuesdayTwice = Rate(
        type: TargetType.equalTo,
        periodUnitCount: minimumNaturalAmount,
        unit: TargetUnit.count,
        amount: tuesdayCount,
        periodUnit: PeriodUnit.day,
        weekdays: const {DateTime.tuesday},
      );

      expect(
        counted(rates: [tuesdayTwice], at: wednesday),
        isNull,
      );
    });

    test('countedPeriod uses CountPeriod when there is no daily count', () {
      final period = counted(
        rates: [weekly],
        act: latestAct,
      );

      expect(period?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('countedPeriod is null when there is nothing to count', () {
      expect(counted(), isNull);
    });
  });
}
