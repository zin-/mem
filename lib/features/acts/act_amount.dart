import 'package:mem/features/acts/act.dart';

abstract class ActAmount<T> {
  final int memId;
  final Iterable<Act> acts;
  final T Function(Iterable<Act>) aggregate;
  final T value;

  ActAmount({
    required this.memId,
    required this.acts,
    required this.aggregate,
  }) : value = aggregate(
            acts.where((act) => act.memId == memId && !act.isSkipped));
}

class ActCount extends ActAmount<int> {
  ActCount({
    required super.memId,
    required super.acts,
  }) : super(aggregate: (acts) => acts.length);
}

class ActDuration extends ActAmount<Duration> {
  ActDuration({
    required super.memId,
    required super.acts,
  }) : super(
          aggregate: (acts) => acts.fold(Duration.zero,
              (sum, act) => sum + (act.period?.duration ?? Duration.zero)),
        );
}
