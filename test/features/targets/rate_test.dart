import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:test/test.dart';

void main() {
  // 分。時にすると 1 時間 30 分で、時の自然数にならない
  const ninetyMinutes = 90;

  Rate rate({
    required int n,
    required int m,
    required PeriodUnit periodUnit,
    TargetUnit unit = TargetUnit.count,
    TargetType type = TargetType.equalTo,
  }) =>
      Rate(
        n: n,
        m: m,
        periodUnit: periodUnit,
        unit: unit,
        type: type,
      );

  group('Rate', () {
    test('holds three counts in one week', () {
      final threeTimesAWeek = rate(
        n: 1,
        m: 3,
        periodUnit: PeriodUnit.week,
      );

      expect(threeTimesAWeek.n, 1);
      expect(threeTimesAWeek.m, 3);
      expect(threeTimesAWeek.periodUnit, PeriodUnit.week);
      expect(threeTimesAWeek.unit, TargetUnit.count);
      expect(threeTimesAWeek.type, TargetType.equalTo);
    });

    test('holds one count in two days', () {
      final onceEveryTwoDays = rate(
        n: 2,
        m: 1,
        periodUnit: PeriodUnit.day,
      );

      expect(onceEveryTwoDays.n, 2);
      expect(onceEveryTwoDays.m, 1);
      expect(onceEveryTwoDays.periodUnit, PeriodUnit.day);
    });

    test('holds one count in three months', () {
      final onceEveryThreeMonths = rate(
        n: 3,
        m: 1,
        periodUnit: PeriodUnit.month,
      );

      expect(onceEveryThreeMonths.n, 3);
      expect(onceEveryThreeMonths.m, 1);
      expect(onceEveryThreeMonths.periodUnit, PeriodUnit.month);
    });

    test('keeps a time amount in seconds', () {
      final thirtyMinutesADay = rate(
        n: 1,
        m: Duration(minutes: 30).inSeconds,
        periodUnit: PeriodUnit.day,
        unit: TargetUnit.time,
        type: TargetType.lessThan,
      );

      expect(thirtyMinutesADay.n, 1);
      expect(thirtyMinutesADay.m, Duration(minutes: 30).inSeconds);
      expect(thirtyMinutesADay.periodUnit, PeriodUnit.day);
      expect(thirtyMinutesADay.unit, TargetUnit.time);
      expect(thirtyMinutesADay.type, TargetType.lessThan);
    });

    test('holds a daily count and an hourly count as separate rates', () {
      final twiceADay = rate(
        n: 1,
        m: 2,
        periodUnit: PeriodUnit.day,
        type: TargetType.moreThan,
      );
      final onceEverySixHours = rate(
        n: 6,
        m: 1,
        periodUnit: PeriodUnit.hour,
      );

      expect(twiceADay.n, 1);
      expect(twiceADay.m, 2);
      expect(twiceADay.periodUnit, PeriodUnit.day);
      expect(twiceADay.type, TargetType.moreThan);
      expect(onceEverySixHours.n, 6);
      expect(onceEverySixHours.m, 1);
      expect(onceEverySixHours.periodUnit, PeriodUnit.hour);
    });

    test('uses minutes when hours would leave a remainder', () {
      final onceEveryNinetyMinutes = rate(
        n: ninetyMinutes,
        m: 1,
        periodUnit: PeriodUnit.minute,
      );

      expect(onceEveryNinetyMinutes.n, ninetyMinutes);
      expect(onceEveryNinetyMinutes.m, 1);
      expect(onceEveryNinetyMinutes.periodUnit, PeriodUnit.minute);
    });

    test('holds one count in one year', () {
      final onceAYear = rate(
        n: 1,
        m: 1,
        periodUnit: PeriodUnit.year,
      );

      expect(onceAYear.n, 1);
      expect(onceAYear.m, 1);
      expect(onceAYear.periodUnit, PeriodUnit.year);
    });

    test('throws when n or m is not a natural number', () {
      expect(
        () => rate(n: 0, m: 1, periodUnit: PeriodUnit.day),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(n: 1, m: 0, periodUnit: PeriodUnit.week),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(
          n: -1,
          m: 3,
          periodUnit: PeriodUnit.month,
          type: TargetType.moreThan,
        ),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => rate(
          n: 6,
          m: -1,
          periodUnit: PeriodUnit.hour,
          unit: TargetUnit.time,
          type: TargetType.lessThan,
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
