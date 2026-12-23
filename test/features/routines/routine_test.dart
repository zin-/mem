import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/routines/routine.dart';

void main() {
  // 時と分。日付に付いた時刻が違っても、曜日が同じなら対象は同じ
  const morningHour = 9;
  const morningMinute = 0;
  const nightHour = 23;
  const nightMinute = 59;
  const morning = TimeOfDay(hour: morningHour, minute: morningMinute);

  // 2026-12-14 は月曜。21日は次の月曜、15日は火曜、18日は金曜
  final mondayMorning = DateTime(2026, 12, 14, morningHour, morningMinute);
  final nextMondayNight = DateTime(2026, 12, 21, nightHour, nightMinute);
  final tuesdayMorning = DateTime(2026, 12, 15, morningHour, morningMinute);
  final fridayMorning = DateTime(2026, 12, 18, morningHour, morningMinute);

  group('Routine', () {
    test('is absent when time and weekdays are both absent', () {
      expect(Routine.of(), isNull);
      expect(Routine.of(weekdays: const []), isNull);
    });

    test('holds a time and includes every day when weekdays are empty', () {
      final routine = Routine.of(timeOfDay: morning);

      expect(routine?.timeOfDay, morning);
      expect(routine?.weekdays, isEmpty);
      expect(routine?.includes(mondayMorning), isTrue);
      expect(routine?.includes(tuesdayMorning), isTrue);
      expect(routine?.includes(nextMondayNight), isTrue);
    });

    test('includes a day by its weekday alone', () {
      final routine = Routine.of(
        timeOfDay: morning,
        weekdays: const {DateTime.monday},
      );

      expect(routine?.timeOfDay, morning);
      expect(routine?.weekdays, {DateTime.monday});
      expect(routine?.includes(mondayMorning), isTrue);
      expect(routine?.includes(nextMondayNight), isTrue);
      expect(routine?.includes(tuesdayMorning), isFalse);
    });

    test('holds weekdays without a clock', () {
      final routine = Routine.of(
        weekdays: const {DateTime.monday, DateTime.friday},
      );

      expect(routine?.timeOfDay, isNull);
      expect(
        routine?.weekdays,
        {DateTime.monday, DateTime.friday},
      );
      expect(routine?.includes(mondayMorning), isTrue);
      expect(routine?.includes(fridayMorning), isTrue);
      expect(routine?.includes(tuesdayMorning), isFalse);
    });

    test('holds a clock for a weekday and uses the default on the others', () {
      // 時。既定の 9:00 と違うので、火曜だけこの時刻になる
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: morningMinute);
      final routine = Routine.of(
        timeOfDay: morning,
        weekdays: const {DateTime.monday, DateTime.tuesday},
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(routine?.timeOfDay, morning);
      expect(routine?.weekdayTimes, {DateTime.tuesday: tuesdayClock});
      expect(routine?.timeOn(mondayMorning), morning);
      expect(routine?.timeOn(tuesdayMorning), tuesdayClock);
    });

    test('is present when only a weekday clock is given', () {
      // 時。既定の時計も対象曜日も無く、火曜の時刻だけで Routine になる
      const tuesdayHour = 10;
      const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: morningMinute);
      final routine = Routine.of(
        weekdayTimes: const {DateTime.tuesday: tuesdayClock},
      );

      expect(routine, isNotNull);
      expect(routine?.timeOfDay, isNull);
      expect(routine?.weekdays, isEmpty);
      expect(routine?.timeOn(tuesdayMorning), tuesdayClock);
      expect(routine?.timeOn(mondayMorning), isNull);
    });
  });
}
