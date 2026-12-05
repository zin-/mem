import 'package:mem/features/acts/act.dart';

class ActDuration {
  final int memId;
  final Duration value;

  ActDuration._(this.memId, this.value);

  static ActDuration? of(Iterable<Act> acts) {
    int? memId;
    var value = Duration.zero;
    for (final act in acts) {
      if (memId == null) {
        memId = act.memId;
      } else if (act.memId != memId) {
        return null;
      }
      // スキップは記録として残るが、実績ではない
      if (act.isSkipped) continue;
      value += act.period?.duration ?? Duration.zero;
    }
    if (memId == null) return null;
    return ActDuration._(memId, value);
  }

  static ActDuration from({required int memId, required Duration value}) =>
      ActDuration._(memId, value);
}
