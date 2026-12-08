import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_notify_at.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';

void main() {
  // 秒。09:00 の繰り返し通知
  const nineAmSeconds = 9 * 60 * 60;
  // 回。週の目標回数
  const weeklyTargetCount = 3;

  final startOfToday = DateTime(2026, 11, 9);
  final todayAtNine = DateTime(2026, 11, 9, 9);
  final tomorrowAtNine = DateTime(2026, 11, 10, 9);

  final dailyAtNine = [
    MemNotification.by(
      1,
      MemNotificationType.repeat,
      nineAmSeconds,
      'repeat at 09:00',
    ),
  ];

  final threePerWeek = Rate(
    type: TargetType.equalTo,
    periodUnitCount: 1,
    unit: TargetUnit.count,
    amount: weeklyTargetCount,
    periodUnit: PeriodUnit.week,
  );

  test('of stays on today and after moves off today when weekly count is met',
      () {
    final schedule = MemNotifyAt.of(
      mem: Mem(1, 'm', null, null),
      startOfToday: startOfToday,
      memNotifications: dailyAtNine,
      rates: [threePerWeek],
    );

    expect(schedule.at, todayAtNine);
    expect(
      schedule.after(periodCount: weeklyTargetCount),
      tomorrowAtNine,
    );
  });

  test('after moves a met count to the next day when nothing is scheduled', () {
    final schedule = MemNotifyAt.of(
      mem: Mem(
        1,
        'm',
        null,
        DateAndTimePeriod(
          start: DateAndTime.from(todayAtNine, timeOfDay: todayAtNine),
        ),
      ),
      startOfToday: startOfToday,
      memNotifications: const [],
      rates: [threePerWeek],
    );

    expect(
      schedule.after(periodCount: weeklyTargetCount),
      tomorrowAtNine,
    );
  });
}
