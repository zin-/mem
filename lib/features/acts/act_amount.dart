import 'package:mem/features/acts/act.dart';

class ActCount {
  final int memId;
  final int value;

  ActCount._(this.memId, this.value);

  static ActCount? of(Iterable<Act> acts) {
    if (acts.isEmpty) return null;
    final memId = acts.first.memId;
    if (acts.where((act) => act.memId != memId).isNotEmpty) return null;
    // スキップは記録として残るが、実績ではない
    return ActCount._(
      memId,
      acts.where((act) => !act.isSkipped).length,
    );
  }

  static ActCount from({required int memId, required int value}) =>
      ActCount._(memId, value);
}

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
