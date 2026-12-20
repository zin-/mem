import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/mems/mem_repeat.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

void main() {
  // 時。Routine の繰り返し時刻
  const routineHour = 9;
  // 回。1 日の回数。all 以外の Rate
  const dailyAmount = 1;
  // 回。一生の目標。全期間の Rate
  const lifetimeAmount = 1;

  final dailyRate = Rate(
    type: TargetType.equalTo,
    periodUnitCount: dailyAmount,
    unit: TargetUnit.count,
    amount: dailyAmount,
    periodUnit: PeriodUnit.day,
  );
  final lifetimeRate = Rate(
    type: TargetType.equalTo,
    periodUnitCount: lifetimeAmount,
    unit: TargetUnit.count,
    amount: null,
    periodUnit: PeriodUnit.all,
  );
  final dailyRoutine = Routine.of(
    timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
  );

  group('MemRepeat', () {
    test('is absent when routine and rates are absent', () {
      expect(MemRepeat.of(), isNull);
    });

    test('is present when a routine is present', () {
      expect(MemRepeat.of(routine: dailyRoutine), isNotNull);
    });

    test('is present when a rate other than all is present', () {
      expect(MemRepeat.of(rates: [dailyRate]), isNotNull);
    });

    test('is absent when only an all-period rate is present', () {
      expect(MemRepeat.of(rates: [lifetimeRate]), isNull);
    });
  });
}
