import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  const clothesId = 1;
  const bottomsId = 2;
  const jeansId = 3;
  const topsId = 4;
  const skinnyId = 5;

  // 回。2の冪なので、どの部分集合の和も別の値になる
  const clothesCount = 1;
  const bottomsCount = 2;
  const jeansCount = 4;
  const topsCount = 8;
  const skinnyCount = 16;

  // 時間。回数と同じ2の冪。和が別の内訳と重ならない
  const clothesDuration = Duration(hours: 1);
  const bottomsDuration = Duration(hours: 2);
  const jeansDuration = Duration(hours: 4);
  const topsDuration = Duration(hours: 8);
  const skinnyDuration = Duration(hours: 16);

  ActCount count(int memId, int value) {
    final at = DateAndTime(2026, 1, 1, 0);
    return ActCount(
      memId: memId,
      acts: [
        for (var index = 0; index < value; index++) FinishedAct(memId, at, at),
      ],
    );
  }

  ActDuration duration(int memId, Duration value) {
    if (value == Duration.zero) {
      return ActDuration(memId: memId, acts: const <Act>[]);
    }
    final start = DateAndTime(2026, 1, 1, 0);
    final end = start.add(value);
    return ActDuration(
      memId: memId,
      acts: [
        FinishedAct(memId, start, DateAndTime.from(end, timeOfDay: end)),
      ],
    );
  }

  group('MemActBreakdown', () {
    test('own stays on the mem and each direct child sums its descendants', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [bottomsId, topsId],
          bottomsId: [jeansId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
          count(jeansId, jeansCount),
          count(topsId, topsCount),
        ],
        durations: [
          duration(clothesId, clothesDuration),
          duration(bottomsId, bottomsDuration),
          duration(jeansId, jeansDuration),
          duration(topsId, topsDuration),
        ],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.memId, clothesId);
      expect(breakdown.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.memId, clothesId);
      expect(breakdown.ownDuration.value, clothesDuration);
      expect(
        breakdown.children.map((child) => child.memId),
        [bottomsId, topsId],
      );
      expect(breakdown.children[0].count, bottomsCount + jeansCount);
      expect(
        breakdown.children[0].duration,
        bottomsDuration + jeansDuration,
      );
      expect(breakdown.children[1].count, topsCount);
      expect(breakdown.children[1].duration, topsDuration);
    });

    test('a great-grandchild is included in the direct child', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [bottomsId],
          bottomsId: [jeansId],
          jeansId: [skinnyId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
          count(jeansId, jeansCount),
          count(skinnyId, skinnyCount),
        ],
        durations: [
          duration(clothesId, clothesDuration),
          duration(bottomsId, bottomsDuration),
          duration(jeansId, jeansDuration),
          duration(skinnyId, skinnyDuration),
        ],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.value, clothesDuration);
      expect(breakdown.children.map((child) => child.memId), [bottomsId]);
      expect(
        breakdown.children.single.count,
        bottomsCount + jeansCount + skinnyCount,
      );
      expect(
        breakdown.children.single.duration,
        bottomsDuration + jeansDuration + skinnyDuration,
      );
    });

    test('a mem with no children has only its own totals', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {},
        counts: [count(clothesId, clothesCount)],
        durations: [duration(clothesId, clothesDuration)],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.memId, clothesId);
      expect(breakdown.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.memId, clothesId);
      expect(breakdown.ownDuration.value, clothesDuration);
      expect(breakdown.children, isEmpty);
    });

    test('a child with no amount is zero', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [topsId],
        },
        counts: [count(clothesId, clothesCount)],
        durations: [duration(clothesId, clothesDuration)],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.value, clothesDuration);
      expect(breakdown.children.single.memId, topsId);
      expect(breakdown.children.single.count, 0);
      expect(breakdown.children.single.duration, Duration.zero);
    });

    test('of finishes when the child map cycles', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {
          clothesId: [bottomsId],
          bottomsId: [jeansId],
          jeansId: [bottomsId],
        },
        counts: [
          count(clothesId, clothesCount),
          count(bottomsId, bottomsCount),
          count(jeansId, jeansCount),
        ],
        durations: [
          duration(clothesId, clothesDuration),
          duration(bottomsId, bottomsDuration),
          duration(jeansId, jeansDuration),
        ],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.value, clothesDuration);
      expect(breakdown.children.single.memId, bottomsId);
      expect(breakdown.children.single.count, bottomsCount + jeansCount);
      expect(
        breakdown.children.single.duration,
        bottomsDuration + jeansDuration,
      );
    });

    test('of is null when a mem id is repeated', () {
      expect(
        MemActBreakdown.of(
          memId: clothesId,
          childIdsByParentId: const {},
          counts: [
            count(clothesId, clothesCount),
            count(clothesId, bottomsCount),
          ],
          durations: [duration(clothesId, clothesDuration)],
        ),
        isNull,
      );
      expect(
        MemActBreakdown.of(
          memId: clothesId,
          childIdsByParentId: const {},
          counts: [count(clothesId, clothesCount)],
          durations: [
            duration(clothesId, clothesDuration),
            duration(clothesId, bottomsDuration),
          ],
        ),
        isNull,
      );
    });

    test('missing own amount is zero', () {
      final breakdown = MemActBreakdown.of(
        memId: clothesId,
        childIdsByParentId: const {},
        counts: const [],
        durations: const [],
      );

      expect(breakdown, isNotNull);
      expect(breakdown!.ownCount.memId, clothesId);
      expect(breakdown.ownCount.value, 0);
      expect(breakdown.ownDuration.memId, clothesId);
      expect(breakdown.ownDuration.value, Duration.zero);
      expect(breakdown.children, isEmpty);
    });
  });
}
