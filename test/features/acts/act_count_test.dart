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

  group('ActCount', () {
    test('of counts each act of one mem and ignores a skip', () {
      final count = ActCount.of([
        finished(memId),
        PausedAct(memId, DateTime(2026, 10, 2, 12)),
        FinishedAct(
          memId,
          DateAndTime(2026, 10, 2, 13),
          DateAndTime(2026, 10, 2, 14),
          actKind: ActKind.skipped,
        ),
      ]);

      expect(count?.memId, memId);
      expect(count?.value, 2);
    });

    test('of is null when there are no acts', () {
      expect(ActCount.of(const <Act>[]), isNull);
    });

    test('of is null when mem ids differ', () {
      expect(
        ActCount.of([
          finished(memId),
          finished(otherMemId),
        ]),
        isNull,
      );
    });

    test('from wraps a known count', () {
      final count = ActCount.from(memId: memId, value: 0);

      expect(count.memId, memId);
      expect(count.value, 0);
    });
  });
}
