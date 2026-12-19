import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/notifications/mem_notifications.dart';

void main() {
  const startOfDay = TimeOfDay(hour: 0, minute: 0);
  // 回。1日の目標。未達と達成を分ける
  const dailyTargetCount = 4;
  // 回。目標未満
  const belowTargetCount = 1;
  // 時間。終了の2時間後が次の時刻
  const twoHours = 2;
  // 時。Routine の時計。開始 0:00 より後
  const routineHour = 9;

  final startOfToday = DateTime(2026, 11, 9);
  final todayAtNine = DateTime(2026, 11, 9, routineHour);
  final tomorrowAtNine = DateTime(2026, 11, 10, routineHour);
  final noon = DateTime(2026, 11, 9, 12);
  final dailyRoutine = Routine.of(
    timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
  );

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
    amount: dailyTargetCount,
    periodUnit: PeriodUnit.day,
  );
  final everyTwoHours = countPer(
    n: twoHours,
    amount: 1,
    periodUnit: PeriodUnit.hour,
  );

  Act finished(DateAndTime start, DateAndTime end) => Act.by(
        1,
        startWhen: start,
        endWhen: end,
      );

  List<Act> finishedTimes(int count) => [
        for (var i = 0; i < count; i++)
          finished(
            DateAndTime(2026, 11, 9, 7, i),
            DateAndTime(2026, 11, 9, 7, i + 1),
          ),
      ];

  Mem memWith(Act latest, {Act? anchor}) => Mem(
        1,
        'm',
        null,
        null,
        latestAct: latest,
        scheduleAnchorAct: anchor ?? latest,
      );

  DateTime startOf(TimeOfDay? dayStart) {
    final start = dayStart ?? startOfDay;
    return DateTime(
      startOfToday.year,
      startOfToday.month,
      startOfToday.day,
      start.hour,
      start.minute,
    );
  }

  DateTime? listAt(
    Act latest, {
    Iterable<Rate> rates = const [],
    Iterable<Act>? acts,
    Act? anchor,
    Routine? routine,
    TimeOfDay? dayStart,
  }) =>
      memWith(latest, anchor: anchor)
          .dueAt(
            startOf(dayStart),
            rates: rates,
            acts: acts ?? [latest],
            routine: routine ?? dailyRoutine,
          )
          ?.at;

  DateTime? fireAt(
    Act latest,
    DateTime now, {
    Iterable<Rate> rates = const [],
    Iterable<Act>? acts,
    Act? anchor,
    Routine? routine,
    TimeOfDay? dayStart,
  }) =>
      MemNotifications.nextRepeatNotifyAt(
        memWith(latest, anchor: anchor),
        const [],
        dayStart ?? startOfDay,
        now,
        rates: rates,
        acts: acts ?? [latest],
        routine: routine ?? dailyRoutine,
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

  group('daily count stays on its day', () {
    test('list stays on today while the count is below the target', () {
      expect(
        listAt(
          doneToday,
          rates: [fourADay],
          acts: finishedTimes(belowTargetCount),
        ),
        todayAtNine,
      );
    });

    test('repeat stays on today when that fixed time is still ahead', () {
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 8),
          rates: [fourADay],
          acts: finishedTimes(belowTargetCount),
        ),
        todayAtNine,
      );
    });

    test('repeat uses the next fixed time when today\'s time is past', () {
      expect(
        fireAt(
          doneToday,
          DateTime(2026, 11, 9, 10),
          rates: [fourADay],
          acts: finishedTimes(belowTargetCount),
        ),
        tomorrowAtNine,
      );
    });

    test('list and repeat move to the next day once the count is reached', () {
      final acts = finishedTimes(dailyTargetCount);

      expect(
        listAt(acts.last, rates: [fourADay], acts: acts),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          acts.last,
          DateTime(2026, 11, 9, 10, 30),
          rates: [fourADay],
          acts: acts,
        ),
        tomorrowAtNine,
      );
    });

    test('list and repeat use the interval on the same logical day', () {
      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyTwoHours],
        ),
        noon,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          rates: [fourADay, everyTwoHours],
        ),
        noon,
      );
    });

    test('an interval that crosses the logical day uses the next routine', () {
      expect(
        listAt(
          endedAtElevenPm,
          rates: [fourADay, everyTwoHours],
        ),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          endedAtElevenPm,
          DateTime(2026, 11, 9, 23, 30),
          rates: [fourADay, everyTwoHours],
        ),
        tomorrowAtNine,
      );
    });

    test('a reached daily count moves to the next day past the hour interval',
        () {
      final acts = [
        ...finishedTimes(dailyTargetCount - 1),
        endedAtTen,
      ];

      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyTwoHours],
          acts: acts,
        ),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 10, 30),
          rates: [fourADay, everyTwoHours],
          acts: acts,
        ),
        tomorrowAtNine,
      );
    });

    test('a skipped latest act moves to the next routine slot', () {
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
          rates: [fourADay],
          acts: [skipped],
        ),
        tomorrowAtNine,
      );
      expect(
        fireAt(
          skipped,
          DateTime(2026, 11, 9, 8),
          anchor: anchor,
          rates: [fourADay],
          acts: [skipped],
        ),
        tomorrowAtNine,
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
          rates: [fourADay],
        ),
        isNull,
      );
    });

    test('is null when there is no routine', () {
      expect(
        MemNotifications.nextRepeatNotifyAt(
          memWith(doneToday),
          const [],
          startOfDay,
          DateTime(2026, 11, 9, 8),
        ),
        isNull,
      );
    });

    test(
        'uses start of day and the next included weekday when there is no clock',
        () {
      const dayStart = TimeOfDay(hour: 5, minute: 30);
      final now = DateTime(2026, 11, 9, 10);
      final dayAfterAnchor = DateTime(2026, 11, 10);
      final wantedWeekday = dayAfterAnchor.weekday % DateTime.daysPerWeek + 1;

      expect(
        MemNotifications.nextRepeatNotifyAt(
          memWith(doneToday),
          const [],
          dayStart,
          now,
          routine: Routine.of(weekdays: {wantedWeekday}),
        ),
        DateTime(2026, 11, 11, dayStart.hour, dayStart.minute),
      );
    });
  });

  group('rates stand in for the daily count and the day span', () {
    // 分。90分は時の自然数にならない。10:00 の終了なら 11:30
    const ninetyMinutes = 90;
    // 日。2日に1回。達成するとその窓の終わりへ進む
    const twoDays = 2;
    final everyNinetyMinutes = countPer(
      n: ninetyMinutes,
      amount: 1,
      periodUnit: PeriodUnit.minute,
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
          acts: finishedTimes(belowTargetCount),
        ),
        todayAtNine,
      );
    });

    test('a minute rate is the interval when hours would leave a remainder',
        () {
      expect(
        listAt(
          endedAtTen,
          rates: [fourADay, everyNinetyMinutes],
        ),
        DateTime(2026, 11, 9, 11, 30),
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
      final dayAfterSkipAtNine = DateTime(2026, 11, 10, routineHour);
      final windowEndAtNine = DateTime(2026, 11, 11, routineHour);

      expect(
        listAt(
          skipped,
          anchor: anchor,
          rates: [everyTwoDays],
          acts: [anchor],
        ),
        dayAfterSkipAtNine,
      );
      expect(
        fireAt(
          endedAtTen,
          DateTime(2026, 11, 9, 11),
          anchor: anchor,
          rates: [everyTwoDays],
          acts: [anchor, endedAtTen],
        ),
        windowEndAtNine,
      );
    });
  });
}
