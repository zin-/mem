import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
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
            mem.dueAt(startOfToday, [])?.at,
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
            mem.dueAt(startOfToday, [])?.at,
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
            mem.dueAt(startOfToday, [])?.at,
            DateTime(2024, 10, 15, 8),
          );
        });

        test('prefers later of period and notification', () {
          final mem = Mem(
            1,
            'm',
            null,
            DateAndTimePeriod(end: DateAndTime(2024, 10, 20, 10)),
          );
          final notifications = [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              3600,
              'repeat at 01:00',
            ),
          ];

          expect(
            mem.dueAt(startOfToday, notifications)?.at,
            DateTime(2024, 10, 20, 10),
          );
        });

        test('advances repeatByDayOfWeek past skip day', () {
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
          final notifications = [
            MemNotification.by(
              1,
              MemNotificationType.repeatByDayOfWeek,
              6,
              'repeat on Sat',
            ),
          ];

          expect(
            mem.dueAt(startOfToday, notifications)?.at,
            DateTime(2024, 10, 19, 9, 0),
          );
        });

        test('advances daily repeat past skip day', () {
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
          final notifications = [
            MemNotification.by(
              1,
              MemNotificationType.repeat,
              3600 + 120,
              'repeat at 01:02',
            ),
          ];

          expect(
            mem
                .dueAt(
                  DateTime(2024, 10, 12),
                  notifications,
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
            mem.dueAt(
              startOfToday,
              [
                MemNotification.by(
                  1,
                  MemNotificationType.repeat,
                  3600,
                  'repeat at 01:00',
                ),
              ],
            )?.at,
            DateTime(2024, 10, 15, 14, 30),
          );
        });

        test(
            'keeps a period time on the skip day when there is no notification',
            () {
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
            mem.dueAt(startOfToday, [])?.at,
            DateTime(2024, 10, 12, 15),
          );
          expect(
            mem.dueAt(startOfToday, null)?.at,
            DateTime(2024, 10, 12, 15),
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
            mem.dueAt(startOfToday, [])?.at,
            DateTime(2024, 10, 20, 10),
          );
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
