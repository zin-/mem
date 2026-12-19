import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/overdue_mems.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';
import '../list/helpers.dart';

void main() {
  final startOfToday = DateTime(2024, 10, 12, 9);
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
    Act? latestAct,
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
          latestAct: latestAct,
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
      overdueMems(
        mems,
        now: now,
        excludeMemIds: excludeMemIds,
      ).map((mem) => mem.id).toList();

  group('overdueMems', () {
    test('returns every dueAt before now in ascending order', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 10)),
          at(4, DateTime(2024, 10, 12, 11, 30)),
          at(3, DateTime(2024, 10, 12, 9, 30)),
          at(5, DateTime(2024, 10, 12, 9)),
          at(6, DateTime(2024, 10, 12, 11)),
        ]),
        [5, 3, 1, 6, 4],
      );
    });

    test('drops dueAt after now and dueAt equal to now', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 11)),
          at(2, now),
          at(3, DateTime(2024, 10, 12, 13)),
        ]),
        [1],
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
          at(3, DateTime(2024, 10, 12, 11)),
        ]),
        [3],
      );
    });

    test('drops archived and done mems', () {
      expect(
        ids([
          at(1, DateTime(2024, 10, 12, 8), archivedAt: DateTime(2024, 6, 2)),
          at(2, DateTime(2024, 10, 12, 9), doneAt: DateTime(2024, 6, 3)),
          at(3, DateTime(2024, 10, 12, 10)),
        ]),
        [3],
      );
    });

    test('uses the held due time', () {
      // 時。期間は now より後。載っている期限は now より前なので、期限切れに残る
      const heldHour = 8;
      const periodHour = 15;
      final mem = at(1, DateTime(2024, 10, 12, periodHour)).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, heldHour)),
        ),
      );

      expect(ids([mem]), [1]);
    });

    test('orders the same dueAt by ascending id', () {
      final when = DateTime(2024, 10, 12, 8);

      expect(ids([at(5, when), at(2, when)]), [2, 5]);
    });

    test(
      'includes a count target whose interval is before now and drops it once the day is reached',
      () {
        // 時間。終了 09:30 の2時間後が 11:30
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
          endWhen: DateAndTime(2024, 10, 12, 9, 30),
        );
        final reachedActs = [
          for (var i = 0; i < dailyTarget; i++)
            Act.by(
              1,
              startWhen: DateAndTime(2024, 10, 12, 9, i),
              endWhen: DateAndTime(2024, 10, 12, 9, 30),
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

        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: [latestAct],
            ),
          ]),
          // end 09:30 + 2h → 11:30, before now
          [1],
        );
        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: reachedActs,
            ),
          ]),
          // reached → schedule anchor pushes to tomorrow 09:00
          isEmpty,
        );
      },
    );

    test('drops act search ids and keeps the rest', () {
      final startedAt = DateAndTime(2024, 10, 12, 8);
      final finishedEnd = DateAndTime(2024, 10, 12, 9);
      final acts = [
        ActiveAct(1, startedAt),
        PausedAct(2, DateTime(2024, 10, 12, 8)),
        FinishedAct(4, startedAt, finishedEnd),
      ];
      final excludeMemIds = {
        for (final act in acts)
          if (act.isActiveOrPaused) act.memId,
      };

      expect(
        ids(
          [
            at(
              1,
              DateTime(2024, 10, 12, 7),
              latestAct: FinishedAct(1, startedAt, finishedEnd),
            ),
            at(2, DateTime(2024, 10, 12, 8)),
            at(4, DateTime(2024, 10, 12, 9)),
            at(3, DateTime(2024, 10, 12, 10)),
          ],
          excludeMemIds,
        ),
        [4, 3],
      );
    });

    test(
      'keeps a mem whose latestAct is active or paused when the act search omits it',
      () {
        expect(
          ids([
            at(
              1,
              DateTime(2024, 10, 12, 8),
              latestAct: ActiveAct(1, DateAndTime(2024, 10, 12, 8)),
            ),
            at(
              2,
              DateTime(2024, 10, 12, 9),
              latestAct: PausedAct(2, DateTime(2024, 10, 12, 9)),
            ),
          ]),
          [1, 2],
        );
      },
    );
  });
}
