import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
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
  });
}
