import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/framework/lazy.dart';

import '../../../entity_factories.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;
}

void main() {
  final createdAt = DateTime(2024, 6, 1);
  // 時。一日の開始。withDueAt が期限を載せる基準
  final startOfToday = DateTime(2024, 10, 12, 9);
  // 分。開始後 Reminder の経過。繰り返しではないので期限は付かない
  const reminderMinutes = 15;

  MemEntity held(MemEntity mem) => mem.withDueAt(startOfToday);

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

  List<int> ids(Iterable<MemEntity> mems) {
    final container = ProviderContainer(
      overrides: [
        loadMemListProvider.overrideWith((ref) async {}),
        memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
      ],
    );
    try {
      return container.read(memsByDueAtProvider).map((mem) => mem.id).toList();
    } finally {
      container.dispose();
    }
  }

  group('MemsByDueAt', () {
    test('returns every dueAt in ascending order', () {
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
      // 時。期間は 8 時。載っている期限は 15 時なので、12 時の Mem より後になる
      const heldHour = 15;
      const periodHour = 8;
      const otherHour = 12;
      final mem = at(1, DateTime(2024, 10, 12, periodHour)).updatedWith(
        dueAt: () => Lazy.of(
          MemDueAt.from(DateTime(2024, 10, 12, heldHour)),
        ),
      );

      expect(
        ids([mem, at(2, DateTime(2024, 10, 12, otherHour))]),
        [2, 1],
      );
    });

    test('orders the same dueAt by ascending id', () {
      final when = DateTime(2024, 10, 12, 8);

      expect(ids([at(5, when), at(2, when)]), [2, 5]);
    });
  });
}
