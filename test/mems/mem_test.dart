import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/notifications/schedule.dart';
import 'package:test/test.dart';

void main() => group('Mem', () {
      final anchor = Act.by(
        1,
        startWhen: DateAndTime(2024, 10, 5, 12),
        endWhen: DateAndTime(2024, 10, 5, 12),
        completionKind: ActKind.finished,
      );

      test('done and undone preserve scheduleAnchorAct', () {
        final mem = Mem(
          1,
          'm',
          null,
          null,
          latestAct: anchor,
          scheduleAnchorAct: anchor,
        );

        expect(
            mem.done(DateTime(2024, 10, 12)).scheduleAnchorAct, same(anchor));
        expect(mem.undone().scheduleAnchorAct, same(anchor));
      });

      group('dueAt', () {
        final startOfToday = DateTime(2024, 10, 12, 9, 0);
        // 時。一日の開始 9:00 と同じ。時計が無い Routine の代わりに時刻を固定する
        const startHour = 9;
        final dailyAtStart = Routine.of(
          timeOfDay: const TimeOfDay(hour: startHour, minute: 0),
        );
        // 秒。01:02 の Routine。skip の翌日はこの時刻になる
        const oneOhTwoSeconds = 3600 + 120;
        final dailyAtOneOhTwo = Routine.of(
          timeOfDay: TimeOfDay(
            hour: oneOhTwoSeconds ~/ Duration.secondsPerHour,
            minute: (oneOhTwoSeconds % Duration.secondsPerHour) ~/
                Duration.secondsPerMinute,
          ),
        );
        final saturdayOnly = Routine.of(
          timeOfDay: const TimeOfDay(hour: startHour, minute: 0),
          weekdays: const {DateTime.saturday},
        );
        // 回。1日の目標。達成すると翌日へ進む
        const fourTimes = 4;
        final fourADay = Rate(
          type: TargetType.equalTo,
          periodUnitCount: 1,
          unit: TargetUnit.count,
          amount: fourTimes,
          periodUnit: PeriodUnit.day,
        );

        Act finishedAt(int hour, {int minute = 0}) => Act.by(
              1,
              startWhen: DateAndTime(2024, 10, 12, hour, minute),
              endWhen: DateAndTime(2024, 10, 12, hour, minute + 20),
            );

        test('uses period end when start is before today', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(
              start: DateAndTime(2024, 10, 10),
              end: DateAndTime(2024, 10, 15, 14, 30),
            ),
          );

          expect(
            mem.dueAt(startOfToday)?.at,
            DateTime(2024, 10, 15, 14, 30),
          );
        });

        test('uses period start when start is on or after today', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(
              start: DateAndTime(2024, 10, 12, 10),
              end: DateAndTime(2024, 10, 15, 14, 30),
            ),
          );

          expect(
            mem.dueAt(startOfToday)?.at,
            DateTime(2024, 10, 12, 10),
          );
        });

        test('uses period start when only start is set', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(start: DateAndTime(2024, 10, 15, 8)),
          );

          expect(
            mem.dueAt(startOfToday)?.at,
            DateTime(2024, 10, 15, 8),
          );
        });

        test('prefers later of period and routine', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(end: DateAndTime(2024, 10, 20, 10)),
          );

          expect(
            mem.dueAt(startOfToday, routine: dailyAtStart)?.at,
            DateTime(2024, 10, 20, 10),
          );
        });

        test('advances a weekday routine past skip day', () {
          final skipDay = DateAndTime(2024, 10, 12, 12);
          final mem = Mem(
            1,
            'm',
            null,
            null,
            latestAct: Act.by(
              1,
              startWhen: skipDay,
              endWhen: skipDay,
              completionKind: ActKind.skipped,
            ),
          );

          expect(
            mem.dueAt(startOfToday, routine: saturdayOnly)?.at,
            DateTime(2024, 10, 19, 9, 0),
          );
        });

        test('advances a daily routine past skip day', () {
          final skipDay = DateAndTime(2024, 10, 12, 12);
          final mem = Mem(
            1,
            'm',
            null,
            null,
            latestAct: Act.by(
              1,
              startWhen: skipDay,
              endWhen: skipDay,
              completionKind: ActKind.skipped,
            ),
          );

          expect(
            mem
                .dueAt(
                  DateTime(2024, 10, 12),
                  routine: dailyAtOneOhTwo,
                )
                ?.at,
            DateTime(2024, 10, 13, 1, 2),
          );
        });

        test('keeps a time that is already after the skip day', () {
          final skipDay = DateAndTime(2024, 10, 12, 12);
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(end: DateAndTime(2024, 10, 15, 14, 30)),
            latestAct: Act.by(
              1,
              startWhen: skipDay,
              endWhen: skipDay,
              completionKind: ActKind.skipped,
            ),
          );

          expect(
            mem.dueAt(startOfToday, routine: dailyAtStart)?.at,
            DateTime(2024, 10, 15, 14, 30),
          );
        });

        test('a skip without a routine still moves to the next day', () {
          final skipDay = DateAndTime(2024, 10, 12, 12);
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(end: DateAndTime(2024, 10, 12, 15)),
            latestAct: Act.by(
              1,
              startWhen: skipDay,
              endWhen: skipDay,
              completionKind: ActKind.skipped,
            ),
          );

          expect(
            mem.dueAt(startOfToday)?.at,
            DateTime(2024, 10, 13, startHour),
          );
        });

        test('keeps dueAt when a skipped act has no end', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(end: DateAndTime(2024, 10, 20, 10)),
            latestAct: _SkippedWithoutEnd(),
          );

          expect(
            mem.dueAt(startOfToday)?.at,
            DateTime(2024, 10, 20, 10),
          );
        });

        test('a reached daily count from acts moves to the next day', () {
          final acts = [
            for (var i = 0; i < fourTimes; i++) finishedAt(10, minute: i),
          ];
          final mem = Mem(
            1,
            'm',
            null,
            null,
            latestAct: acts.last,
          );

          expect(
            mem
                .dueAt(
                  startOfToday,
                  rates: [fourADay],
                  acts: acts,
                  routine: dailyAtStart,
                )
                ?.at,
            DateTime(2024, 10, 13, startHour),
          );
        });

        test('without a routine, rates, or period, there is no due time', () {
          expect(Mem(1, 'm', null, null).dueAt(startOfToday), isNull);
        });
      });

      test('periodSchedules places an all-day period on the day boundary', () {
        // 時。一日の開始。終日の開始通知はこの時刻
        const startHour = 9;
        // 分。開始は時ちょうど
        const startMinute = 0;
        // 時。終日の終了は、翌日の開始の1分前
        const endHour = 8;
        // 分。終日の終了は、翌日の開始の1分前
        const endMinute = 59;
        const startOfDay = TimeOfDay(hour: startHour, minute: startMinute);
        final mem = Mem(
          1,
          'm',
          null,
          DateAndTimePeriod(
            start: DateAndTime(2024, 10, 12),
            end: DateAndTime(2024, 10, 15),
          ),
        );

        final schedules = mem.periodSchedules(startOfDay).toList();

        expect(
          (schedules[0] as TimedSchedule).startAt,
          DateTime(2024, 10, 12, startHour, startMinute),
        );
        expect(
          (schedules[1] as TimedSchedule).startAt,
          DateTime(2024, 10, 16, endHour, endMinute),
        );
      });
    });

class _SkippedWithoutEnd extends Act {
  _SkippedWithoutEnd()
      : super(
          1,
          null,
          null,
          ActState.finished,
          ActKind.skipped,
        );

  @override
  FinishedAct finish(DateAndTime when) =>
      FinishedAct(memId, when, when, actKind: ActKind.skipped);

  @override
  ActiveAct start(DateAndTime when) => ActiveAct(memId, when);
}
