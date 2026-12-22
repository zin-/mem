import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/overdue_mems.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;
}

void main() {
  final now = DateTime.now();
  final createdAt = DateTime(2024, 6, 1);
  // 日。昨日の期限は実行時の now より前なので、時刻の前後だけで並びを見られる
  final overdueDay = DateTime(now.year, now.month, now.day - 1);
  final startOfToday = DateTime(
    overdueDay.year,
    overdueDay.month,
    overdueDay.day,
    9,
  );
  // 日。明日の期限は実行時の now より後なので、期限切れから外れる
  final upcomingDay = DateTime(now.year, now.month, now.day + 1);
  // 分。開始後 Reminder の経過。繰り返しではないので期限は付かない
  const reminderMinutes = 15;

  DateTime overdueAt(int hour, [int minute = 0]) => DateTime(
        overdueDay.year,
        overdueDay.month,
        overdueDay.day,
        hour,
        minute,
      );

  DateAndTime stamp(DateTime value) => DateAndTime(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
      );

  MemEntity held(MemEntity mem) => mem.withDueAt(startOfToday);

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

  List<int> ids(Iterable<MemEntity> mems) {
    final container = ProviderContainer(
      overrides: [
        loadMemListProvider.overrideWith((ref) async {}),
        memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
      ],
    );
    try {
      return container
          .read(overdueMemsProvider(DateAndTime.from(now, timeOfDay: now)))
          .map((mem) => mem.id)
          .toList();
    } finally {
      container.dispose();
    }
  }

  group('OverdueMems', () {
    test('returns every dueAt before now in ascending order', () {
      expect(
        ids([
          at(1, overdueAt(10)),
          at(4, overdueAt(11, 30)),
          at(3, overdueAt(9, 30)),
          at(5, overdueAt(9)),
          at(6, overdueAt(11)),
        ]),
        [5, 3, 1, 6, 4],
      );
    });

    test('drops dueAt after now', () {
      expect(
        ids([
          at(1, overdueAt(11)),
          at(
              2,
              DateTime(
                  upcomingDay.year, upcomingDay.month, upcomingDay.day, 13)),
        ]),
        [1],
      );
    });

    test('drops mems whose dueAt is null', () {
      expect(
        ids([
          plain(1),
          plain(2).updatedWith(
            reminders: () => [
              Reminder.of(
                kind: ReminderKind.afterActStarted,
                elapsed: const Duration(minutes: reminderMinutes),
              )!,
            ],
          ),
          at(3, overdueAt(11)),
        ]),
        [3],
      );
    });

    test('drops archived and done mems', () {
      expect(
        ids([
          at(1, overdueAt(8), archivedAt: DateTime(2024, 6, 2)),
          at(2, overdueAt(9), doneAt: DateTime(2024, 6, 3)),
          at(3, overdueAt(10)),
        ]),
        [3],
      );
    });

    test('uses the held due time', () {
      // 時。期間は now より後。載っている期限は now より前なので、期限切れに残る
      const heldHour = 8;
      const periodHour = 15;
      final mem = at(
        1,
        DateTime(
          upcomingDay.year,
          upcomingDay.month,
          upcomingDay.day,
          periodHour,
        ),
      ).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(overdueAt(heldHour)),
        ),
      );

      expect(ids([mem]), [1]);
    });

    test('orders the same dueAt by ascending id', () {
      final when = overdueAt(8);

      expect(ids([at(5, when), at(2, when)]), [2, 5]);
    });

    test(
      'includes a count target whose interval is before now and drops it once the day is reached',
      () {
        // 時間。終了 09:30 の2時間後が 11:30。昨日なので実行時の now より前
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
        final endedAt = DateTime(
          overdueDay.year,
          overdueDay.month,
          overdueDay.day,
          9,
          30,
        );
        final startedAt = DateTime(
          overdueDay.year,
          overdueDay.month,
          overdueDay.day,
          9,
        );
        final latestAct = Act.by(
          1,
          startWhen: stamp(startedAt),
          endWhen: stamp(endedAt),
        );
        final reachedStartOfToday = DateTime(now.year, now.month, now.day, 9);
        final reachedActs = [
          for (var i = 0; i < dailyTarget; i++)
            Act.by(
              1,
              startWhen: stamp(
                DateTime(now.year, now.month, now.day, 9, i),
              ),
              endWhen: stamp(
                DateTime(now.year, now.month, now.day, 9, 30),
              ),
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
        );

        expect(
          ids([
            dailyCountMem.withDueAt(
              startOfToday,
              acts: [latestAct],
            ),
          ]),
          [1],
        );
        expect(
          ids([
            dailyCountMem.withDueAt(
              reachedStartOfToday,
              acts: reachedActs,
            ),
          ]),
          isEmpty,
        );
      },
    );

    test('drops mems whose latestAct is active or paused', () {
      final startedAt = stamp(overdueAt(8));
      final finishedEnd = stamp(overdueAt(9));

      expect(
        ids([
          at(
            1,
            overdueAt(7),
            latestAct: ActiveAct(1, startedAt),
          ),
          at(
            2,
            overdueAt(8),
            latestAct: PausedAct(2, overdueAt(8)),
          ),
          at(
            4,
            overdueAt(9),
            latestAct: FinishedAct(4, startedAt, finishedEnd),
          ),
          at(3, overdueAt(10)),
        ]),
        [4, 3],
      );
    });
  });
}
