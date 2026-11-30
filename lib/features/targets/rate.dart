import 'package:mem/features/targets/target.dart';

enum PeriodUnit { minute, hour, day, week, month, year, all }

// 自然数の下限。これ未満は Rate にも一生の M にもしない
const minimumNaturalAmount = 1;

class Rate {
  final TargetType type;
  final int periodUnitCount;
  final TargetUnit unit;
  final int? amount;
  final PeriodUnit periodUnit;

  Rate({
    required this.type,
    required this.periodUnitCount,
    required this.unit,
    required this.amount,
    required this.periodUnit,
  })  : assert(
          periodUnitCount >= minimumNaturalAmount &&
              (periodUnit == PeriodUnit.all ||
                  (amount != null && amount >= minimumNaturalAmount)),
          'periodUnitCount and amount must be greater than 0',
        ),
        assert(
          periodUnit != PeriodUnit.all || amount == null,
          'amount must be null if periodUnit is all',
        );
}
