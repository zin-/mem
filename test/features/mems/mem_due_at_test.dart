import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';

void main() {
  // 回。週の目標回数
  const weeklyTargetCount = 3;

  final startOfToday = DateTime(2026, 11, 9);
  final todayAtNine = DateTime(2026, 11, 9, 9);
  // 時。開始 0:00 より後なので、時計があるとその日のこの時刻になる
  const dailyClock = TimeOfDay(hour: _routineHour, minute: 0);
  final dailyRoutine = Routine.of(timeOfDay: dailyClock);

  final threePerWeek = Rate(
    type: TargetType.equalTo,
    periodUnitCount: 1,
    unit: TargetUnit.count,
    amount: weeklyTargetCount,
    periodUnit: PeriodUnit.week,
  );

  List<Act> finishedWeeklyActs() => [
        for (var i = 0; i < weeklyTargetCount; i++)
          Act.by(
            1,
            startWhen: DateAndTime(2026, 11, 9, 7, i),
            endWhen: DateAndTime(2026, 11, 9, 7, i + 30),
          ),
      ];

  test('an unmet weekly count stays on today', () {
    expect(
      MemDueAt.of(
        startOfToday: startOfToday,
        routine: dailyRoutine,
        rates: [threePerWeek],
      )?.at,
      todayAtNine,
    );
  });

  test('a met weekly count moves to the next week', () {
    final acts = finishedWeeklyActs();
    // 日。11/9 の週窓から実績が外れるのは 11/16
    final nextWeekAtNine = DateTime(2026, 11, 16, _routineHour);

    expect(
      MemDueAt.of(
        startOfToday: startOfToday,
        now: todayAtNine,
        routine: dailyRoutine,
        rates: [threePerWeek],
        acts: acts,
        latestAct: acts.last,
      )?.at,
      nextWeekAtNine,
    );
  });

  test('a met weekly count with a period still follows the rate window', () {
    final acts = finishedWeeklyActs();
    // 日。期間の開始より、週窓から実績が外れる日の方が後
    final nextWeekStart = DateTime(2026, 11, 16);

    expect(
      MemDueAt.of(
        startOfToday: startOfToday,
        now: todayAtNine,
        rates: [threePerWeek],
        acts: acts,
        latestAct: acts.last,
        period: DateAndTimePeriod(
          start: DateAndTime.from(todayAtNine, timeOfDay: todayAtNine),
        ),
      )?.at,
      nextWeekStart,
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

    Rate onceEveryDays(int days) => Rate(
          type: TargetType.equalTo,
          periodUnitCount: days,
          unit: TargetUnit.count,
          amount: minimumNaturalAmount,
          periodUnit: PeriodUnit.day,
        );

    test(
        'text is the time of at plus n-day from rate, weekdays from routine, and after act',
        () {
      // 日。n 日ごとの間隔
      const everyTwoDays = 2;
      // 秒。act 開始の 1 時間後
      const oneHourAfterStart = 60 * 60;

      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          formatTime,
          formatEveryNDay,
          formatWeekday,
          sundayFirstWeekdays,
          buildAfterActStartedNotificationText,
          rates: [onceEveryDays(everyTwoDays)],
          routine: Routine.of(
            weekdays: const {DateTime.monday, DateTime.sunday},
          ),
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

    test('text is only the time when there is no n-day, weekday, or after act',
        () {
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          formatTime,
          (nDay) => fail('no call'),
          (weekday) => fail('no call'),
          sundayFirstWeekdays,
          (at) => fail('no call'),
        ),
        '9:00 AM',
      );
    });

    test('text is only the time when the routine has a clock but no weekdays',
        () {
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
          formatTime,
          (nDay) => fail('no call'),
          (weekday) => fail('no call'),
          sundayFirstWeekdays,
          (at) => fail('no call'),
          routine: dailyRoutine,
        ),
        '9:00 AM',
      );
    });

    test('text lists routine weekdays in weekdayOrder', () {
      final dueAt = MemDueAt.from(todayAtNine)!;
      final routine = Routine.of(
        weekdays: const {DateTime.monday, DateTime.sunday},
      );

      expect(
        dueAt.text(
          formatTime,
          (nDay) => fail('no call'),
          formatWeekday,
          sundayFirstWeekdays,
          (at) => fail('no call'),
          routine: routine,
        ),
        '9:00 AM, Sun, Mon',
      );
      expect(
        dueAt.text(
          formatTime,
          (nDay) => fail('no call'),
          formatWeekday,
          mondayFirstWeekdays,
          (at) => fail('no call'),
          routine: routine,
        ),
        '9:00 AM, Mon, Sun',
      );
    });

    test('text appends after act when that is the only breakdown', () {
      // 秒。3600 未満なので、開始後の表示は 12:00 AM になる
      const twoSeconds = 2;
      final dueAt = MemDueAt.from(todayAtNine)!;

      expect(
        dueAt.text(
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

    Act skippedOnMonday() => Act.by(
          1,
          startWhen: DateAndTime.from(
            monday.subtract(const Duration(days: 1)),
          ),
          endWhen: DateAndTime.from(monday),
          completionKind: ActKind.skipped,
        );

    test('after a skip, a clock on every day moves to the next day', () {
      final skipped = skippedOnMonday();

      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(timeOfDay: routineClock),
          acts: [skipped],
          latestAct: skipped,
        )?.at,
        tuesdayAtNine,
      );
    });

    test('after a skip, the next day is one the routine includes', () {
      final skipped = skippedOnMonday();

      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(
            timeOfDay: routineClock,
            weekdays: const {DateTime.monday, DateTime.friday},
          ),
          acts: [skipped],
          latestAct: skipped,
        )?.at,
        fridayAtNine,
      );
    });

    test('a met weekly count moves to the next week the routine includes', () {
      final acts = [
        for (var i = 0; i < weeklyTargetCount; i++)
          Act.by(
            1,
            startWhen: DateAndTime(2026, 12, 14, 7, i),
            endWhen: DateAndTime(2026, 12, 14, 7, i + 30),
          ),
      ];
      // 日。12/14 の週窓から実績が外れる翌週の月曜
      final nextMondayAtNine = DateTime(2026, 12, 21, _routineHour);

      expect(
        MemDueAt.of(
          startOfToday: monday,
          now: DateTime(2026, 12, 14, _routineHour),
          routine: Routine.of(
            timeOfDay: routineClock,
            weekdays: const {DateTime.monday, DateTime.friday},
          ),
          rates: [threePerWeek],
          acts: acts,
          latestAct: acts.last,
        )?.at,
        nextMondayAtNine,
      );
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

    test('uses each weekday clock as the next slot', () {
      // 時。月曜の 9:00 と違うので、火曜の枠はこの時刻になる
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: 0);
      final tuesdayAtTen = DateTime(2026, 12, 15, tuesdayHour);
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday, DateTime.tuesday},
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: routine,
        )?.at,
        mondayAtNine,
      );
      expect(
        MemDueAt.of(
          startOfToday: mondayAfterClock,
          routine: routine,
        )?.at,
        tuesdayAtTen,
      );
      expect(
        MemDueAt.of(
          startOfToday: DateTime(2026, 12, 15),
          routine: routine,
        )?.at,
        tuesdayAtTen,
      );
    });

    test('after a skip, the next included day uses that weekday clock', () {
      // 時。月曜の 9:00 と違うので、skip の次の火曜はこの時刻になる
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: 0);
      final tuesdayAtTen = DateTime(2026, 12, 15, tuesdayHour);
      final skipped = Act.by(
        1,
        startWhen: DateAndTime.from(
          monday.subtract(const Duration(days: 1)),
        ),
        endWhen: DateAndTime.from(monday),
        completionKind: ActKind.skipped,
      );

      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: Routine.of(
            timeOfDay: routineClock,
            weekdays: const {DateTime.monday, DateTime.tuesday},
            weekdayTimes: const {DateTime.tuesday: tuesdayClock},
          ),
          acts: [skipped],
          latestAct: skipped,
        )?.at,
        tuesdayAtTen,
      );
    });
  });

  group('of from rates', () {
    // 2026-12-14 は月曜。15日は火曜、21日は翌週の月曜
    // 時。開始 0:00 より後。時計 9:00 を過ぎている
    const afterClockHour = 10;
    // 時。時計 9:00 より前なので、未達なら当日の対象時刻が残る
    const beforeClockHour = 8;
    final monday = DateTime(2026, 12, 14);
    final mondayAtNine = DateTime(2026, 12, 14, _routineHour);
    final mondayAfterClock = DateTime(2026, 12, 14, afterClockHour);
    final mondayBeforeClock = DateTime(2026, 12, 14, beforeClockHour);
    final tuesdayAtNine = DateTime(2026, 12, 15, _routineHour);
    final nextMondayAtNine = DateTime(2026, 12, 21, _routineHour);
    const routineClock = TimeOfDay(hour: _routineHour, minute: 0);
    final dailyRoutine = Routine.of(timeOfDay: routineClock);
    // 回。1日の目標。未達と達成を分ける
    const fourTimes = 4;
    const threeTimes = 3;
    const oneTime = 1;
    // 日。2日に1回の窓
    const twoDays = 2;
    // 時間。24 で割り切れ、日とは別の単位
    const sixHours = 6;
    // 分。時の自然数にならない間隔
    const ninetyMinutes = 90;
    // 回。一生の目標。繰り返す単位ではない
    const lifetimeCount = 5;
    // 分。1日の時間目標
    const thirtyMinutes = 30;
    // 秒。Rate の時間 M は秒で持つ
    const thirtyMinutesSeconds = thirtyMinutes * 60;
    // 分。未達の実績。目標の半分より短い
    const tenMinutes = 10;
    // 分。二つ足すと30分になる
    const fifteenMinutes = 15;

    Rate countRate({
      required int amount,
      required PeriodUnit periodUnit,
      int periodUnitCount = 1,
      TargetType type = TargetType.equalTo,
    }) =>
        Rate(
          type: type,
          periodUnitCount: periodUnitCount,
          unit: TargetUnit.count,
          amount: amount,
          periodUnit: periodUnit,
        );

    Rate timeRate({
      required int amount,
      required PeriodUnit periodUnit,
      int periodUnitCount = 1,
      TargetType type = TargetType.equalTo,
    }) =>
        Rate(
          type: type,
          periodUnitCount: periodUnitCount,
          unit: TargetUnit.time,
          amount: amount,
          periodUnit: periodUnit,
        );

    Act finishedAt(int hour, {int minute = 0, int day = 14}) => Act.by(
          1,
          startWhen: DateAndTime(2026, 12, day, hour, minute),
          endWhen: DateAndTime(2026, 12, day, hour, minute + 30),
        );

    List<Act> finishedTimes(int count) => [
          for (var i = 0; i < count; i++) finishedAt(7, minute: i),
        ];

    Act lastedMinutes(
      int minutes, {
      int hour = 7,
      int minute = 0,
      int day = 14,
    }) =>
        Act.by(
          1,
          startWhen: DateAndTime(2026, 12, day, hour, minute),
          endWhen: DateAndTime(2026, 12, day, hour, minute + minutes),
        );

    DateTime? dueAt({
      required Iterable<Rate> rates,
      Iterable<Act> acts = const [],
      Act? latestAct,
      Act? scheduleAnchorAct,
      DateTime? now,
      Routine? routine,
    }) =>
        MemDueAt.of(
          startOfToday: monday,
          now: now ?? mondayAfterClock,
          routine: routine ?? dailyRoutine,
          rates: rates,
          acts: acts,
          latestAct: latestAct ?? (acts.isEmpty ? null : acts.last),
          scheduleAnchorAct: scheduleAnchorAct,
        )?.at;

    test('an unmet daily count stays on the routine time', () {
      final acts = finishedTimes(oneTime);

      expect(
        dueAt(
          rates: [countRate(amount: fourTimes, periodUnit: PeriodUnit.day)],
          acts: acts,
          now: mondayBeforeClock,
        ),
        mondayAtNine,
      );
    });

    test('a reached daily count moves to the next day', () {
      final acts = finishedTimes(fourTimes);

      expect(
        dueAt(
          rates: [countRate(amount: fourTimes, periodUnit: PeriodUnit.day)],
          acts: acts,
        ),
        tuesdayAtNine,
      );
    });

    test('a reached Monday count of one moves to Tuesday', () {
      // 回。月曜は1回、火曜は2回
      const mondayCount = 1;
      const tuesdayCount = 2;
      // 時。月曜の 9:00 と違うので、火曜の枠はこの時刻になる
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: 0);
      final tuesdayAtTen = DateTime(2026, 12, 15, tuesdayHour);
      final mondayActs = finishedTimes(mondayCount);
      final rates = [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: mondayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.monday},
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: tuesdayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.tuesday},
        ),
      ];
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday, DateTime.tuesday},
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(
        MemDueAt.of(
          startOfToday: monday,
          now: mondayAfterClock,
          routine: routine,
          rates: rates,
          acts: mondayActs,
          latestAct: mondayActs.last,
        )?.at,
        tuesdayAtTen,
      );
    });

    test('Tuesday stays until that day count of two is reached', () {
      // 回。火曜は2回までその日に残る
      const mondayCount = 1;
      const tuesdayCount = 2;
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: 0);
      final tuesday = DateTime(2026, 12, 15);
      final tuesdayAtTen = DateTime(2026, 12, 15, tuesdayHour);
      final nextMondayAtNine = DateTime(2026, 12, 21, _routineHour);
      final tuesdayOnce = [finishedAt(7, day: 15)];
      final tuesdayTwice = [
        finishedAt(7, day: 15),
        finishedAt(8, day: 15),
      ];
      final rates = [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: mondayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.monday},
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: tuesdayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.tuesday},
        ),
      ];
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday, DateTime.tuesday},
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(
        MemDueAt.of(
          startOfToday: tuesday,
          routine: routine,
          rates: rates,
          acts: tuesdayOnce,
          latestAct: tuesdayOnce.last,
        )?.at,
        tuesdayAtTen,
      );
      expect(
        MemDueAt.of(
          startOfToday: tuesday,
          now: tuesdayAtTen,
          routine: routine,
          rates: rates,
          acts: tuesdayTwice,
          latestAct: tuesdayTwice.last,
        )?.at,
        nextMondayAtNine,
      );
    });

    test('an interval applies on Tuesday when that day count is two', () {
      // 回。火曜は2回なので、その日だけ間隔が効く
      const mondayCount = 1;
      const tuesdayCount = 2;
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: 0);
      final tuesday = DateTime(2026, 12, 15);
      final endedAtTen = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 15, 9),
        endWhen: DateAndTime(2026, 12, 15, 10),
      );
      final todayAtSixteen = DateTime(2026, 12, 15, 16);
      // 時分。終了 10:00 のあと、間隔の 16:00 より前
      final afterEnd = DateTime(2026, 12, 15, 10, 30);
      final rates = [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: mondayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.monday},
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: tuesdayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.tuesday},
        ),
        countRate(
          amount: oneTime,
          periodUnit: PeriodUnit.hour,
          periodUnitCount: sixHours,
        ),
      ];
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday, DateTime.tuesday},
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(
        MemDueAt.of(
          startOfToday: tuesday,
          now: afterEnd,
          routine: routine,
          rates: rates,
          acts: [endedAtTen],
          latestAct: endedAtTen,
        )?.at,
        todayAtSixteen,
      );
    });

    test('a Tuesday daily count is a slot when the routine is Monday only', () {
      // 回。火曜の1日回数。Routine の曜日に無くても対象の日になる
      const tuesdayCount = 2;
      final tuesday = DateTime(2026, 12, 15);
      final rates = [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: tuesdayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.tuesday},
        ),
      ];
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday},
      );

      expect(
        MemDueAt.of(
          startOfToday: tuesday,
          routine: routine,
          rates: rates,
        )?.at,
        tuesdayAtNine,
      );
    });

    test('an interval does not apply on Monday when that day count is one', () {
      // 回。月曜は1回なので、間隔はその日には効かない
      const mondayCount = 1;
      const tuesdayCount = 2;
      final endedSundayNight = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 13, 22),
        endWhen: DateAndTime(2026, 12, 13, 23),
      );
      final rates = [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: mondayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.monday},
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: minimumNaturalAmount,
          unit: TargetUnit.count,
          amount: tuesdayCount,
          periodUnit: PeriodUnit.day,
          weekdays: const {DateTime.tuesday},
        ),
        countRate(
          amount: oneTime,
          periodUnit: PeriodUnit.hour,
          periodUnitCount: sixHours,
        ),
      ];
      final routine = Routine.of(
        timeOfDay: routineClock,
        weekdays: const {DateTime.monday, DateTime.tuesday},
      );

      expect(
        MemDueAt.of(
          startOfToday: monday,
          routine: routine,
          rates: rates,
          acts: [endedSundayNight],
          latestAct: endedSundayNight,
        )?.at,
        mondayAtNine,
      );
    });

    test('a reached count in two days moves to the end of that window', () {
      final anchor = finishedAt(7, day: 13);
      final acts = [anchor];

      expect(
        dueAt(
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.day,
              periodUnitCount: twoDays,
            ),
          ],
          acts: acts,
          latestAct: anchor,
          scheduleAnchorAct: anchor,
        ),
        tuesdayAtNine,
      );
    });

    test('a reached weekly count moves to the next week', () {
      final acts = finishedTimes(threeTimes);

      expect(
        dueAt(
          rates: [countRate(amount: threeTimes, periodUnit: PeriodUnit.week)],
          acts: acts,
        ),
        nextMondayAtNine,
      );
    });

    test('a reached monthly count moves to the next month window', () {
      final acts = finishedTimes(oneTime);
      // 日。12/14 の実績が trailing の月窓から外れるのは 1/14
      final nextMonthAtNine = DateTime(2027, 1, 14, _routineHour);

      expect(
        dueAt(
          rates: [countRate(amount: oneTime, periodUnit: PeriodUnit.month)],
          acts: acts,
        ),
        nextMonthAtNine,
      );
    });

    test('a reached yearly count moves to the next year window', () {
      final acts = finishedTimes(oneTime);
      // 日。12/14 の実績が trailing の年窓から外れるのは翌年の 12/14
      final nextYearAtNine = DateTime(2027, 12, 14, _routineHour);

      expect(
        dueAt(
          rates: [countRate(amount: oneTime, periodUnit: PeriodUnit.year)],
          acts: acts,
        ),
        nextYearAtNine,
      );
    });

    test('an hour rate uses the end of the last act plus the interval', () {
      final endedAtTen = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 9),
        endWhen: DateAndTime(2026, 12, 14, 10),
      );
      final todayAtSixteen = DateTime(2026, 12, 14, 16);
      // 時分。終了 10:00 のあと、間隔の 16:00 より前
      final afterEnd = DateTime(2026, 12, 14, 10, 30);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.hour,
              periodUnitCount: sixHours,
            ),
          ],
          acts: [endedAtTen],
          latestAct: endedAtTen,
          now: afterEnd,
        ),
        todayAtSixteen,
      );
    });

    test('a minute rate uses the end of the last act plus the interval', () {
      final endedAtTen = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 9),
        endWhen: DateAndTime(2026, 12, 14, 10),
      );
      final todayAtHalfPastEleven = DateTime(2026, 12, 14, 11, 30);
      final afterEnd = DateTime(2026, 12, 14, 10, 30);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.minute,
              periodUnitCount: ninetyMinutes,
            ),
          ],
          acts: [endedAtTen],
          latestAct: endedAtTen,
          now: afterEnd,
        ),
        todayAtHalfPastEleven,
      );
    });

    test(
        'a crossed hour interval whose next day slot is already past stays settled',
        () {
      final endedAtElevenPm = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 22),
        endWhen: DateAndTime(2026, 12, 14, 23),
      );
      // 時。終了の翌日で、間隔の終わり 5:00 より前。開始 0:00 の枠はもう過ぎている
      const afterMidnightHour = 3;
      final afterMidnight = DateTime(2026, 12, 15, afterMidnightHour);
      final nextDayStart = DateTime(2026, 12, 16);

      expect(
        MemDueAt.of(
          startOfToday: DateTime(2026, 12, 15),
          now: afterMidnight,
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.hour,
              periodUnitCount: sixHours,
            ),
          ],
          acts: [endedAtElevenPm],
          latestAct: endedAtElevenPm,
        )?.at,
        nextDayStart,
      );
    });

    test('an hour interval that crosses the logical day uses the next routine',
        () {
      final endedAtElevenPm = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 22),
        endWhen: DateAndTime(2026, 12, 14, 23),
      );
      // 時分。終了のあと。6時間後は翌日 5:00 で、論理日を越える
      final afterEnd = DateTime(2026, 12, 14, 23, 30);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.hour,
              periodUnitCount: sixHours,
            ),
          ],
          acts: [endedAtElevenPm],
          latestAct: endedAtElevenPm,
          now: afterEnd,
        ),
        tuesdayAtNine,
      );
    });

    test('a skip moves to the next routine slot', () {
      final skipped = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 12),
        endWhen: DateAndTime(2026, 12, 14, 12),
        completionKind: ActKind.skipped,
      );

      expect(
        dueAt(
          rates: [countRate(amount: fourTimes, periodUnit: PeriodUnit.day)],
          acts: [skipped],
          latestAct: skipped,
          // 時分。skip の 12:00 より後
          now: DateTime(2026, 12, 14, 12, 30),
        ),
        tuesdayAtNine,
      );
    });

    test('lessThan at the cap moves to the next unit', () {
      final acts = finishedTimes(threeTimes);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: threeTimes,
              periodUnit: PeriodUnit.day,
              type: TargetType.lessThan,
            ),
          ],
          acts: acts,
        ),
        tuesdayAtNine,
      );
    });

    test('moreThan stays while the actual is only equal to M', () {
      final acts = finishedTimes(threeTimes);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: threeTimes,
              periodUnit: PeriodUnit.day,
              type: TargetType.moreThan,
            ),
          ],
          acts: acts,
          now: mondayBeforeClock,
        ),
        mondayAtNine,
      );
    });

    test('a lifetime rate does not change the routine time', () {
      expect(
        dueAt(
          rates: [
            Rate(
              type: TargetType.equalTo,
              periodUnitCount: lifetimeCount,
              unit: TargetUnit.count,
              amount: null,
              periodUnit: PeriodUnit.all,
            ),
          ],
          acts: finishedTimes(lifetimeCount),
          now: mondayBeforeClock,
        ),
        mondayAtNine,
      );
    });

    test('without acts, a daily count stays on the routine time', () {
      expect(
        dueAt(
          rates: [countRate(amount: fourTimes, periodUnit: PeriodUnit.day)],
          now: mondayBeforeClock,
        ),
        mondayAtNine,
      );
    });

    test('an hour rate without a finished act stays on the routine time', () {
      expect(
        dueAt(
          rates: [
            countRate(
              amount: oneTime,
              periodUnit: PeriodUnit.hour,
              periodUnitCount: sixHours,
            ),
          ],
          now: mondayBeforeClock,
        ),
        mondayAtNine,
      );
    });

    test('an unmet hour count stays on the routine time', () {
      final endedAtTen = Act.by(
        1,
        startWhen: DateAndTime(2026, 12, 14, 9),
        endWhen: DateAndTime(2026, 12, 14, 10),
      );
      // 回。1回では未達。間隔の窓には入っている
      const twoTimes = 2;
      final afterEnd = DateTime(2026, 12, 14, 10, 30);

      expect(
        dueAt(
          rates: [
            countRate(
              amount: twoTimes,
              periodUnit: PeriodUnit.hour,
              periodUnitCount: sixHours,
            ),
          ],
          acts: [endedAtTen],
          latestAct: endedAtTen,
          now: afterEnd,
        ),
        tuesdayAtNine,
      );
    });

    test('a daily count reached every day stops at the step cap', () {
      // 日。due の探索上限と同じ。毎日達成し続けるとこの回数で打ち切る
      const dueAtStepCapDays = 400;
      final acts = [
        for (var i = 0; i < dueAtStepCapDays; i++) finishedAt(7, day: 14 + i),
      ];
      final afterCap = DateTime(2026, 12, 14 + dueAtStepCapDays, _routineHour);

      expect(
        dueAt(
          rates: [countRate(amount: oneTime, periodUnit: PeriodUnit.day)],
          acts: acts,
        ),
        afterCap,
      );
    });

    group('multiple rates', () {
      Rate fourADay() =>
          countRate(amount: fourTimes, periodUnit: PeriodUnit.day);

      Rate everySixHours() => countRate(
            amount: oneTime,
            periodUnit: PeriodUnit.hour,
            periodUnitCount: sixHours,
          );

      Rate threeAWeek() =>
          countRate(amount: threeTimes, periodUnit: PeriodUnit.week);

      Act endedAtTen() => Act.by(
            1,
            startWhen: DateAndTime(2026, 12, 14, 9),
            endWhen: DateAndTime(2026, 12, 14, 10),
          );

      test(
          'one act waits the later hour interval while the daily count is unmet',
          () {
        final last = endedAtTen();
        final todayAtSixteen = DateTime(2026, 12, 14, 16);
        // 時分。終了 10:00 のあと、間隔の 16:00 より前
        final afterEnd = DateTime(2026, 12, 14, 10, 30);

        expect(
          dueAt(
            rates: [fourADay(), everySixHours()],
            acts: [last],
            latestAct: last,
            now: afterEnd,
          ),
          todayAtSixteen,
        );
      });

      test('a reached daily count moves to the next day past the hour interval',
          () {
        final acts = [
          ...finishedTimes(threeTimes),
          endedAtTen(),
        ];
        final last = acts.last;
        // 時分。終了 10:00 のあと。6 時間後は当日 16:00 で、翌日より早い
        final afterEnd = DateTime(2026, 12, 14, 10, 30);

        expect(
          dueAt(
            rates: [everySixHours(), fourADay()],
            acts: acts,
            latestAct: last,
            now: afterEnd,
          ),
          tuesdayAtNine,
        );
      });

      test(
          'a reached weekly count waits the next week while the daily count is unmet',
          () {
        expect(
          dueAt(
            rates: [fourADay(), threeAWeek()],
            acts: finishedTimes(threeTimes),
          ),
          nextMondayAtNine,
        );
      });

      test('the later allowed time does not depend on the order of rates', () {
        expect(
          dueAt(
            rates: [threeAWeek(), fourADay()],
            acts: finishedTimes(threeTimes),
          ),
          nextMondayAtNine,
        );
      });

      test('unmet rates stay on the routine time', () {
        expect(
          dueAt(
            rates: [fourADay(), threeAWeek()],
            acts: finishedTimes(oneTime),
            now: mondayBeforeClock,
          ),
          mondayAtNine,
        );
      });
    });

    group('time rates', () {
      Rate thirtyMinutesADay() => timeRate(
            amount: thirtyMinutesSeconds,
            periodUnit: PeriodUnit.day,
          );

      test('an unmet daily time stays on the routine time', () {
        final acts = [lastedMinutes(tenMinutes)];

        expect(
          dueAt(
            rates: [thirtyMinutesADay()],
            acts: acts,
            now: mondayBeforeClock,
          ),
          mondayAtNine,
        );
      });

      test('a reached daily time moves to the next day', () {
        final acts = [lastedMinutes(thirtyMinutes)];

        expect(
          dueAt(
            rates: [thirtyMinutesADay()],
            acts: acts,
            now: mondayBeforeClock,
          ),
          tuesdayAtNine,
        );
      });

      test('durations in the window add up to the time goal', () {
        final acts = [
          lastedMinutes(fifteenMinutes),
          lastedMinutes(fifteenMinutes, minute: fifteenMinutes),
        ];

        expect(
          dueAt(
            rates: [thirtyMinutesADay()],
            acts: acts,
            now: mondayBeforeClock,
          ),
          tuesdayAtNine,
        );
      });

      test('duration outside the window does not count', () {
        final yesterday = lastedMinutes(thirtyMinutes, day: 13);
        final today = lastedMinutes(tenMinutes);

        expect(
          dueAt(
            rates: [thirtyMinutesADay()],
            acts: [yesterday, today],
            latestAct: today,
            now: mondayBeforeClock,
          ),
          mondayAtNine,
        );
      });

      test('duration ending at the hour window start counts toward the goal',
          () {
        final endedAtTen = lastedMinutes(thirtyMinutes, hour: 9, minute: 30);
        final todayAtSixteen = DateTime(2026, 12, 14, 16);
        // 時分。終了 10:00 のあと、間隔の 16:00 より前
        final afterEnd = DateTime(2026, 12, 14, 10, 30);

        expect(
          dueAt(
            rates: [
              timeRate(
                amount: thirtyMinutesSeconds,
                periodUnit: PeriodUnit.hour,
                periodUnitCount: sixHours,
              ),
            ],
            acts: [endedAtTen],
            latestAct: endedAtTen,
            now: afterEnd,
          ),
          todayAtSixteen,
        );
      });

      test('lessThan time at the cap moves to the next unit', () {
        final acts = [lastedMinutes(thirtyMinutes)];

        expect(
          dueAt(
            rates: [
              timeRate(
                amount: thirtyMinutesSeconds,
                periodUnit: PeriodUnit.day,
                type: TargetType.lessThan,
              ),
            ],
            acts: acts,
            now: mondayBeforeClock,
          ),
          tuesdayAtNine,
        );
      });

      test('moreThan time stays while the actual is only equal to M', () {
        final acts = [lastedMinutes(thirtyMinutes)];

        expect(
          dueAt(
            rates: [
              timeRate(
                amount: thirtyMinutesSeconds,
                periodUnit: PeriodUnit.day,
                type: TargetType.moreThan,
              ),
            ],
            acts: acts,
            now: mondayBeforeClock,
          ),
          mondayAtNine,
        );
      });
    });
  });
}

// 時。日付だけの起点より後なので、次の時刻はその日のこの時になる
const _routineHour = 9;
