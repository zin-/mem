import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/rate_view_data.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:test/test.dart';

void main() {
  // 分。時にすると 1 時間 30 分で、時の自然数にならない
  const ninetyMinutes = 90;

  Rate rate({
    required int periodUnitCount,
    required int amount,
    required PeriodUnit periodUnit,
    TargetUnit unit = TargetUnit.count,
    TargetType type = TargetType.equalTo,
  }) =>
      Rate(
        periodUnitCount: periodUnitCount,
        amount: amount,
        periodUnit: periodUnit,
        unit: unit,
        type: type,
      );

  group('Rate', () {
    test('holds three counts in one week', () {
      final threeTimesAWeek = rate(
        periodUnitCount: 1,
        amount: 3,
        periodUnit: PeriodUnit.week,
      );

      expect(threeTimesAWeek.periodUnitCount, 1);
      expect(threeTimesAWeek.amount, 3);
      expect(threeTimesAWeek.periodUnit, PeriodUnit.week);
      expect(threeTimesAWeek.unit, TargetUnit.count);
      expect(threeTimesAWeek.type, TargetType.equalTo);
    });

    test('holds one count in two days', () {
      final onceEveryTwoDays = rate(
        periodUnitCount: 2,
        amount: 1,
        periodUnit: PeriodUnit.day,
      );

      expect(onceEveryTwoDays.periodUnitCount, 2);
      expect(onceEveryTwoDays.amount, 1);
      expect(onceEveryTwoDays.periodUnit, PeriodUnit.day);
    });

    test('holds one count in three months', () {
      final onceEveryThreeMonths = rate(
        periodUnitCount: 3,
        amount: 1,
        periodUnit: PeriodUnit.month,
      );

      expect(onceEveryThreeMonths.periodUnitCount, 3);
      expect(onceEveryThreeMonths.amount, 1);
      expect(onceEveryThreeMonths.periodUnit, PeriodUnit.month);
    });

    test('keeps a time amount in seconds', () {
      final thirtyMinutesADay = rate(
        periodUnitCount: 1,
        amount: Duration(minutes: 30).inSeconds,
        periodUnit: PeriodUnit.day,
        unit: TargetUnit.time,
        type: TargetType.lessThan,
      );

      expect(thirtyMinutesADay.periodUnitCount, 1);
      expect(thirtyMinutesADay.amount, Duration(minutes: 30).inSeconds);
      expect(thirtyMinutesADay.periodUnit, PeriodUnit.day);
      expect(thirtyMinutesADay.unit, TargetUnit.time);
      expect(thirtyMinutesADay.type, TargetType.lessThan);
    });

    test('holds a daily count and an hourly count as separate rates', () {
      final twiceADay = rate(
        periodUnitCount: 1,
        amount: 2,
        periodUnit: PeriodUnit.day,
        type: TargetType.moreThan,
      );
      final onceEverySixHours = rate(
        periodUnitCount: 6,
        amount: 1,
        periodUnit: PeriodUnit.hour,
      );

      expect(twiceADay.periodUnitCount, 1);
      expect(twiceADay.amount, 2);
      expect(twiceADay.periodUnit, PeriodUnit.day);
      expect(twiceADay.type, TargetType.moreThan);
      expect(onceEverySixHours.periodUnitCount, 6);
      expect(onceEverySixHours.amount, 1);
      expect(onceEverySixHours.periodUnit, PeriodUnit.hour);
    });

    test('uses minutes when hours would leave a remainder', () {
      final onceEveryNinetyMinutes = rate(
        periodUnitCount: ninetyMinutes,
        amount: 1,
        periodUnit: PeriodUnit.minute,
      );

      expect(onceEveryNinetyMinutes.periodUnitCount, ninetyMinutes);
      expect(onceEveryNinetyMinutes.amount, 1);
      expect(onceEveryNinetyMinutes.periodUnit, PeriodUnit.minute);
    });

    test('holds one count in one year', () {
      final onceAYear = rate(
        periodUnitCount: 1,
        amount: 1,
        periodUnit: PeriodUnit.year,
      );

      expect(onceAYear.periodUnitCount, 1);
      expect(onceAYear.amount, 1);
      expect(onceAYear.periodUnit, PeriodUnit.year);
    });

    test('throws when periodUnitCount or amount is not a natural number', () {
      expect(
        () => rate(periodUnitCount: 0, amount: 1, periodUnit: PeriodUnit.day),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(periodUnitCount: 1, amount: 0, periodUnit: PeriodUnit.week),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(
          periodUnitCount: -1,
          amount: 3,
          periodUnit: PeriodUnit.month,
          type: TargetType.moreThan,
        ),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(
          periodUnitCount: 6,
          amount: -1,
          periodUnit: PeriodUnit.hour,
          unit: TargetUnit.time,
          type: TargetType.lessThan,
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('computes lengthInMinutes for every PeriodUnit', () {
      // 時間。24 で割り切れ、日とは別の単位として扱う代表値
      const sixHours = 6;
      // 日。1 日より長い複数日指定の代表値
      const twoDays = 2;
      // か月。旧 Period.threeMonth と同じ複数月指定の代表値
      const threeMonths = 3;
      // 回。一生の目標の回数として 1 より大きい代表値
      const lifetimeCount = 5;

      expect(
        rate(
          periodUnitCount: ninetyMinutes,
          amount: 1,
          periodUnit: PeriodUnit.minute,
        ).lengthInMinutes,
        ninetyMinutes,
      );
      expect(
        rate(
          periodUnitCount: sixHours,
          amount: 1,
          periodUnit: PeriodUnit.hour,
        ).lengthInMinutes,
        sixHours * Duration.minutesPerHour,
      );
      expect(
        rate(
          periodUnitCount: twoDays,
          amount: 1,
          periodUnit: PeriodUnit.day,
        ).lengthInMinutes,
        twoDays * Duration.minutesPerDay,
      );
      expect(
        rate(
          periodUnitCount: 1,
          amount: 1,
          periodUnit: PeriodUnit.week,
        ).lengthInMinutes,
        Period.aWeek.fixedDays! * Duration.minutesPerDay,
      );
      expect(
        rate(
          periodUnitCount: threeMonths,
          amount: 1,
          periodUnit: PeriodUnit.month,
        ).lengthInMinutes,
        threeMonths * Period.aMonth.fixedDays! * Duration.minutesPerDay,
      );
      expect(
        rate(
          periodUnitCount: 1,
          amount: 1,
          periodUnit: PeriodUnit.year,
        ).lengthInMinutes,
        Period.aYear.fixedDays! * Duration.minutesPerDay,
      );
      expect(
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: lifetimeCount,
          unit: TargetUnit.count,
          amount: null,
          periodUnit: PeriodUnit.all,
        ).lengthInMinutes,
        isNull,
      );
    });

    test('ofTarget converts Period targets and rejects non-positive values',
        () {
      // 回。一生の目標の回数として 1 より大きい代表値
      const lifetimeCount = 5;
      // 回。通常期間の目標回数として 1 より大きい代表値
      const periodCount = 3;

      Target targetOf({
        required int value,
        required Period period,
        TargetType type = TargetType.equalTo,
        TargetUnit unit = TargetUnit.count,
      }) =>
          Target(
            memId: 1,
            targetType: type,
            targetUnit: unit,
            value: value,
            period: period,
          );

      expect(
        Rate.ofTarget(targetOf(value: 0, period: Period.aDay)),
        isNull,
      );

      final lifetime = Rate.ofTarget(
        targetOf(
          value: lifetimeCount,
          period: Period.all,
          type: TargetType.moreThan,
        ),
      );
      expect(lifetime, isNotNull);
      expect(lifetime!.periodUnit, PeriodUnit.all);
      expect(lifetime.periodUnitCount, lifetimeCount);
      expect(lifetime.amount, isNull);
      expect(lifetime.measure, lifetimeCount);
      expect(lifetime.type, TargetType.moreThan);

      final threeMonths = Rate.ofTarget(
        targetOf(value: periodCount, period: Period.threeMonth),
      );
      expect(threeMonths, isNotNull);
      expect(threeMonths!.periodUnit, PeriodUnit.month);
      expect(threeMonths.periodUnitCount, Period.threeMonth.months);
      expect(threeMonths.amount, periodCount);
      expect(threeMonths.measure, periodCount);

      final daily = Rate.ofTarget(
        targetOf(value: periodCount, period: Period.aDay),
      );
      expect(daily!.periodUnit, PeriodUnit.day);
      expect(daily.periodUnitCount, minimumNaturalAmount);
      expect(daily.amount, periodCount);

      final weekly = Rate.ofTarget(
        targetOf(value: periodCount, period: Period.aWeek),
      );
      expect(weekly!.periodUnit, PeriodUnit.week);

      final monthly = Rate.ofTarget(
        targetOf(value: periodCount, period: Period.aMonth),
      );
      expect(monthly!.periodUnit, PeriodUnit.month);
      expect(monthly.periodUnitCount, minimumNaturalAmount);

      final yearly = Rate.ofTarget(
        targetOf(value: periodCount, period: Period.aYear),
      );
      expect(yearly!.periodUnit, PeriodUnit.year);
    });

    test('is achieved when equalTo actual is at least M', () {
      // 回。ちょうど M の境界を、未達・ちょうど・超過で分けられる最小の複数回
      const threeTimes = 3;
      const twoTimes = 2;
      const fourTimes = 4;
      final exactlyThree = rate(
        periodUnitCount: 1,
        amount: threeTimes,
        periodUnit: PeriodUnit.day,
      );

      expect(exactlyThree.isAchieved(twoTimes), isFalse);
      expect(exactlyThree.isAchieved(threeTimes), isTrue);
      expect(exactlyThree.isAchieved(fourTimes), isTrue);
    });

    test('is achieved when moreThan actual is greater than M', () {
      // 回。より多い M の境界を、ちょうどと超過で分けられる最小の複数回
      const threeTimes = 3;
      const twoTimes = 2;
      const fourTimes = 4;
      final moreThanThree = rate(
        periodUnitCount: 1,
        amount: threeTimes,
        periodUnit: PeriodUnit.day,
        type: TargetType.moreThan,
      );

      expect(moreThanThree.isAchieved(twoTimes), isFalse);
      expect(moreThanThree.isAchieved(threeTimes), isFalse);
      expect(moreThanThree.isAchieved(fourTimes), isTrue);
    });

    test('is achieved when lessThan actual has reached the cap M', () {
      // 回。上限 M の境界を、未満と到達で分けられる最小の複数回
      const threeTimes = 3;
      const twoTimes = 2;
      const fourTimes = 4;
      final fewerThanThree = rate(
        periodUnitCount: 1,
        amount: threeTimes,
        periodUnit: PeriodUnit.day,
        type: TargetType.lessThan,
      );

      expect(fewerThanThree.isAchieved(twoTimes), isFalse);
      expect(fewerThanThree.isAchieved(threeTimes), isTrue);
      expect(fewerThanThree.isAchieved(fourTimes), isTrue);
    });

    test('holds weekdays for a daily count and applies only on those days', () {
      // 回。月曜の1日回数。火曜の回数と分ける
      const mondayCount = 1;
      // 2026-12-14 は月曜。15日は火曜
      final monday = DateTime(2026, 12, 14);
      final tuesday = DateTime(2026, 12, 15);
      final mondayOnce = Rate(
        type: TargetType.equalTo,
        periodUnitCount: minimumNaturalAmount,
        unit: TargetUnit.count,
        amount: mondayCount,
        periodUnit: PeriodUnit.day,
        weekdays: const {DateTime.monday},
      );

      expect(mondayOnce.weekdays, {DateTime.monday});
      expect(mondayOnce.amount, mondayCount);
      expect(mondayOnce.appliesOn(monday), isTrue);
      expect(mondayOnce.appliesOn(tuesday), isFalse);
    });

    test('a daily count without weekdays applies every day', () {
      // 回。曜日が空の既存の1日回数
      const dailyCount = 2;
      final monday = DateTime(2026, 12, 14);
      final tuesday = DateTime(2026, 12, 15);
      final everyDay = rate(
        periodUnitCount: minimumNaturalAmount,
        amount: dailyCount,
        periodUnit: PeriodUnit.day,
      );

      expect(everyDay.weekdays, isEmpty);
      expect(everyDay.appliesOn(monday), isTrue);
      expect(everyDay.appliesOn(tuesday), isTrue);
    });
  });

  group('RateViewData', () {
    // 編集行の識別子として 0（blankLifetime の既定）と区別できる値
    const rowId = 2;
    // 更新後の期間数として 1 と区別できる値
    const updatedPeriodUnitCount = 3;
    // 更新後の目標値として 1 と区別できる値
    const updatedAmount = 5;

    test('updates type, unit, periodUnitCount, and periodUnit', () {
      final updated = RateViewData.blank(rowId)
          .withType(TargetType.moreThan)
          .withUnit(TargetUnit.time)
          .withPeriodUnitCount(updatedPeriodUnitCount)
          .withPeriodUnit(PeriodUnit.week);

      expect(updated.id, rowId);
      expect(updated.amount, 0);
      expect(updated.toRate(), isNull);
      expect(updated.value.type, TargetType.moreThan);
      expect(updated.value.unit, TargetUnit.time);
      expect(updated.value.periodUnitCount, updatedPeriodUnitCount);
      expect(updated.value.periodUnit, PeriodUnit.week);
    });

    test('withAmount handles positive, lifetime, and non-positive values', () {
      final periodic = RateViewData.blank(rowId).withAmount(updatedAmount);
      expect(periodic.amount, updatedAmount);
      expect(periodic.toRate()?.amount, updatedAmount);
      expect(periodic.toRate()?.periodUnitCount, minimumNaturalAmount);

      final cleared = periodic.withAmount(0);
      expect(cleared.amount, 0);
      expect(cleared.toRate(), isNull);
      expect(cleared.value.amount, updatedAmount);

      final lifetime = RateViewData.blankLifetime().withAmount(updatedAmount);
      expect(lifetime.amount, updatedAmount);
      expect(lifetime.toRate()?.periodUnit, PeriodUnit.all);
      expect(lifetime.toRate()?.periodUnitCount, updatedAmount);
      expect(lifetime.toRate()?.amount, isNull);
    });

    test('exposes fields via toMap', () {
      final viewData = RateViewData(
        rate(
          periodUnitCount: updatedPeriodUnitCount,
          amount: updatedAmount,
          periodUnit: PeriodUnit.month,
          unit: TargetUnit.time,
          type: TargetType.lessThan,
        ),
        id: rowId,
      );

      expect(viewData.toMap, {
        'id': rowId,
        'type': TargetType.lessThan.name,
        'unit': TargetUnit.time.name,
        'periodUnitCount': updatedPeriodUnitCount,
        'amount': updatedAmount,
        'periodUnit': PeriodUnit.month.name,
      });
    });
  });
}
