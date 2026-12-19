import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';

void main() {
  const startOfDay = TimeOfDay(hour: 0, minute: 0);
  const dailyTargetCount = 4;
  const belowTargetCount = 1;
  const intervalSeconds = 2 * 60 * 60;

  final startOfToday = DateTime(2026, 11, 9);
  final todayAtNine = DateTime(2026, 11, 9, 9);
  final tomorrowAtNine = DateTime(2026, 11, 10, 9);
  final noon = DateTime(2026, 11, 9, 12);

  final dailyAtNine = [
    MemNotification.by(
      1,
      MemNotificationType.repeat,
      9 * 60 * 60,
      'repeat at 09:00',
    ),
  ];

  Target countTarget({
    int value = dailyTargetCount,
    int? secondsAfterLastAct,
    TargetUnit unit = TargetUnit.count,
    Period period = Period.aDay,
  }) =>
      Target(
        memId: 1,
        targetType: TargetType.equalTo,
        targetUnit: unit,
        value: value,
        period: period,
        secondsAfterLastAct: secondsAfterLastAct,
      );

  Act finished(DateAndTime start, DateAndTime end) => Act.by(
        1,
        startWhen: start,
        endWhen: end,
      );

  Mem memWith(Act latest, {Act? anchor}) => Mem(
        1,
        'm',
        null,
        null,
        latestAct: latest,
        scheduleAnchorAct: anchor ?? latest,
      );

  DateTime? listAt(
    Act latest, {
    Target? target,
    Iterable<Rate> rates = const [],
    required int periodCount,
    Act? anchor,
    List<MemNotification>? notifications,
    DateTime? dayStart,
  }) =>
      memWith(latest, anchor: anchor)
          .dueAt(
            dayStart ?? startOfToday,
            notifications ?? dailyAtNine,
            target: target,
            rates: rates,
            periodCount: periodCount,
          )
          ?.at;

  DateTime? fireAt(
    Act latest,
    DateTime now, {
    Target? target,
    Iterable<Rate> rates = const [],
    required int periodCount,
    Act? anchor,
    List<MemNotification>? notifications,
    TimeOfDay? dayStart,
  }) =>
      MemNotifications.nextRepeatNotifyAt(
        memWith(latest, anchor: anchor),
        notifications ?? dailyAtNine,
        dayStart ?? startOfDay,
        now,
        target: target,
        rates: rates,
        periodCount: periodCount,
      );

  final doneToday = finished(
    DateAndTime(2026, 11, 9, 7),
    DateAndTime(2026, 11, 9, 7, 30),
  );
  final endedAtTen = finished(
    DateAndTime(2026, 11, 9, 9),
    DateAndTime(2026, 11, 9, 10),
  );
  final endedAtElevenPm = finished(
    DateAndTime(2026, 11, 9, 22),
    DateAndTime(2026, 11, 9, 23),
  );
  final repeatAtQuarterToMidnight = [
    MemNotification.by(
      1,
      MemNotificationType.repeat,
      23 * 60 * 60 + 45 * 60,
      'repeat at 23:45',
    ),
  ];
  final todayAtQuarterToMidnight = DateTime(2026, 11, 9, 23, 45);

  group('daily count stays on its day', () {
    final belowTarget = countTarget();

    test('list stays on today while the count is below the target', () {
      expect(
        listAt(doneToday, target: belowTarget, periodCount: belowTargetCount),
        todayAtNine,
      );
    });

    test('repeat stays on today when that fixed time is still ahead', () {
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 8),
          target: belowTarget,
          periodCount: belowTargetCount,
        ),
        todayAtNine,
      );
    });

    test('repeat uses the next fixed time when today\'s time is past', () {
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 10),
          target: belowTarget,
          periodCount: belowTargetCount,
        ),
        tomorrowAtNine,
      );
    });

    test('list and repeat move to the next day once the count is reached', () {
      final reached = countTarget(secondsAfterLastAct: intervalSeconds);

      expect(
        listAt(endedAtTen, target: reached, periodCount: dailyTargetCount),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          target: reached,
          periodCount: dailyTargetCount,
        ),
        tomorrowAtNine,
      );
    });

    test('list and repeat use the interval on the same logical day', () {
      final withInterval = countTarget(secondsAfterLastAct: intervalSeconds);

      expect(
        listAt(
          endedAtTen,
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        noon,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        noon,
      );
    });

    test(
        'list and repeat use the first fixed time when the interval is right after start',
        () {
      // 秒。開始 0:00 の直後 0:01 になる間隔
      const oneMinuteSeconds = 60;
      final withInterval = countTarget(secondsAfterLastAct: oneMinuteSeconds);
      final endedAtStart = finished(
        DateAndTime(2026, 11, 8, 23, 50),
        DateAndTime(2026, 11, 9, 0, 0),
      );
      // 時分。開始の2分後。0:01 が残ると翌日の 0:01 になる
      final twoMinutesAfterStart = DateTime(2026, 11, 9, 0, 2);

      expect(
        listAt(
          endedAtStart,
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        todayAtNine,
      );
      expect(
        fireAt(
          endedAtStart,
          twoMinutesAfterStart,
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        todayAtNine,
      );
    });

    test(
        'list and repeat keep the interval when it is still before a later start of day',
        () {
      // 時分。一日の開始。0:01 はまだこの開始より前
      const startAtFive = TimeOfDay(hour: 5, minute: 0);
      // 秒。終了 0:00 の1分後が 0:01 になる間隔
      const oneMinuteSeconds = 60;
      final withInterval = countTarget(secondsAfterLastAct: oneMinuteSeconds);
      final endedAtMidnight = finished(
        DateAndTime(2026, 11, 8, 23, 50),
        DateAndTime(2026, 11, 9, 0, 0),
      );
      final todayAtOneMinute = DateTime(2026, 11, 9, 0, 1);
      final tomorrowAtOneMinute = DateTime(2026, 11, 10, 0, 1);
      // 時。開始より後。これより前だと定時が前日 9:00 のままになり、0:01 を置き換える判定に入らない
      final afterStart = DateTime(2026, 11, 9, 6);
      final startOfLogicalDay = DateTime(2026, 11, 9, 5);

      expect(
        listAt(
          endedAtMidnight,
          target: withInterval,
          periodCount: belowTargetCount,
          dayStart: startOfLogicalDay,
        ),
        todayAtOneMinute,
      );
      expect(
        fireAt(
          endedAtMidnight,
          afterStart,
          target: withInterval,
          periodCount: belowTargetCount,
          dayStart: startAtFive,
        ),
        // 0:01 は 6:00 より前なので、間隔が残っていれば翌日になる
        tomorrowAtOneMinute,
      );
    });

    test(
        'list and repeat keep the interval after an act that finished after start',
        () {
      // 秒。7:30 の終了なら 8:30。定時 9:00 より前
      const oneHourSeconds = 60 * 60;
      final withInterval = countTarget(secondsAfterLastAct: oneHourSeconds);
      final todayAtHalfPastEight = DateTime(2026, 11, 9, 8, 30);

      expect(
        listAt(
          doneToday,
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        todayAtHalfPastEight,
      );
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 8),
          target: withInterval,
          periodCount: belowTargetCount,
        ),
        todayAtHalfPastEight,
      );
    });

    test('an interval on the next logical day keeps today\'s fixed time', () {
      final withInterval = countTarget(secondsAfterLastAct: intervalSeconds);

      expect(
        listAt(
          endedAtElevenPm,
          target: withInterval,
          periodCount: belowTargetCount,
          notifications: repeatAtQuarterToMidnight,
        ),
        todayAtQuarterToMidnight,
      );
      expect(
        fireAt(
          endedAtElevenPm,
          DateTime(2026, 11, 9, 23, 30),
          target: withInterval,
          periodCount: belowTargetCount,
          notifications: repeatAtQuarterToMidnight,
        ),
        todayAtQuarterToMidnight,
      );
    });

    test('a target that is not a daily count keeps the current time', () {
      final onceADay = countTarget(value: 1);

      expect(
        listAt(doneToday, target: onceADay, periodCount: belowTargetCount),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 8),
          target: onceADay,
          periodCount: belowTargetCount,
        ),
        tomorrowAtNine,
      );
    });

    test('a skipped latest act keeps the current time', () {
      final anchor = finished(
        DateAndTime(2026, 11, 8, 17),
        DateAndTime(2026, 11, 8, 18),
      );
      final skipped = Act.by(
        1,
        startWhen: DateAndTime(2026, 11, 9, 12),
        endWhen: DateAndTime(2026, 11, 9, 12),
        completionKind: ActKind.skipped,
      );

      expect(
        listAt(
          skipped,
          anchor: anchor,
          target: belowTarget,
          periodCount: belowTargetCount,
        ),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          skipped,
          DateTime(2026, 11, 9, 8),
          anchor: anchor,
          target: belowTarget,
          periodCount: belowTargetCount,
        ),
        todayAtNine,
      );
    });
  });

  group('repeat notify at', () {
    test('is null while an act is still running', () {
      final running = Act.by(
        1,
        startWhen: DateAndTime(2026, 11, 9, 8),
      );

      expect(
        fireAt(
          running,
          DateTime(2026, 11, 9, 8, 30),
          target: countTarget(),
          periodCount: belowTargetCount,
        ),
        isNull,
      );
    });

    test('is null when there is no repeat notification', () {
      expect(
        MemNotifications.nextRepeatNotifyAt(
          memWith(doneToday),
          [],
          startOfDay,
          DateTime(2026, 11, 9, 8),
        ),
        isNull,
      );
      expect(
        MemNotifications.nextRepeatNotifyAt(
          memWith(doneToday),
          [
            MemNotification.by(
              1,
              MemNotificationType.afterActStarted,
              60,
              null,
            ),
          ],
          startOfDay,
          DateTime(2026, 11, 9, 8),
        ),
        isNull,
      );
    });

    test(
        'uses start of day and the next selected weekday when there is no fixed time',
        () {
      const dayStart = TimeOfDay(hour: 5, minute: 30);
      final now = DateTime(2026, 11, 9, 10);
      final dayAfterAnchor = DateTime(2026, 11, 10);
      final wantedWeekday = dayAfterAnchor.weekday % DateTime.daysPerWeek + 1;

      expect(
        MemNotifications.nextRepeatNotifyAt(
          memWith(doneToday),
          [
            MemNotification.by(
              1,
              MemNotificationType.repeatByDayOfWeek,
              wantedWeekday,
              'weekday',
            ),
          ],
          dayStart,
          now,
        ),
        DateTime(2026, 11, 11, dayStart.hour, dayStart.minute),
      );
    });
  });

  group('rates stand in for the daily count and the day span', () {
    // 回。1日4回は、未達のあいだ当日に留まる
    const fourTimes = 4;
    // 時間。2時間ごと。10:00 の終了なら 12:00
    const twoHours = 2;
    // 日。2日に1回。skip の当日を、その日数で越える
    const twoDays = 2;

    Rate countPer({
      required int n,
      required int amount,
      required PeriodUnit periodUnit,
    }) =>
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: n,
          unit: TargetUnit.count,
          amount: amount,
          periodUnit: periodUnit,
        );

    final fourADay = countPer(
      n: 1,
      amount: fourTimes,
      periodUnit: PeriodUnit.day,
    );
    final everyTwoHours = countPer(
      n: twoHours,
      amount: 1,
      periodUnit: PeriodUnit.hour,
    );
    final everyTwoDays = countPer(
      n: twoDays,
      amount: 1,
      periodUnit: PeriodUnit.day,
    );

    test('an unmet daily count stays on today without an interval', () {
      expect(
        listAt(
          doneToday,
          rates: [fourADay],
          periodCount: belowTargetCount,
        ),
        todayAtNine,
      );
    });

    test('an hour rate is the interval on the same logical day', () {
      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyTwoHours],
          periodCount: belowTargetCount,
        ),
        noon,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          rates: [fourADay, everyTwoHours],
          periodCount: belowTargetCount,
        ),
        noon,
      );
    });

    test('a minute rate is the interval when hours would leave a remainder',
        () {
      // 分。90分は時の自然数にならない。10:00 の終了なら 11:30
      const ninetyMinutes = 90;
      final everyNinetyMinutes = countPer(
        n: ninetyMinutes,
        amount: 1,
        periodUnit: PeriodUnit.minute,
      );

      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyNinetyMinutes],
          periodCount: belowTargetCount,
        ),
        DateTime(2026, 11, 9, 11, 30),
      );
    });

    test('a reached daily count moves to the next day', () {
      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyTwoHours],
          periodCount: fourTimes,
        ),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          rates: [fourADay, everyTwoHours],
          periodCount: fourTimes,
        ),
        tomorrowAtNine,
      );
    });

    test('one count per two days advances the schedule and a skip', () {
      final anchor = finished(
        DateAndTime(2026, 11, 7, 17),
        DateAndTime(2026, 11, 7, 18),
      );
      final skipped = Act.by(
        1,
        startWhen: DateAndTime(2026, 11, 9, 12),
        endWhen: DateAndTime(2026, 11, 9, 12),
        completionKind: ActKind.skipped,
      );
      final dayAfterSkip = DateTime(2026, 11, 11, 9);

      expect(
        listAt(
          skipped,
          anchor: anchor,
          rates: [everyTwoDays],
          periodCount: 0,
        ),
        dayAfterSkip,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 11),
          rates: [everyTwoDays],
          periodCount: 0,
        ),
        dayAfterSkip,
      );
    });
  });
}
