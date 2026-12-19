import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  const startOfDay = TimeOfDay(hour: 5, minute: 0);
  final now = DateTime(2026, 11, 9, 10);
  // 日。2 日の複数日窓の代表値
  const twoDays = 2;
  // 週。2 週の複数週窓の代表値
  const twoWeeks = 2;
  // か月。旧 Period.threeMonth と同じ複数月窓の代表値
  const threeMonths = 3;
  // 時間。24 で割り切れ、日とは別の単位として扱う代表値
  const sixHours = 6;
  // 分。時にすると 1 時間 30 分で、時の自然数にならない
  const ninetyMinutes = 90;
  // 回。一生の目標の回数として 1 より大きい代表値
  const lifetimeCount = 5;
  // 回。窓の長さには使わないが Rate の生成に必要な M
  const oneTime = 1;

  Rate rate({
    required int periodUnitCount,
    required PeriodUnit periodUnit,
    int amount = oneTime,
  }) =>
      Rate(
        type: TargetType.equalTo,
        periodUnitCount: periodUnitCount,
        unit: TargetUnit.count,
        amount: amount,
        periodUnit: periodUnit,
      );

  final latestAct = Act.by(
    1,
    startWhen: DateAndTime(2026, 11, 8, 12),
    endWhen: DateAndTime(2026, 11, 8, 13),
  );
  final lastFinishedEnd = DateAndTime(2026, 11, 9, 10);
  final lastFinishedAct = Act.by(
    1,
    startWhen: DateAndTime(2026, 11, 9, 9),
    endWhen: lastFinishedEnd,
  );

  group('Rate.window', () {
    test('uses the logical day from startOfDay and starts the next day at the end',
        () {
      final window = rate(
        periodUnitCount: 1,
        periodUnit: PeriodUnit.day,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );

      expect(window?.period.start, DateAndTime(2026, 11, 9, 5, 0));
      expect(window?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(window?.nextStart, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('keeps the previous logical day before startOfDay', () {
      final beforeStart = DateTime(2026, 11, 9, 3);
      final window = rate(
        periodUnitCount: 1,
        periodUnit: PeriodUnit.day,
      ).window(
        now: beforeStart,
        startOfDay: startOfDay,
      );

      expect(window?.period.start, DateAndTime(2026, 11, 8, 5, 0));
      expect(window?.period.end, DateAndTime(2026, 11, 9, 5, 0));
      expect(window?.nextStart, DateAndTime(2026, 11, 9, 5, 0));
    });

    test('places an N-day window from the anchor day like CountPeriod', () {
      final window = rate(
        periodUnitCount: twoDays,
        periodUnit: PeriodUnit.day,
      ).window(
        now: now,
        startOfDay: startOfDay,
        latestAct: latestAct,
        scheduleAnchorAct: latestAct,
      );

      expect(window?.period.start, DateAndTime(2026, 11, 8, 5, 0));
      expect(window?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(window?.nextStart, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('starts an N-day window before today when there is no anchor', () {
      // 日。アンカーが無いとき、今日を含む期間の先頭は今日の 2 日前
      const threeDays = 3;
      final window = rate(
        periodUnitCount: threeDays,
        periodUnit: PeriodUnit.day,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );

      expect(window?.period.start, DateAndTime(2026, 11, 7, 5, 0));
      expect(window?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(window?.nextStart, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('uses the current calendar week, month, and year', () {
      final week = rate(
        periodUnitCount: 1,
        periodUnit: PeriodUnit.week,
      ).window(
        now: now,
        startOfDay: startOfDay,
        latestAct: latestAct,
      );
      expect(week?.period.start, DateAndTime(2026, 11, 3, 5, 0));
      expect(week?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(week?.nextStart, DateAndTime(2026, 11, 10, 5, 0));

      final month = rate(
        periodUnitCount: 1,
        periodUnit: PeriodUnit.month,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );
      expect(month?.period.start, DateAndTime(2026, 10, 10, 5, 0));
      expect(month?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(month?.nextStart, DateAndTime(2026, 11, 10, 5, 0));

      final year = rate(
        periodUnitCount: 1,
        periodUnit: PeriodUnit.year,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );
      expect(year?.period.start, DateAndTime(2025, 11, 10, 5, 0));
      expect(year?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(year?.nextStart, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('extends week, month, and year by N units', () {
      final twoWeekWindow = rate(
        periodUnitCount: twoWeeks,
        periodUnit: PeriodUnit.week,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );
      expect(twoWeekWindow?.period.start, DateAndTime(2026, 10, 27, 5, 0));
      expect(twoWeekWindow?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(twoWeekWindow?.nextStart, DateAndTime(2026, 11, 10, 5, 0));

      final threeMonthWindow = rate(
        periodUnitCount: threeMonths,
        periodUnit: PeriodUnit.month,
      ).window(
        now: now,
        startOfDay: startOfDay,
      );
      expect(threeMonthWindow?.period.start, DateAndTime(2026, 8, 10, 5, 0));
      expect(threeMonthWindow?.period.end, DateAndTime(2026, 11, 10, 5, 0));
      expect(threeMonthWindow?.nextStart, DateAndTime(2026, 11, 10, 5, 0));
    });

    test('places hour and minute windows from the last finished act end', () {
      final hourly = rate(
        periodUnitCount: sixHours,
        periodUnit: PeriodUnit.hour,
      ).window(
        now: now,
        startOfDay: startOfDay,
        latestAct: lastFinishedAct,
      );
      expect(hourly?.period.start, lastFinishedEnd);
      expect(hourly?.period.end, DateAndTime(2026, 11, 9, 16));
      expect(hourly?.nextStart, DateAndTime(2026, 11, 9, 16));

      final minutely = rate(
        periodUnitCount: ninetyMinutes,
        periodUnit: PeriodUnit.minute,
      ).window(
        now: now,
        startOfDay: startOfDay,
        latestAct: lastFinishedAct,
      );
      expect(minutely?.period.start, lastFinishedEnd);
      expect(minutely?.period.end, DateAndTime(2026, 11, 9, 11, 30));
      expect(minutely?.nextStart, DateAndTime(2026, 11, 9, 11, 30));
    });

    test('has no hour or minute window without a finished act', () {
      expect(
        rate(
          periodUnitCount: sixHours,
          periodUnit: PeriodUnit.hour,
        ).window(
          now: now,
          startOfDay: startOfDay,
        ),
        isNull,
      );
      expect(
        rate(
          periodUnitCount: ninetyMinutes,
          periodUnit: PeriodUnit.minute,
        ).window(
          now: now,
          startOfDay: startOfDay,
          latestAct: Act.by(1, startWhen: DateAndTime(2026, 11, 9, 9)),
        ),
        isNull,
      );
    });

    test('has no window for a lifetime rate', () {
      expect(
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: lifetimeCount,
          unit: TargetUnit.count,
          amount: null,
          periodUnit: PeriodUnit.all,
        ).window(
          now: now,
          startOfDay: startOfDay,
          latestAct: lastFinishedAct,
        ),
        isNull,
      );
    });
  });
}
