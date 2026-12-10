import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/home/overdue_mems.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';
import '../list/helpers.dart';

void main() {
  final startOfToday = DateTime(2024, 10, 12, 9);
  final now = DateTime(2024, 10, 12, 12);
  final createdAt = DateTime(2024, 6, 1);

  // 件。回数目標が無いので、期限は期間の開始のまま
  const noPeriodCount = 0;

  MemEntity held(MemEntity mem, {int periodCount = noPeriodCount}) {
    final ready = mem.repeatedNotifications == null
        ? mem.updatedWith(
            repeatedNotifications: () => const [],
          )
        : mem;
    return ready.withDueAt(startOfToday, periodCount: periodCount);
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
          at(1, DateTime(2024, 10, 12, 8)),
          at(4, DateTime(2024, 10, 12, 11)),
          at(3, DateTime(2024, 10, 12, 7)),
          at(5, DateTime(2024, 10, 12, 6)),
          at(6, DateTime(2024, 10, 12, 10)),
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
              savedAfterActStartedNotification(id: 1, memId: 2).toEntityV2(),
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
        const intervalSeconds = 2 * 60 * 60;
        const dailyTarget = 4;
        const belowDailyTarget = 1;
        final dailyCountTarget = Target(
          memId: 1,
          targetType: TargetType.equalTo,
          targetUnit: TargetUnit.count,
          value: dailyTarget,
          period: Period.aDay,
          secondsAfterLastAct: intervalSeconds,
        );
        final latestAct = Act.by(
          1,
          startWhen: DateAndTime(2024, 10, 12, 9),
          endWhen: DateAndTime(2024, 10, 12, 9, 30),
        );
        final dailyCountMem = savedMem(
          id: 1,
          name: 'Mem 1',
          createdAt: createdAt,
          updatedAt: createdAt,
          target: dailyCountTarget,
          latestAct: latestAct,
        ).updatedWith(
          repeatedNotifications: () => [
            savedRepeatAtHourNotification(id: 1, memId: 1, hour: 9)
                .toEntityV2(),
          ],
        );

        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              periodCount: belowDailyTarget,
            ),
          ]),
          // end 09:30 + 2h → 11:30, before now
          [1],
        );
        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              periodCount: dailyTarget,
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
            at(4, DateTime(2024, 10, 12, 5)),
            at(3, DateTime(2024, 10, 12, 6)),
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
