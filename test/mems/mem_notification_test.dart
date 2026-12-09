import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:test/test.dart';

const _name = 'MemNotification test';

void main() => group(_name, () {
      group(': nextNotifyAt', () {
        final startOfToday = DateTime(2024, 10, 12, 0, 0, 0, 0, 0);

        group(': repeat', () {
          final memRepeatNotifications = [
            null,
            MemNotification.by(
                0, MemNotificationType.repeat, 3600 + 120, "repeat at 01:02"),
          ];
          final memRepeatByNDayNotifications = [
            null,
            MemNotification.by(
                0, MemNotificationType.repeatByNDay, 2, "repeat by 2 day"),
          ];
          final memRepeatByDayOfWeekNotifications = [
            null,
            MemNotification.by(
                0, MemNotificationType.repeatByDayOfWeek, 6, "repeat on Sat"),
          ];

          final acts = {
            'no act': null,
            'day before yesterday act': Act.by(
              0,
              startWhen: DateAndTime.from(startOfToday)
                  .subtract(const Duration(days: 2)),
              endWhen: DateAndTime.from(startOfToday),
            ),
            'yesterday act': Act.by(
              0,
              startWhen: DateAndTime.from(startOfToday).subtract(
                const Duration(days: 1),
              ),
              endWhen: DateAndTime.from(startOfToday),
            ),
            'today act': Act.by(
              0,
              startWhen: DateAndTime.from(startOfToday),
              endWhen: DateAndTime.from(startOfToday),
            ),
          };

          final nextSaturday = DateTime(
              startOfToday.year, startOfToday.month, startOfToday.day + 7);
          final dayAfterTomorrow = DateTime(
              startOfToday.year, startOfToday.month, startOfToday.day + 2);
          final tomorrow = DateTime(
              startOfToday.year, startOfToday.month, startOfToday.day + 1);
          final todayWithTime = DateTime(
              startOfToday.year, startOfToday.month, startOfToday.day, 1, 2);
          final tomorrowWithTime = DateTime(startOfToday.year,
              startOfToday.month, startOfToday.day + 1, 1, 2);
          final nextSaturdayWithTime = DateTime(startOfToday.year,
              startOfToday.month, startOfToday.day + 7, 1, 2);
          final dayAfterTomorrowWithTime = DateTime(startOfToday.year,
              startOfToday.month, startOfToday.day + 2, 1, 2);

          final expectedList = [
            // null
            null,
            null,
            null,
            null,

            startOfToday,
            startOfToday,
            startOfToday,
            nextSaturday,

            startOfToday,
            startOfToday,
            tomorrow,
            dayAfterTomorrow,

            startOfToday,
            startOfToday,
            nextSaturday,
            nextSaturday,

            // repeat at 01:02
            todayWithTime,
            todayWithTime,
            todayWithTime,
            tomorrowWithTime,

            todayWithTime,
            todayWithTime,
            todayWithTime,
            nextSaturdayWithTime,

            todayWithTime,
            todayWithTime,
            tomorrowWithTime,
            dayAfterTomorrowWithTime,

            todayWithTime,
            todayWithTime,
            nextSaturdayWithTime,
            nextSaturdayWithTime,
          ];

          for (final a in memRepeatNotifications) {
            for (final b in memRepeatByNDayNotifications) {
              for (final c in memRepeatByDayOfWeekNotifications) {
                for (final act in acts.entries) {
                  test(
                      ': ${a?.message ?? "null"}'
                      ', ${b?.message ?? "null"}'
                      ', ${c?.message ?? "null"}'
                      ', ${act.key}'
                      '.', () {
                    final result = MemNotification.nextNotifyAt(
                        [a, b, c].whereType<MemNotification>(),
                        startOfToday,
                        act.value);

                    expect(result, equals(expectedList.removeAt(0)));
                  });
                }
              }
            }
          }
        });

        group('skipped act is not schedule anchor', () {
          final anchorStart = DateAndTime.from(startOfToday).subtract(
            const Duration(days: 1),
          );
          final anchorEnd = DateAndTime.from(startOfToday);

          Act skippedAct() => Act.by(
                0,
                startWhen: anchorStart,
                endWhen: anchorEnd,
                completionKind: ActKind.skipped,
              );

          Act finishedAct() => Act.by(
                0,
                startWhen: anchorStart,
                endWhen: anchorEnd,
                completionKind: ActKind.finished,
              );

          DateTime? nextNotifyAt(
            Iterable<MemNotification> notifications, {
            required Act? latestAct,
            Act? scheduleAnchorAct,
          }) =>
              MemNotification.nextNotifyAt(
                notifications,
                startOfToday,
                scheduleAnchorForNotifications(
                  latestAct: latestAct,
                  scheduleAnchorAct: scheduleAnchorAct,
                ),
              );

          void expectNextNotifyAt(
            Iterable<MemNotification> notifications, {
            required Act? latestAct,
            Act? scheduleAnchorAct,
            required DateTime? expected,
          }) {
            expect(
              nextNotifyAt(
                notifications,
                latestAct: latestAct,
                scheduleAnchorAct: scheduleAnchorAct,
              ),
              expected,
            );
          }

          void expectSameNextNotifyAt(
            Iterable<MemNotification> notifications, {
            required Act? latestActA,
            Act? scheduleAnchorActA,
            required Act? latestActB,
            Act? scheduleAnchorActB,
          }) {
            expect(
              nextNotifyAt(
                notifications,
                latestAct: latestActA,
                scheduleAnchorAct: scheduleAnchorActA,
              ),
              nextNotifyAt(
                notifications,
                latestAct: latestActB,
                scheduleAnchorAct: scheduleAnchorActB,
              ),
            );
          }

          test('repeatByNDay ignores skipped act and uses startOfToday', () {
            final notifications = [
              MemNotification.by(
                0,
                MemNotificationType.repeatByNDay,
                2,
                'repeat by 2 day',
              ),
            ];

            expectNextNotifyAt(
              notifications,
              latestAct: skippedAct(),
              scheduleAnchorAct: null,
              expected: startOfToday,
            );
            expectNextNotifyAt(
              notifications,
              latestAct: skippedAct(),
              scheduleAnchorAct: finishedAct(),
              expected: startOfToday.add(const Duration(days: 1)),
            );
            expectNextNotifyAt(
              notifications,
              latestAct: finishedAct(),
              scheduleAnchorAct: null,
              expected: startOfToday.add(const Duration(days: 1)),
            );
          });

          test('repeat at fixed time matches finished when act is skipped', () {
            final notifications = [
              MemNotification.by(
                0,
                MemNotificationType.repeat,
                3600 + 120,
                'repeat at 01:02',
              ),
            ];
            final expected = DateTime(
              startOfToday.year,
              startOfToday.month,
              startOfToday.day,
              1,
              2,
            );

            expectNextNotifyAt(
              notifications,
              latestAct: skippedAct(),
              scheduleAnchorAct: null,
              expected: expected,
            );
            expectNextNotifyAt(
              notifications,
              latestAct: finishedAct(),
              scheduleAnchorAct: null,
              expected: expected,
            );
          });

          test('disabled notifications are ignored', () {
            expect(
              MemNotification.nextNotifyAt(
                [
                  MemNotification.by(
                    0,
                    MemNotificationType.repeat,
                    null,
                    null,
                  ),
                  MemNotification.by(
                    0,
                    MemNotificationType.repeatByNDay,
                    null,
                    null,
                  ),
                ],
                startOfToday,
                null,
              ),
              isNull,
            );
          });

          test('disabled notifications do not move list time after a skip', () {
            final periodStart = DateAndTime.from(startOfToday);
            final mem = Mem(
              2,
              'name',
              null,
              DateAndTimePeriod(start: periodStart),
              latestAct: Act.by(
                2,
                startWhen: periodStart.subtract(const Duration(days: 1)),
                endWhen: periodStart,
                completionKind: ActKind.skipped,
              ),
            );
            final disabled = [
              MemNotification.by(
                2,
                MemNotificationType.repeat,
                null,
                null,
              ),
              MemNotification.by(
                2,
                MemNotificationType.repeatByNDay,
                null,
                null,
              ),
            ];

            expect(
              mem.dueAt(startOfToday, disabled)?.at,
              mem.dueAt(startOfToday, const [])?.at,
            );
          });

          test('repeatByDayOfWeek matches finished when act is skipped', () {
            expectSameNextNotifyAt(
              [
                MemNotification.by(
                  0,
                  MemNotificationType.repeatByDayOfWeek,
                  6,
                  'repeat on Sat',
                ),
              ],
              latestActA: skippedAct(),
              scheduleAnchorActA: null,
              latestActB: finishedAct(),
              scheduleAnchorActB: null,
            );
          });
        });

        group('day span from a one-count day rate', () {
          // 日。2日に1回は、今の repeatByNDay.time と同じく基準の2日後
          const twoDays = 2;
          // 日。2日と5日が両方あるときは長い方で送る
          const fiveDays = 5;

          Act todayAct() => Act.by(
                0,
                startWhen: DateAndTime.from(startOfToday),
                endWhen: DateAndTime.from(startOfToday),
              );

          Rate oncePerDays(int days) => Rate(
                type: TargetType.equalTo,
                periodUnitCount: days,
                unit: TargetUnit.count,
                amount: 1,
                periodUnit: PeriodUnit.day,
              );

          test('uses n when the repeatByNDay row is gone', () {
            expect(
              MemNotification.nextNotifyAt(
                const [],
                startOfToday,
                todayAct(),
                rates: [oncePerDays(twoDays)],
              ),
              startOfToday.add(const Duration(days: twoDays)),
            );
            expect(
              MemNotification.nextNotifyAt(
                const [],
                startOfToday,
                null,
                rates: [oncePerDays(twoDays)],
              ),
              startOfToday,
            );
          });

          test('uses the largest n when several one-count day rates exist', () {
            expect(
              MemNotification.nextNotifyAt(
                const [],
                startOfToday,
                todayAct(),
                rates: [oncePerDays(twoDays), oncePerDays(fiveDays)],
              ),
              startOfToday.add(const Duration(days: fiveDays)),
            );
          });

          test('keeps a longer repeatByNDay than a one-day rate', () {
            expect(
              MemNotification.nextNotifyAt(
                [
                  MemNotification.by(
                    0,
                    MemNotificationType.repeatByNDay,
                    fiveDays,
                    'repeat by 5 day',
                  ),
                ],
                startOfToday,
                todayAct(),
                rates: [oncePerDays(1)],
              ),
              startOfToday.add(const Duration(days: fiveDays)),
            );
          });
        });

        group('missed condition day stays on each calculated day', () {
          // 日。2日ごと。条件日は基準にこの日数を一度足した日
          const everyTwoDays = 2;
          // 日。基準が3日前なら、条件日は昨日
          const threeDaysAgo = 3;
          // 日。基準が昨日なら、条件日は明日
          const yesterday = 1;

          final everyTwoDaysNotification = [
            MemNotification.by(
              0,
              MemNotificationType.repeatByNDay,
              everyTwoDays,
              'repeat by 2 day',
            ),
          ];

          Act finishedDaysBefore(int days) {
            final at = DateAndTime.from(startOfToday).subtract(
              Duration(days: days),
            );
            return Act.by(0, startWhen: at, endWhen: at);
          }

          test(
            'shows each calculated day after the every-two-days condition has passed',
            () {
              final missedAnchor = finishedDaysBefore(threeDaysAgo);
              final anchorDay = missedAnchor.period!.start!.dateTime;
              // 間隔をもう一度足した次の周期。条件日は一度だけ
              final nextCycle = DateTime(
                anchorDay.year,
                anchorDay.month,
                anchorDay.day + everyTwoDays + everyTwoDays,
              );
              final onMissedDay = MemNotification.nextNotifyAt(
                everyTwoDaysNotification,
                startOfToday,
                missedAnchor,
              );

              expect(onMissedDay, startOfToday);
              expect(onMissedDay, isNot(nextCycle));

              // 日。基準の act を変えないまま、計算の起点を一日進める
              const nextCalculatedDay = 1;
              final nextDay = startOfToday.add(
                const Duration(days: nextCalculatedDay),
              );
              expect(
                MemNotification.nextNotifyAt(
                  everyTwoDaysNotification,
                  nextDay,
                  missedAnchor,
                ),
                nextDay,
              );

              final recentAnchor = finishedDaysBefore(yesterday);
              final recentDay = recentAnchor.period!.start!.dateTime;
              expect(
                MemNotification.nextNotifyAt(
                  everyTwoDaysNotification,
                  startOfToday,
                  recentAnchor,
                ),
                DateTime(
                  recentDay.year,
                  recentDay.month,
                  recentDay.day + everyTwoDays,
                ),
              );
            },
          );
        });
      });
    });
