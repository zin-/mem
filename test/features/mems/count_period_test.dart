import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/count_period.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  group('CountPeriod.of', () {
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

      final weekPeriod = CountPeriod.of(
        rates: [weekly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      )?.period;
      expect(weekPeriod?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(weekPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final monthPeriod = CountPeriod.of(
        rates: [monthly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      )?.period;
      expect(monthPeriod?.start, DateAndTime(2026, 10, 10, 5, 0));
      expect(monthPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final yearPeriod = CountPeriod.of(
        rates: [yearly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      )?.period;
      expect(yearPeriod?.start, DateAndTime(2025, 11, 10, 5, 0));
      expect(yearPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      final multiDayPeriod = CountPeriod.of(
        rates: [threePerTwoDays],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      )?.period;
      expect(multiDayPeriod?.start, DateAndTime(2026, 11, 8, 5, 0));
      expect(multiDayPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));

      expect(
        CountPeriod.of(
          rates: [onePerTwoDays],
          latestAct: latestAct,
          scheduleAnchorAct: latestAct,
          startOfDay: startOfDay,
          now: now,
        ),
        isNull,
      );
    });

    test('uses the current week when there is no finished act', () {
      final weekly = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.week,
      );

      final weekPeriod = CountPeriod.of(
        rates: [weekly],
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      )?.period;

      expect(weekPeriod?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(weekPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('starts a multi-day period before today when there is no anchor', () {
      // 日。アンカーが無いとき、今日を含む期間の先頭は今日の2日前
      const threeDays = 3;
      // 回。3日に2回の目標値
      const twoTimes = 2;
      final twoPerThreeDays = Rate(
        type: TargetType.equalTo,
        periodUnitCount: threeDays,
        unit: TargetUnit.count,
        amount: twoTimes,
        periodUnit: PeriodUnit.day,
      );

      final period = CountPeriod.of(
        rates: [twoPerThreeDays],
        latestAct: null,
        startOfDay: startOfDay,
        now: now,
      )?.period;

      expect(period?.start, DateAndTime(2026, 11, 7, 5, 0));
      expect(period?.end, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('ignores time and short count rates and still uses a later week', () {
      final weekly = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: threeTimes,
        periodUnit: PeriodUnit.week,
      );
      final time = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.time,
        amount: 1,
        periodUnit: PeriodUnit.hour,
      );
      // 分。1分に1回は回数の期間にならない
      const oneMinute = 1;
      final perMinute = Rate(
        type: TargetType.equalTo,
        periodUnitCount: oneMinute,
        unit: TargetUnit.count,
        amount: 1,
        periodUnit: PeriodUnit.minute,
      );
      final perHour = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: 1,
        periodUnit: PeriodUnit.hour,
      );
      final lifetime = Rate(
        type: TargetType.equalTo,
        periodUnitCount: 1,
        unit: TargetUnit.count,
        amount: null,
        periodUnit: PeriodUnit.all,
      );

      for (final rate in [time, perMinute, perHour, lifetime]) {
        expect(
          CountPeriod.of(
            rates: [rate],
            latestAct: latestAct,
            startOfDay: startOfDay,
            now: now,
          ),
          isNull,
        );
      }

      final weekPeriod = CountPeriod.of(
        rates: [perMinute, weekly],
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
        startOfDay: startOfDay,
        now: now,
      )?.period;

      expect(weekPeriod?.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(weekPeriod?.end, DateAndTime(2026, 11, 10, 5, 0));
    });
  });
}
