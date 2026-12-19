import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/upcoming_mems.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';
import '../list/helpers.dart';

void main() {
  final startOfToday = DateTime(2024, 10, 12, 9);
  final startOfDay = TimeOfDay(
    hour: startOfToday.hour,
    minute: startOfToday.minute,
  );
  final now = DateTime(2024, 10, 12, 12);
  final createdAt = DateTime(2024, 6, 1);

  MemEntity held(MemEntity mem) {
    final ready = mem.repeatedNotifications == null
        ? mem.updatedWith(
            repeatedNotifications: () => const [],
          )
        : mem;
    return ready.withDueAt(startOfToday);
  }

  MemEntity at(
    int id,
    DateTime when, {
    DateTime? doneAt,
    DateTime? archivedAt,
  }) =>
      held(
        savedMem(
          id: id,
          name: 'Mem $id',
          createdAt: createdAt,
          updatedAt: createdAt,
          notifyOn: when,
          notifyAt: when,
          doneAt: doneAt,
          archivedAt: archivedAt,
        ),
      );

  MemEntity plain(int id) => savedMem(
        id: id,
        name: 'Mem $id',
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  List<int> ids(
    Iterable<MemEntity> mems, [
    Set<int> excludeMemIds = const {},
  ]) =>
      upcomingMems(
        mems,
        now: now,
        startOfDay: startOfDay,
        excludeMemIds: excludeMemIds,
      ).map((mem) => mem.id).toList();

  List<int> nextDayIds(Iterable<MemEntity> mems) => nextDayMems(
        mems,
        now: now,
        startOfDay: startOfDay,
      ).map((mem) => mem.id).toList();

  group('upcomingMems', () {
    test('returns the three soonest dueAt in ascending order', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 15)),
          held(
            plain(2).updatedWith(
              repeatedNotifications: () => [
                savedRepeatAtHourNotification(id: 1, memId: 2, hour: 13)
                    .toEntity(),
              ],
              routine: () => Routine.of(
                timeOfDay: const TimeOfDay(hour: 13, minute: 0),
              ),
            ),
          ),
          at(4, DateTime(2024, 10, 12, 16)),
          at(3, DateTime(2024, 10, 12, 14)),
        ]),
        [2, 3, 1],
      );
    });

    test('drops dueAt before now and keeps dueAt equal to now', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 11)),
          at(2, now),
          at(3, DateTime(2024, 10, 12, 13)),
        ]),
        [2, 3],
      );
    });

    test('drops mems whose dueAt is null', () {
      expect(
        ids([
          plain(1),
          plain(2).updatedWith(
            repeatedNotifications: () => [
              savedAfterActStartedNotification(id: 1, memId: 2).toEntity(),
            ],
          ),
          at(3, DateTime(2024, 10, 12, 13)),
        ]),
        [3],
      );
    });

    test('drops archived and done mems', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 13), archivedAt: DateTime(2024, 6, 2)),
          at(2, DateTime(2024, 10, 12, 14), doneAt: DateTime(2024, 6, 3)),
          at(3, DateTime(2024, 10, 12, 18)),
        ]),
        [3],
      );
    });

    test('uses the held due time', () {
      // 時。期間は now より前。載っている期限は now 以降なので、これからに残る
      const heldHour = 15;
      const periodHour = 8;
      final mem = at(1, DateTime(2024, 10, 12, periodHour)).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, heldHour)),
        ),
      );

      expect(ids([mem]), [1]);
    });

    test('orders the same dueAt by ascending id', () {
      final when = DateTime(2024, 10, 12, 15);

      expect(ids([at(5, when), at(2, when)]), [2, 5]);
    });

    test('returns fewer than three when fewer qualify', () {
      expect(
        ids([
          at(2, DateTime(2024, 10, 13, 10)),
          at(1, DateTime(2024, 10, 12, 18)),
        ]),
        [1],
      );
      expect(ids(const <MemEntity>[]), isEmpty);
    });

    test(
      'orders by dueAt that uses target and periodCount like the mem list',
      () {
        // 時間。終了 10:00 の2時間後が 12:00
        const twoHours = 2;
        const dailyTarget = 4;
        final fourADay = Rate(
          type: TargetType.equalTo,
          periodUnitCount: 1,
          unit: TargetUnit.count,
          amount: dailyTarget,
          periodUnit: PeriodUnit.day,
        );
        final everyTwoHours = Rate(
          type: TargetType.equalTo,
          periodUnitCount: twoHours,
          unit: TargetUnit.count,
          amount: 1,
          periodUnit: PeriodUnit.hour,
        );
        final latestAct = Act.by(
          1,
          startWhen: DateAndTime(2024, 10, 12, 9),
          endWhen: DateAndTime(2024, 10, 12, 10),
        );
        final reachedActs = [
          for (var i = 0; i < dailyTarget; i++)
            Act.by(
              1,
              startWhen: DateAndTime(2024, 10, 12, 9, i),
              endWhen: DateAndTime(2024, 10, 12, 10),
            ),
        ];
        final dailyCountMem = savedMem(
          id: 1,
          name: 'Mem 1',
          createdAt: createdAt,
          updatedAt: createdAt,
          latestAct: latestAct,
        ).updatedWith(
          rates: () => [fourADay, everyTwoHours],
          routine: () => Routine.of(
            timeOfDay: const TimeOfDay(hour: 9, minute: 0),
          ),
          repeatedNotifications: () => [
            savedRepeatAtHourNotification(id: 1, memId: 1, hour: 9).toEntity(),
          ],
        );
        final laterToday = at(2, DateTime(2024, 10, 12, 15));

        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: [latestAct],
            ),
            laterToday,
          ]),
          // below target → same-day interval (12:00) before laterToday (15:00)
          [1, 2],
        );
        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: reachedActs,
            ),
            laterToday,
          ]),
          // 回数を達成すると翌日 9 時。一日の開始ちょうどなので今日の section ではない
          [2],
        );
      },
    );

    test('drops act search ids then keeps the next three', () {
      final startedAt = DateAndTime(2024, 10, 12, 8);
      final acts = [
        ActiveAct(1, startedAt),
        FinishedAct(
          3,
          startedAt,
          DateAndTime(2024, 10, 12, 9),
        ),
      ];
      final excludeMemIds = {
        for (final act in acts)
          if (act.isActiveOrPaused) act.memId,
      };

      expect(
        ids(
          [
            at(1, DateTime(2024, 10, 12, 13)),
            at(2, DateTime(2024, 10, 12, 14)),
            at(3, DateTime(2024, 10, 12, 15)),
            at(4, DateTime(2024, 10, 12, 16)),
            at(5, DateTime(2024, 10, 12, 17)),
          ],
          excludeMemIds,
        ),
        [2, 3, 4],
      );
    });

    test('keeps the next calendar morning before start of day in today', () {
      // 時。一日の開始より前なので、翌日の暦日でも今日の section に残る
      const beforeStartHour = 8;
      final nextMorning = held(
        plain(1).updatedWith(
          repeatedNotifications: () => [
            savedRepeatAtHourNotification(
              id: 1,
              memId: 1,
              hour: beforeStartHour,
            ).toEntity(),
          ],
        ),
      ).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 13, beforeStartHour)),
        ),
      );

      expect(
        ids([
          nextMorning,
          at(2, DateTime(2024, 10, 13, 10)),
        ]),
        [1],
      );
    });
  });

  group('nextDayMems', () {
    test('is empty while today still has a mem', () {
      expect(
        nextDayIds([
          at(1, DateTime(2024, 10, 12, 18)),
          at(2, DateTime(2024, 10, 13, 10)),
          at(3, DateTime(2024, 10, 14, 9)),
        ]),
        isEmpty,
      );
    });

    test('returns the three soonest after today when today is empty', () {
      final mems = [
        at(1, DateTime(2024, 10, 12, 10)),
        at(6, DateTime(2024, 10, 13, 9)),
        at(2, DateTime(2024, 10, 13, 11)),
        at(4, DateTime(2024, 10, 13, 18)),
        at(3, DateTime(2024, 10, 14, 9)),
      ];

      expect(ids(mems), isEmpty);
      expect(nextDayIds(mems), [6, 2, 4]);
    });
  });
}
