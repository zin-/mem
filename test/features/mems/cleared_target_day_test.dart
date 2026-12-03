import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/cleared_target_day.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  group('ClearedTargetDay.countPeriod', () {
    const startOfDay = TimeOfDay(hour: 5, minute: 0);
    final now = DateTime(2026, 11, 9, 10);
    // 日。2日に3回の複数日目標
    const twoDays = 2;
    // 回。2日に3回の目標値
    const threeTimes = 3;

    final latestAct = Act.by(
      1,
      startWhen: DateAndTime(2026, 11, 8, 12),
      endWhen: DateAndTime(2026, 11, 8, 13),
    );

    test(
        'covers week, month, year, and multi-day count rates and ignores 1 per N days',
        () {
      final weekly = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.week,
      );
      final monthly = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.month,
      );
      final yearly = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.year,
      );
      final threePerTwoDays = Rate(
        type: TargetType.equalTo,
        periodUnitCount: twoDays,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.day,
      );
      final onePerTwoDays = Rate(
        type: TargetType.equalTo,
        periodUnitCount: twoDays,
        unit: TargetUnit.count,
        amount: 1,
        periodUnit: PeriodUnit.day,
      );

      final weekPeriod = ClearedTargetDay.countPeriod(
        rates: [weekly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      );
      expect(weekPeriod?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(weekPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final monthPeriod = ClearedTargetDay.countPeriod(
        rates: [monthly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      );
      expect(monthPeriod?.start, DateAndTime(2026, 10, 10, 5, 0));
      expect(monthPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final yearPeriod = ClearedTargetDay.countPeriod(
        rates: [yearly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      );
      expect(yearPeriod?.start, DateAndTime(2025, 11, 10, 5, 0));
      expect(yearPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final multiDayPeriod = ClearedTargetDay.countPeriod(
        rates: [threePerTwoDays],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      );
      expect(multiDayPeriod?.start, DateAndTime(2026, 11, 8, 5, 0));
      expect(multiDayPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      expect(
        ClearedTargetDay.countPeriod(
          rates: [onePerTwoDays],
          latestAct: latestAct,
          scheduleAnchorAct: latestAct,
          startOfDay: startOfDay,
          now: now,
        ),
        isNull,
      );
    });
  });
}
