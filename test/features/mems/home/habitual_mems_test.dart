import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

import '../../../entity_factories.dart';

void main() {
  final now = DateTime(2026, 11, 13, 14, 30);
  // 時間。Settings の初期値。14:30 の窓は 13:30 から 15:30
  const defaultTimeRadius = Duration(hours: 1);
  final createdAt = DateTime(2026, 6, 1);

  final friday = DateTime(2026, 11, 13, 14);
  final thursday = DateTime(2026, 11, 12, 14);
  final wednesday = DateTime(2026, 11, 11, 14);

  Act spanning(int memId, DateTime at, Duration length) {
    final end = at.add(length);
    DateAndTime time(DateTime value) => DateAndTime(
          value.year,
          value.month,
          value.day,
          value.hour,
          value.minute,
          value.second,
          value.millisecond,
          value.microsecond,
        );
    return Act.by(memId, startWhen: time(at), endWhen: time(end));
  }

  Act started(int memId, DateTime at) =>
      spanning(memId, at, const Duration(minutes: 30));

  MemEntity mem(
    int id, {
    DateTime? doneAt,
    DateTime? archivedAt,
    Act? latestAct,
  }) =>
      savedMem(
        id: id,
        name: 'Mem $id',
        createdAt: createdAt,
        updatedAt: createdAt,
        doneAt: doneAt,
        archivedAt: archivedAt,
        latestAct: latestAct,
      );

  List<int> ids(
    Iterable<Act> acts,
    Iterable<MemEntity> mems, {
    DateTime? at,
    Duration timeRadius = defaultTimeRadius,
    Set<int> excludeMemIds = const {},
  }) =>
      HabitualMems.of(
        acts,
        mems,
        now: at ?? now,
        timeRadius: timeRadius,
        excludeMemIds: excludeMemIds,
      ).mems.map((habitualMem) => habitualMem.mem.id).toList();

  group('HabitualMems', () {
    test('includes a mem with one act in the window', () {
      expect(
        ids([started(1, friday)], [mem(1)]),
        [1],
      );
    });

    test('keeps same-weekday and total amounts on the mem', () {
      final habitualMem = HabitualMems.of(
        [
          spanning(1, friday, const Duration(hours: 1)),
          spanning(1, thursday, const Duration(minutes: 30)),
        ],
        [mem(1)],
        now: now,
        timeRadius: defaultTimeRadius,
      ).mems.single;

      expect(habitualMem.mem.id, 1);
      expect(habitualMem.rank.sameWeekdayTime, const Duration(hours: 1));
      expect(habitualMem.rank.sameWeekdayCount, 1);
      expect(
        habitualMem.rank.totalTime,
        const Duration(hours: 1, minutes: 30),
      );
      expect(habitualMem.rank.totalCount, 2);
    });

    test('drops act search ids before ranking and keeps the rest', () {
      final startedAt = DateAndTime(2026, 11, 13, 14);
      final search = [
        ActiveAct(1, startedAt),
        PausedAct(2, DateTime(2026, 11, 13, 14)),
        FinishedAct(4, startedAt, DateAndTime(2026, 11, 13, 15)),
      ];
      final excludeMemIds = {
        for (final act in search)
          if (act.isActiveOrPaused) act.memId,
      };

      expect(
        ids(
          [
            // 除外対象の方が長い。残る並びは落としたあとの時間順
            spanning(1, friday, const Duration(hours: 2)),
            spanning(2, friday, const Duration(hours: 1)),
            spanning(3, friday, const Duration(minutes: 45)),
            spanning(4, friday, const Duration(minutes: 30)),
            spanning(5, friday, const Duration(minutes: 20)),
          ],
          [
            mem(1, archivedAt: DateTime(2026, 6, 2)),
            mem(2, doneAt: DateTime(2026, 6, 3)),
            mem(3),
            mem(4),
            mem(5, latestAct: ActiveAct(5, startedAt)),
          ],
          excludeMemIds: excludeMemIds,
        ),
        [3, 4, 5],
      );
    });

    test('includes archived and done mems', () {
      expect(
        ids(
          [
            started(1, friday),
            started(2, friday),
            started(3, friday),
          ],
          [
            mem(1, archivedAt: DateTime(2026, 6, 2)),
            mem(2, doneAt: DateTime(2026, 6, 3)),
            mem(3),
          ],
        ),
        [1, 2, 3],
      );
    });

    test(
        'places longer same-weekday time above a longer total on another weekday',
        () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(hours: 1)),
            spanning(2, thursday, const Duration(hours: 3)),
          ],
          [mem(2), mem(1)],
        ),
        [1, 2],
      );
    });

    test(
        'places the higher same-weekday count first when same-weekday time is within half',
        () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 100)),
            spanning(2, friday, const Duration(minutes: 30)),
            spanning(2, friday, const Duration(minutes: 30)),
            spanning(2, friday, const Duration(minutes: 30)),
          ],
          [mem(1), mem(2)],
        ),
        [2, 1],
      );
    });

    test(
        'places longer total time first when same-weekday metrics are within half',
        () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 60)),
            spanning(2, friday, const Duration(minutes: 40)),
            spanning(2, thursday, const Duration(hours: 2)),
          ],
          [mem(1), mem(2)],
        ),
        [2, 1],
      );
    });

    test('places the higher total count first when time is within half', () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 60)),
            spanning(2, friday, const Duration(minutes: 40)),
            spanning(2, thursday, const Duration(minutes: 5)),
            spanning(2, wednesday, const Duration(minutes: 5)),
          ],
          [mem(1), mem(2)],
        ),
        [2, 1],
      );
    });

    // 90分と45分の差はちょうど半分なので、同じ曜日の件数で決まる
    test('continues to the next metric when the difference is exactly half',
        () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 90)),
            spanning(2, friday, const Duration(minutes: 15)),
            spanning(2, friday, const Duration(minutes: 15)),
            spanning(2, friday, const Duration(minutes: 15)),
          ],
          [mem(1), mem(2)],
        ),
        [2, 1],
      );
    });

    // 100分と49分の差は半分を超えるので、同じ曜日の時間で決まる
    test('decides by that metric when the difference is more than half', () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 100)),
            spanning(2, friday, const Duration(minutes: 17)),
            spanning(2, friday, const Duration(minutes: 16)),
            spanning(2, friday, const Duration(minutes: 16)),
          ],
          [mem(2), mem(1)],
        ),
        [1, 2],
      );
    });

    test('places the lower id first when every metric is within half', () {
      expect(
        ids(
          [
            spanning(1, friday, const Duration(minutes: 20)),
            spanning(1, friday, const Duration(minutes: 20)),
            spanning(4, friday, const Duration(minutes: 20)),
            spanning(4, friday, const Duration(minutes: 20)),
            spanning(4, friday, const Duration(minutes: 20)),
            spanning(4, thursday, const Duration(minutes: 10)),
          ],
          [mem(4), mem(1)],
        ),
        [1, 4],
      );
    });

    test(
        'includes an act outside the one hour window when the time radius is wider',
        () {
      // 16:00 開始。1 時間の窓は 15:30 までで届かず、2 時間の窓は 16:30 までで重なる
      const widerTimeRadius = Duration(hours: 2);
      final startsAt16 = spanning(
        1,
        DateTime(2026, 11, 13, 16),
        const Duration(hours: 1),
      );

      expect(
        ids([startsAt16], [mem(1)]),
        isEmpty,
      );
      expect(
        ids([startsAt16], [mem(1)], timeRadius: widerTimeRadius),
        [1],
      );
    });

    test(
        'counts an act that ends inside the window and omits one that misses it',
        () {
      expect(
        ids(
          [
            spanning(1, DateTime(2026, 11, 13, 12), const Duration(hours: 2)),
            spanning(2, DateTime(2026, 11, 13, 10), const Duration(hours: 1)),
            spanning(3, DateTime(2026, 11, 13, 16), const Duration(hours: 1)),
          ],
          [mem(3), mem(2), mem(1), mem(4)],
        ),
        [1],
      );
    });

    test(
        'includes an act of 24 hours and omits a shorter act that misses the window',
        () {
      expect(
        ids(
          [
            spanning(
              1,
              DateTime(2026, 11, 12, 16),
              const Duration(hours: 24),
            ),
            spanning(
              2,
              DateTime(2026, 11, 12, 16),
              const Duration(hours: 20),
            ),
          ],
          [mem(2), mem(1)],
        ),
        [1],
      );
    });

    test('includes a morning act when now is late the same day', () {
      expect(
        ids(
          [
            spanning(
              1,
              DateTime(2026, 11, 13, 0, 10),
              const Duration(minutes: 10),
            ),
          ],
          [mem(1)],
          at: DateTime(2026, 11, 13, 23, 30),
        ),
        [1],
      );
    });

    test(
        'places a Friday start first among acts that overlap a window across midnight',
        () {
      final at = DateTime(2026, 11, 13, 0, 30);
      expect(
        ids(
          [
            spanning(
              1,
              DateTime(2026, 11, 12, 23),
              const Duration(minutes: 75),
            ),
            spanning(2, DateTime(2026, 11, 12, 22), const Duration(hours: 1)),
            spanning(3, DateTime(2026, 11, 13, 1), const Duration(minutes: 20)),
            spanning(
              4,
              DateTime(2026, 11, 12, 23, 40),
              const Duration(minutes: 10),
            ),
          ],
          [mem(2), mem(3), mem(1), mem(4)],
          at: at,
        ),
        [3, 1, 4],
      );
    });
  });
}
