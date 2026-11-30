import 'package:mem/features/targets/target.dart';

enum PeriodUnit { minute, hour, day, week, month, year, all }

// 自然数の下限。これ未満は Rate にも一生の M にもしない
const minimumNaturalAmount = 1;

class Rate {
  final TargetType type;
  final int n;
  final TargetUnit unit;
  final int? m;
  final PeriodUnit periodUnit;

  Rate({
    required this.type,
    required this.n,
    required this.unit,
    required this.m,
    required this.periodUnit,
  })  : assert(
          n >= minimumNaturalAmount &&
              (periodUnit == PeriodUnit.all ||
                  (m != null && m >= minimumNaturalAmount)),
          'n and m must be greater than 0',
        ),
        assert(
          periodUnit != PeriodUnit.all || m == null,
          'm must be null if periodUnit is all',
        );
}
