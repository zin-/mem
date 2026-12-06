import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  const memId = 1;
  const otherMemId = 2;

  FinishedAct finished(int id) => FinishedAct(
        id,
        DateAndTime(2026, 10, 2, 10),
        DateAndTime(2026, 10, 2, 11),
      );

  group('ActCountV2', () {
    test('counts acts of the mem and ignores a skip and another mem', () {
      final count = ActCount(
        memId: memId,
        acts: [
          finished(memId),
          PausedAct(memId, DateTime(2026, 10, 2, 12)),
          FinishedAct(
            memId,
            DateAndTime(2026, 10, 2, 13),
            DateAndTime(2026, 10, 2, 14),
            actKind: ActKind.skipped,
          ),
          finished(otherMemId),
        ],
      );

      expect(count.memId, memId);
      expect(count.value, 2);
    });

    test('is zero when there are no acts', () {
      final count = ActCount(memId: memId, acts: const <Act>[]);

      expect(count.memId, memId);
      expect(count.value, 0);
    });
  });
}
