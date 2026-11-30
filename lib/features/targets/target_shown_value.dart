import 'package:mem/framework/date_and_time/period.dart';

class TargetShownValue {
  final int value;
  final bool approximate;

  TargetShownValue._(this.value, {required this.approximate});

  static TargetShownValue? of({
    required int value,
    required Period period,
    required Period shownIn,
  }) =>
      ofLengths(
        value: value,
        fromLength: period.fixedDays,
        toLength: shownIn.fixedDays,
      );

  // 同じ単位の長さ。両方なければ同じ範囲、どちらかが無ければ換算しない
  static TargetShownValue? ofLengths({
    required int value,
    required int? fromLength,
    required int? toLength,
  }) {
    if (fromLength == null && toLength == null) {
      return TargetShownValue._(value, approximate: false);
    }
    if (fromLength == null || toLength == null) return null;
    if (fromLength == toLength) {
      return TargetShownValue._(value, approximate: false);
    }
    final numerator = value * toLength;
    return TargetShownValue._(
      _roundedQuotient(numerator, fromLength),
      approximate: numerator % fromLength != 0,
    );
  }

  static int _roundedQuotient(int numerator, int denominator) =>
      (numerator + denominator ~/ 2) ~/ denominator;
}
