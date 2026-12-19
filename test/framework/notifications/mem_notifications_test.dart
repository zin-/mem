import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';
import 'package:mem/framework/notifications/schedule.dart';

void main() {
  group('MemNotifications', () {
    final startOfDay = const TimeOfDay(hour: 9, minute: 0);
    final now = DateTime(2024, 10, 12, 10, 0);
    final anchorStart = DateAndTime(2024, 10, 11, 12);
    final anchorEnd = DateAndTime(2024, 10, 11, 13);

    Act skippedLatest() => Act.by(
          1,
          startWhen: anchorStart,
          endWhen: anchorEnd,
          completionKind: ActKind.skipped,
        );

    Act finishedAnchor() => Act.by(
          1,
          startWhen: anchorStart,
          endWhen: anchorEnd,
          completionKind: ActKind.finished,
        );

    // 時。夜に始めて、終了は別の暦日にする。開始の翌日と終了の翌日がずれる
    const anchorStartHour = 22;
    // 時。開始の翌日。22時とは日付が違う
    const anchorEndHour = 1;

    Act crossedMidnight() => Act.by(
          1,
          startWhen: DateAndTime(
            now.year,
            now.month,
            now.day - 1,
            anchorStartHour,
          ),
          endWhen: DateAndTime(
            now.year,
            now.month,
            now.day,
            anchorEndHour,
          ),
        );

    DateTime? repeatNotifyAt(int hour) => MemNotifications.nextRepeatNotifyAt(
          Mem(
            1,
            'm',
            null,
            null,
            latestAct: crossedMidnight(),
          ),
          [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              // 秒。repeat の time は 0 時からの秒
              hour * Duration.secondsPerHour,
              'r',
            ),
          ],
          startOfDay,
          now,
          routine: Routine.of(
            timeOfDay: TimeOfDay(hour: hour, minute: 0),
          ),
        );

    test('nextRepeatNotifyAt uses now when schedule anchor is absent', () {
      final notifications = [
        MemNotification.by(1, MemNotificationType.repeat, 3600 + 120, 'r'),
      ];

      expect(
        MemNotifications.nextRepeatNotifyAt(
          Mem(
            1,
            'm',
            null,
            null,
            latestAct: skippedLatest(),
          ),
          notifications,
          startOfDay,
          now,
          routine: Routine.of(
            timeOfDay: const TimeOfDay(hour: 1, minute: 2),
          ),
        ),
        DateTime(2024, 10, 13, 1, 2),
      );
    });

    test(
        'nextRepeatNotifyAt uses the anchor start plus the day count when that day is today or later',
        () {
      final notifications = [
        MemNotification.by(
          1,
          MemNotificationType.repeatByNDay,
          2,
          'repeat by 2 day',
        ),
      ];

      expect(
        MemNotifications.nextRepeatNotifyAt(
          Mem(
            1,
            'm',
            null,
            null,
            latestAct: skippedLatest(),
            scheduleAnchorAct: finishedAnchor(),
          ),
          notifications,
          startOfDay,
          now,
          routine: Routine.of(
            timeOfDay: startOfDay,
          ),
        ),
        DateTime(2024, 10, 13, 9, 0),
      );
    });

    test(
        'nextRepeatNotifyAt uses the day after the anchor start while that time is ahead',
        () {
      // 時。now（10:00）より後なので、開始の翌日の定時を送らない
      const fixedHour = 15;

      expect(
        repeatNotifyAt(fixedHour),
        DateTime(now.year, now.month, now.day, fixedHour),
      );
    });

    test(
        'nextRepeatNotifyAt uses the next day when the anchor start time is past',
        () {
      // 時。now（10:00）より前なので、開始の翌日の定時をさらに1日送る
      const fixedHour = 8;

      expect(
        repeatNotifyAt(fixedHour),
        DateTime(now.year, now.month, now.day + 1, fixedHour),
      );
    });

    test('periodicScheduleOf falls back to mem.resolvedScheduleAnchor', () {
      final mem = Mem(
        1,
        'm',
        null,
        null,
        latestAct: skippedLatest(),
        scheduleAnchorAct: finishedAnchor(),
      );
      final notifications = [
        MemNotification.by(
          1,
          MemNotificationType.repeatByNDay,
          2,
          'repeat by 2 day',
        ),
      ];

      final schedule = MemNotifications.periodicScheduleOf(
        mem,
        startOfDay,
        notifications,
        now,
        routine: Routine.of(timeOfDay: startOfDay),
      );

      expect(schedule, isA<TimedSchedule>());
      expect(
        (schedule as TimedSchedule).startAt,
        DateTime(2024, 10, 13, 9, 0),
      );
    });

    test('periodicScheduleOf cancels the repeat while an act is active', () {
      // 時。now（10:00）より前に始まり、終了が無いので実行中
      final active = Act.by(
        1,
        startWhen: DateAndTime(2024, 10, 12, 9),
      );
      final mem = Mem(
        1,
        'm',
        null,
        null,
        latestAct: active,
      );
      final notifications = [
        MemNotification.by(1, MemNotificationType.repeat, 3600 + 120, 'r'),
      ];

      final schedule = MemNotifications.periodicScheduleOf(
        mem,
        startOfDay,
        notifications,
        now,
      );

      expect(schedule, isA<CancelSchedule>());
    });

    test('periodicScheduleOf keeps a weekday repeat as one shot', () {
      // 曜日。now（2024-10-12 は土曜）の翌日
      const sunday = DateTime.sunday;
      final notifications = [
        MemNotification.by(
          1,
          MemNotificationType.repeatByDayOfWeek,
          sunday,
          'sunday',
        ),
      ];

      final schedule = MemNotifications.periodicScheduleOf(
        Mem(1, 'm', null, null),
        startOfDay,
        notifications,
        now,
        routine: Routine.of(weekdays: const {sunday}),
      );

      expect(schedule, isA<TimedSchedule>());
      expect(
        (schedule as TimedSchedule).startAt,
        DateTime(2024, 10, 13, startOfDay.hour, startOfDay.minute),
      );
    });

    test('periodicScheduleOf uses the routine clock and included weekday', () {
      // 2026-12-14 は月曜 8:00。時計の 9:00 はまだ先で、含む曜日は金曜
      final mondayMorning = DateTime(2026, 12, 14, 8);
      // 時。起点の 8:00 より後なので、その週の含まれる日はこの時刻
      const routineHour = 9;
      final schedule = MemNotifications.periodicScheduleOf(
        Mem(1, 'm', null, null),
        const TimeOfDay(hour: 0, minute: 0),
        const [],
        mondayMorning,
        routine: Routine.of(
          timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
          weekdays: const {DateTime.friday},
        ),
      );

      expect(schedule, isA<TimedSchedule>());
      expect(
        (schedule as TimedSchedule).startAt,
        DateTime(2026, 12, 18, routineHour),
      );
    });
  });
}
