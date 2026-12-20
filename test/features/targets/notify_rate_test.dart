import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/targets/notify_rate.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

void main() {
  Rate countRate({
    required int amount,
    required int periodUnitCount,
    required PeriodUnit periodUnit,
  }) =>
      Rate(
        type: TargetType.equalTo,
        periodUnitCount: periodUnitCount,
        unit: TargetUnit.count,
        amount: amount,
        periodUnit: periodUnit,
      );

  test('keeps the longer n-day interval and the higher daily count', () {
    // 日。短い方より長いので、通知の間隔はこちらになる
    const shorterEveryNDays = 2;
    const longerEveryNDays = 5;
    // 回。1日2回以上のときだけ間隔を使う。後の方が多い
    const fewerDailyCount = 2;
    const moreDailyCount = 3;

    final notify = NotifyRate.of([
      countRate(
        amount: minimumNaturalAmount,
        periodUnitCount: shorterEveryNDays,
        periodUnit: PeriodUnit.day,
      ),
      countRate(
        amount: minimumNaturalAmount,
        periodUnitCount: longerEveryNDays,
        periodUnit: PeriodUnit.day,
      ),
      countRate(
        amount: fewerDailyCount,
        periodUnitCount: minimumNaturalAmount,
        periodUnit: PeriodUnit.day,
      ),
      countRate(
        amount: moreDailyCount,
        periodUnitCount: minimumNaturalAmount,
        periodUnit: PeriodUnit.day,
      ),
    ]);

    expect(notify.everyNDays, longerEveryNDays);
    expect(notify.dailyCount, moreDailyCount);
  });

  test('uses the minute interval when a daily count is at least two', () {
    // 回。間隔を使う下限
    const dailyCount = minimumDailyCountForInterval;
    // 分。時ではない間隔
    const intervalMinutes = 30;

    final notify = NotifyRate.of([
      countRate(
        amount: dailyCount,
        periodUnitCount: minimumNaturalAmount,
        periodUnit: PeriodUnit.day,
      ),
      countRate(
        amount: minimumNaturalAmount,
        periodUnitCount: intervalMinutes,
        periodUnit: PeriodUnit.minute,
      ),
    ]);

    expect(
      notify.intervalSeconds,
      intervalMinutes * Duration.secondsPerMinute,
    );
  });
}
