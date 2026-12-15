import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';

void main() {
  final createdAt = DateTime(2024, 6, 1);
  // 並びのテスト以外では時刻の前後は見ない。開始と一時停止を別にする
  final startedAt = DateAndTime(2024, 10, 12, 8);
  final pausedAt = DateTime(2024, 10, 12, 9);
  final finishedEnd = DateAndTime(2024, 10, 12, 10);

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

  ActiveMems? selected(Iterable<Act> acts, Iterable<MemEntity> mems) =>
      ActiveMems.of(acts, mems);

  List<int> ids(Iterable<MemEntity> mems) => mems.map((mem) => mem.id).toList();

  group('ActiveMems', () {
    test('puts active mems in active and paused mems in paused', () {
      final result = selected(
        [
          ActiveAct(1, startedAt),
          PausedAct(2, pausedAt),
          FinishedAct(3, startedAt, finishedEnd),
        ],
        [
          mem(1),
          mem(2),
          mem(3),
          mem(4),
        ],
      );

      expect(ids(result!.active), [1]);
      expect(ids(result.paused), [2]);
    });

    test('keeps one side when the other side is empty', () {
      final result = selected(
        [ActiveAct(1, startedAt)],
        [mem(1)],
      );

      expect(ids(result!.active), [1]);
      expect(result.paused, isEmpty);
    });

    test('includes an archived active mem and omits a done paused mem', () {
      final result = selected(
        [
          ActiveAct(1, startedAt),
          PausedAct(2, pausedAt),
        ],
        [
          mem(1, archivedAt: DateTime(2024, 6, 2)),
          mem(2, doneAt: DateTime(2024, 6, 3)),
        ],
      );

      expect(ids(result!.active), [1]);
      expect(result.paused, isEmpty);
    });

    test('orders active by start and paused by pausedAt, newest first', () {
      // 時。新しい順は 11、8、7
      final newestStart = DateAndTime(2024, 10, 12, 11);
      final middleStart = startedAt;
      final oldestStart = DateAndTime(2024, 10, 12, 7);
      // 時。新しい順は 12、10、6
      final newestPausedAt = DateTime(2024, 10, 12, 12);
      final middlePausedAt = DateTime(2024, 10, 12, 10);
      final oldestPausedAt = DateTime(2024, 10, 12, 6);

      final result = selected(
        [
          ActiveAct(1, middleStart),
          ActiveAct(2, newestStart),
          ActiveAct(3, oldestStart),
          PausedAct(4, middlePausedAt),
          PausedAct(5, oldestPausedAt),
          PausedAct(6, newestPausedAt),
        ],
        [
          mem(1),
          mem(2),
          mem(3),
          mem(4),
          mem(5),
          mem(6),
        ],
      );

      expect(ids(result!.active), [2, 1, 3]);
      expect(ids(result.paused), [6, 4, 5]);
    });

    test('orders the same time by ascending id', () {
      final result = selected(
        [
          ActiveAct(5, startedAt),
          ActiveAct(2, startedAt),
          PausedAct(6, pausedAt),
          PausedAct(3, pausedAt),
        ],
        [
          mem(5),
          mem(2),
          mem(6),
          mem(3),
        ],
      );

      expect(ids(result!.active), [2, 5]);
      expect(ids(result.paused), [3, 6]);
    });

    test('returns null when neither side has a mem', () {
      expect(selected(const [], const []), isNull);
      expect(
        selected(
          [FinishedAct(2, startedAt, finishedEnd)],
          [
            mem(1),
            mem(2),
          ],
        ),
        isNull,
      );
    });

    test('uses the passed act when latestAct is finished', () {
      final active = ActiveAct(1, startedAt);
      final result = selected(
        [active],
        [
          mem(
            1,
            latestAct: FinishedAct(1, startedAt, finishedEnd),
          ),
        ],
      );

      expect(ids(result!.active), [1]);
      expect(result.active.single.latestAct, same(active));
    });

    test('omits a mem whose latestAct is active when no act is passed', () {
      expect(
        selected(
          const [],
          [mem(1, latestAct: ActiveAct(1, startedAt))],
        ),
        isNull,
      );
    });

    test('drops an act whose mem is missing', () {
      expect(
        selected(
          [ActiveAct(9, startedAt)],
          [mem(1)],
        ),
        isNull,
      );
    });
  });
}
