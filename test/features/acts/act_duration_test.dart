import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_duration.dart';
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

  group('ActDuration', () {
    test('of sums durations of one mem and ignores a skip', () {
      final duration = ActDuration.of([
        finished(memId, DateAndTime(2026, 10, 2, 11, 2, 3)),
        PausedAct(memId, DateTime(2026, 10, 2, 12)),
        FinishedAct(
          memId,
          DateAndTime(2026, 10, 2, 13),
          DateAndTime(2026, 10, 2, 14),
          actKind: ActKind.skipped,
        ),
      ]);

      expect(duration?.memId, memId);
      expect(duration?.value, recorded);
    });

    test('of is null when there are no acts', () {
      expect(ActDuration.of(const <Act>[]), isNull);
    });

    test('of is null when mem ids differ', () {
      expect(
        ActDuration.of([
          finished(memId, DateAndTime(2026, 10, 2, 11)),
          finished(otherMemId, DateAndTime(2026, 10, 2, 12)),
        ]),
        isNull,
      );
    });

    test('from wraps a known duration', () {
      final duration = ActDuration.from(memId: memId, value: Duration.zero);

      expect(duration.memId, memId);
      expect(duration.value, Duration.zero);
    });
  });
}
