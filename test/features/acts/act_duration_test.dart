import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';

void main() {
  const memId = 1;
  const otherMemId = 2;
  // 1時間2分3秒。スキップ側は1時間で、足すと実績が変わる
  const recorded = Duration(hours: 1, minutes: 2, seconds: 3);

  FinishedAct finished(int id, DateAndTime end) => FinishedAct(
        id,
        DateAndTime(2026, 10, 2, 10),
        end,
      );

  group('ActDurationV2', () {
    test('sums durations of the mem and ignores a skip and another mem', () {
      final duration = ActDuration(
        memId: memId,
        acts: [
          finished(memId, DateAndTime(2026, 10, 2, 11, 2, 3)),
          PausedAct(memId, DateTime(2026, 10, 2, 12)),
          FinishedAct(
            memId,
            DateAndTime(2026, 10, 2, 13),
            DateAndTime(2026, 10, 2, 14),
            actKind: ActKind.skipped,
          ),
          finished(otherMemId, DateAndTime(2026, 10, 2, 12)),
        ],
      );

      expect(duration.memId, memId);
      expect(duration.value, recorded);
    });

    test('is zero when there are no acts', () {
      final duration = ActDuration(memId: memId, acts: const <Act>[]);

      expect(duration.memId, memId);
      expect(duration.value, Duration.zero);
    });
  });
}
