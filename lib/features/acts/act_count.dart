import 'package:mem/features/acts/act.dart';

class ActCount {
  final int memId;
  final int value;

  ActCount._(this.memId, this.value);

  static ActCount? of(Iterable<Act> acts) {
    int? memId;
    var value = 0;
    for (final act in acts) {
      if (memId == null) {
        memId = act.memId;
      } else if (act.memId != memId) {
        return null;
      }
      // スキップは記録として残るが、実績ではない
      if (act.isSkipped) continue;
      value += 1;
    }
    if (memId == null) return null;
    return ActCount._(memId, value);
  }

  static ActCount from({required int memId, required int value}) =>
      ActCount._(memId, value);
}
