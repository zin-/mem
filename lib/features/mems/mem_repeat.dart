import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';

class MemRepeat {
  MemRepeat._();

  static MemRepeat? of({
    Routine? routine,
    Iterable<Rate> rates = const [],
  }) {
    if (routine == null &&
        rates.every((rate) => rate.periodUnit == PeriodUnit.all)) {
      return null;
    }
    return MemRepeat._();
  }
}
