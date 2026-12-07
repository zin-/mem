import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';

void main() {
  final createdAt = DateTime(2024, 6, 1);

  MemEntity mem(
    int id, {
    Act? latestAct,
    DateTime? doneAt,
    DateTime? archivedAt,
  }) =>
      savedMem(
        id: id,
        name: 'Mem $id',
        createdAt: createdAt,
        updatedAt: createdAt,
        latestAct: latestAct,
        doneAt: doneAt,
        archivedAt: archivedAt,
      );

  ActiveMems? selected(Iterable<MemEntity> mems) =>
      ActiveMems.of(mems);

  List<int> ids(Iterable<MemEntity> mems) => mems.map((mem) => mem.id).toList();

  group('ActiveMems', () {
    test('puts active mems in active and paused mems in paused', () {
      final result = selected([
        mem(1, latestAct: ActiveAct(1, DateAndTime(2024, 10, 12, 8))),
        mem(2, latestAct: PausedAct(2, DateTime(2024, 10, 12, 9))),
        mem(
          3,
          latestAct: FinishedAct(
            3,
            DateAndTime(2024, 10, 12, 7),
            DateAndTime(2024, 10, 12, 8),
          ),
        ),
        mem(4),
      ]);

      expect(ids(result!.active), [1]);
      expect(ids(result.paused), [2]);
    });

    test('keeps one side when the other side is empty', () {
      final result = selected([
        mem(1, latestAct: ActiveAct(1, DateAndTime(2024, 10, 12, 8))),
      ]);

      expect(ids(result!.active), [1]);
      expect(result.paused, isEmpty);
    });

    test('includes archived and done mems', () {
      final result = selected([
        mem(
          1,
          latestAct: ActiveAct(1, DateAndTime(2024, 10, 12, 8)),
          archivedAt: DateTime(2024, 6, 2),
        ),
        mem(
          2,
          latestAct: PausedAct(2, DateTime(2024, 10, 12, 9)),
          doneAt: DateTime(2024, 6, 3),
        ),
      ]);

      expect(ids(result!.active), [1]);
      expect(ids(result.paused), [2]);
    });

    test('orders active by start and paused by pausedAt, newest first', () {
      final result = selected([
        mem(1, latestAct: ActiveAct(1, DateAndTime(2024, 10, 12, 8))),
        mem(2, latestAct: ActiveAct(2, DateAndTime(2024, 10, 12, 11))),
        mem(3, latestAct: ActiveAct(3, DateAndTime(2024, 10, 12, 7))),
        mem(4, latestAct: PausedAct(4, DateTime(2024, 10, 12, 10))),
        mem(5, latestAct: PausedAct(5, DateTime(2024, 10, 12, 6))),
        mem(6, latestAct: PausedAct(6, DateTime(2024, 10, 12, 12))),
      ]);

      expect(ids(result!.active), [2, 1, 3]);
      expect(ids(result.paused), [6, 4, 5]);
    });

    test('orders the same time by ascending id', () {
      final start = DateAndTime(2024, 10, 12, 8);
      final pausedAt = DateTime(2024, 10, 12, 9);

      final result = selected([
        mem(5, latestAct: ActiveAct(5, start)),
        mem(2, latestAct: ActiveAct(2, start)),
        mem(6, latestAct: PausedAct(6, pausedAt)),
        mem(3, latestAct: PausedAct(3, pausedAt)),
      ]);

      expect(ids(result!.active), [2, 5]);
      expect(ids(result.paused), [3, 6]);
    });

    test('returns null when neither side has a mem', () {
      expect(selected(const []), isNull);
      expect(
        selected([
          mem(1),
          mem(
            2,
            latestAct: FinishedAct(
              2,
              DateAndTime(2024, 10, 12, 7),
              DateAndTime(2024, 10, 12, 8),
            ),
          ),
        ]),
        isNull,
      );
    });
  });
}
