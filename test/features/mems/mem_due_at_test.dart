import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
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
    final schedule = MemDueAtSchedule.of(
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
    final schedule = MemDueAtSchedule.of(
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

  group('display text', () {
    const weekdayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const sundayFirstWeekdays = [
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
    ];

    String formatTime(TimeOfDay time) {
      final minute = time.minute.toString().padLeft(2, '0');
      final period = time.period == DayPeriod.am ? 'AM' : 'PM';
      return '${time.hourOfPeriod}:$minute $period';
    }

    String formatWeekday(int weekday) => weekdayNames[weekday % 7];
    String formatEveryNDay(int nDay) => 'every $nDay days';
    String buildAfterActStartedNotificationText(String at) =>
        'after act at $at';

    // DateTime.weekday。月曜始まり。日曜始まりと並べると曜日の並びが逆になる
    const mondayFirstWeekdays = [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
      DateTime.sunday,
    ];

    test('shortText is only the time of at', () {
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(dueAt.shortText(formatTime), '9:00 AM');
    });

    test('text is the time of at plus enabled n-day, weekdays, and after act',
        () {
      // 秒。繰り返し通知の 8:00。表示する時刻は at の 9:00
      const eightAmSeconds = 8 * 60 * 60;
      // 日。n 日ごとの間隔
      const everyTwoDays = 2;
      // 秒。act 開始の 1 時間後
      const oneHourAfterStart = 60 * 60;

      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              eightAmSeconds,
              '',
            ),
            MemNotification.by(
              1,
              MemNotificationType.repeatByNDay,
              everyTwoDays,
              '',
            ),
            MemNotification.by(
              1,
              MemNotificationType.repeatByDayOfWeek,
              DateTime.monday,
              '',
            ),
            MemNotification.by(
              1,
              MemNotificationType.repeatByDayOfWeek,
              DateTime.sunday,
              '',
            ),
            MemNotification.by(
              1,
              MemNotificationType.repeatByNDay,
              null,
              '',
            ),
            MemNotification.by(
              1,
              MemNotificationType.repeatByDayOfWeek,
              null,
              '',
            ),
          ],
          formatTime,
          formatEveryNDay,
          formatWeekday,
          sundayFirstWeekdays,
          buildAfterActStartedNotificationText,
          reminders: [
            Reminder.of(
              kind: ReminderKind.afterActStarted,
              elapsed: const Duration(seconds: oneHourAfterStart),
            )!,
          ],
        ),
        '9:00 AM, every 2 days, Sun, Mon, after act at 1:00 AM',
      );
    });

    test('text is only the time when notifications are disabled', () {
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              null,
              '',
            ),
          ],
          formatTime,
          (nDay) => fail('no call'),
          (weekday) => fail('no call'),
          sundayFirstWeekdays,
          (at) => fail('no call'),
        ),
        '9:00 AM',
      );
    });

    test('text is only the time when no breakdown is enabled', () {
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              nineAmSeconds,
              '',
            ),
          ],
          formatTime,
          (nDay) => fail('no call'),
          (weekday) => fail('no call'),
          sundayFirstWeekdays,
          (at) => fail('no call'),
        ),
        '9:00 AM',
      );
    });

    test('text lists weekdays in weekdayOrder', () {
      final dueAt = MemDueAt.from(todayAtNine)!;
      final notifications = [
        MemNotification.by(
          1,
          MemNotificationType.repeatByDayOfWeek,
          DateTime.monday,
          '',
        ),
        MemNotification.by(
          1,
          MemNotificationType.repeatByDayOfWeek,
          DateTime.sunday,
          '',
        ),
      ];

      expect(
        dueAt.text(
          notifications,
          formatTime,
          (nDay) => fail('no call'),
          formatWeekday,
          sundayFirstWeekdays,
          (at) => fail('no call'),
        ),
        '9:00 AM, Sun, Mon',
      );
      expect(
        dueAt.text(
          notifications,
          formatTime,
          (nDay) => fail('no call'),
          formatWeekday,
          mondayFirstWeekdays,
          (at) => fail('no call'),
        ),
        '9:00 AM, Mon, Sun',
      );
    });

    test('text appends after act when that is the only enabled breakdown', () {
      // 秒。3600 未満なので、開始後の表示は 12:00 AM になる
      const twoSeconds = 2;
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          const [],
          formatTime,
          (nDay) => fail('no call'),
          (weekday) => fail('no call'),
          sundayFirstWeekdays,
          buildAfterActStartedNotificationText,
          reminders: [
            Reminder.of(
              kind: ReminderKind.afterActStarted,
              elapsed: const Duration(seconds: twoSeconds),
            )!,
          ],
        ),
        '9:00 AM, after act at 12:00 AM',
      );
    });
  });

  group('routine', () {
    // 2026-12-14 は月曜。18日は金曜、15日はその翌日
    final monday = DateTime(2026, 12, 14);
    final tuesdayAtNine = DateTime(2026, 12, 15, _routineHour);
    final fridayAtNine = DateTime(2026, 12, 18, _routineHour);
    // 時。月曜 0:00 より後なので、時計があるとその日のこの時刻になる
    const routineClock = TimeOfDay(hour: _routineHour, minute: 0);

    Mem skippedOnMonday() => Mem(
          1,
          'm',
          null,
          null,
          latestAct: Act.by(
            1,
            startWhen: DateAndTime.from(
              monday.subtract(const Duration(days: 1)),
            ),
            endWhen: DateAndTime.from(monday),
            completionKind: ActKind.skipped,
          ),
        );

    test('next time uses the routine clock', () {
      expect(
        MemDueAt.nextNotifyAt(
          const [],
          monday,
          null,
          routine: Routine.of(timeOfDay: routineClock),
        ),
        DateTime(2026, 12, 14, _routineHour),
      );
    });

    test('next time moves to a weekday the routine includes', () {
      expect(
        MemDueAt.nextNotifyAt(
          const [],
          monday,
          null,
          routine: Routine.of(
            timeOfDay: routineClock,
            weekdays: const {DateTime.friday},
          ),
        ),
        fridayAtNine,
      );
    });

    test('after a skip, a clock on every day moves to the next day', () {
      final schedule = MemDueAtSchedule.of(
        mem: skippedOnMonday(),
        startOfToday: monday,
        memNotifications: const [],
        routine: Routine.of(timeOfDay: routineClock),
      );

      expect(schedule.after(periodCount: 0), tuesdayAtNine);
    });

    test('after a skip, the next day is one the routine includes', () {
      final schedule = MemDueAtSchedule.of(
        mem: skippedOnMonday(),
        startOfToday: monday,
        memNotifications: const [],
        routine: Routine.of(
          timeOfDay: routineClock,
          weekdays: const {DateTime.monday, DateTime.friday},
        ),
      );

      expect(schedule.after(periodCount: 0), fridayAtNine);
    });

    test('a met weekly count moves to the next day the routine includes', () {
      final schedule = MemDueAtSchedule.of(
        mem: Mem(1, 'm', null, null),
        startOfToday: monday,
        memNotifications: const [],
        rates: [threePerWeek],
        routine: Routine.of(
          timeOfDay: routineClock,
          weekdays: const {DateTime.monday, DateTime.friday},
        ),
      );

      expect(schedule.after(periodCount: weeklyTargetCount), fridayAtNine);
    });
  });

  group('of from routine', () {
    // 2026-12-14 は月曜。15日は火曜、18日は金曜
    final monday = DateTime(2026, 12, 14);
    final mondayAtNine = DateTime(2026, 12, 14, _routineHour);
    final tuesdayAtNine = DateTime(2026, 12, 15, _routineHour);
    final friday = DateTime(2026, 12, 18);
    final fridayAtNine = DateTime(2026, 12, 18, _routineHour);
    // 時。月曜 0:00 より後なので、時計があるとその日のこの時刻になる
    const routineClock = TimeOfDay(hour: _routineHour, minute: 0);
    // 時。開始 0:00 より後。時計 9:00 を過ぎているので次の対象は翌日
    const afterClockHour = 10;
    final mondayAfterClock = DateTime(2026, 12, 14, afterClockHour);
    // 時。一日の開始。0:00 ではないので、時刻の無い Routine はこの時刻になる
    const startHour = 5;
    final mondayAtStart = DateTime(2026, 12, 14, startHour);

    test('without a routine, the next time is the start of the day', () {
      expect(
        MemDueAt.of(startOfToday: monday)?.at,
        monday,
      );
    });

    test('uses the routine clock on the start day', () {
      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(timeOfDay: routineClock),
        )?.at,
        mondayAtNine,
      );
    });

    test('moves to a weekday the routine includes', () {
      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(
            timeOfDay: routineClock,
            weekdays: const {DateTime.friday},
          ),
        )?.at,
        fridayAtNine,
      );
    });

    test('without a clock, an included weekday uses the start of the day', () {
      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(weekdays: const {DateTime.friday}),
        )?.at,
        friday,
      );
    });

    test('after the clock, the next time is the following included day', () {
      expect(
        MemDueAt.of(
          startOfToday: mondayAfterClock,
          routine: Routine.of(timeOfDay: routineClock),
        )?.at,
        tuesdayAtNine,
      );
    });

    test('without a routine clock, a later start of day is the next time', () {
      expect(
        MemDueAt.of(startOfToday: mondayAtStart)?.at,
        mondayAtStart,
      );
    });
  });
}

// 時。日付だけの起点より後なので、次の時刻はその日のこの時になる
const _routineHour = 9;
