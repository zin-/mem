import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_count.dart';
import 'package:mem/features/acts/act_duration.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/acts/target_progress_label.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/modules/live_elapsed_time_text.dart';
import 'package:mem/values/dimens.dart';

class StateElapsedTime extends StatelessWidget {
  final Act? _act;

  const StateElapsedTime(this._act, {super.key});

  static bool shows(Act? act) => _startOf(act) != null;

  static DateTime? _startOf(Act? act) => switch (act) {
        ActiveAct() => act.period?.start,
        PausedAct() => act.pausedAt,
        _ => null,
      };

  @override
  Widget build(BuildContext context) => v(
        () {
          final start = _startOf(_act);
          if (start == null) {
            return const SizedBox.shrink();
          }
          return LiveElapsedTimeText(start);
        },
        {'_act': _act},
      );
}

typedef RateProgress = ({
  Rate rate,
  ActCount? count,
  ActDuration? duration,
});

class ActStatusLabels extends StatelessWidget {
  final Act? _act;
  final List<RateProgress> _progress;
  final Widget? _leading;
  final Widget? _time;
  final bool _centerTime;
  final Period _shownIn;

  const ActStatusLabels(
    this._act,
    this._progress, {
    Widget? leading,
    Widget? time,
    bool centerTime = true,
    required Period shownIn,
    super.key,
  })  : _leading = leading,
        _time = time,
        _centerTime = centerTime,
        _shownIn = shownIn;

  @override
  Widget build(BuildContext context) => v(
        () {
          final time = _timeLabel();
          final count = _countLabel();
          final leading = _leading;
          if (time == null && count == null) {
            return leading ?? const SizedBox.shrink();
          }
          // 件数目標は右端。Mem 一覧の時間は中央、Act 一覧の時間は左
          if (time == null) {
            return Row(
              children: [
                Expanded(child: leading ?? const SizedBox.shrink()),
                count!,
              ],
            );
          }
          if (!_centerTime) {
            return Row(
              children: [
                if (leading != null) leading,
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: time,
                  ),
                ),
                if (count != null) count,
              ],
            );
          }
          return Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: leading ?? const SizedBox.shrink(),
                ),
              ),
              time,
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: count ?? const SizedBox.shrink(),
                ),
              ),
            ],
          );
        },
        {
          '_act': _act,
          '_progress': _progress,
          '_shownIn': _shownIn,
        },
      );

  Widget? _timeLabel() {
    final progress = _labels(TargetUnit.time);
    final children = <Widget>[
      if (_time != null) _time,
      ...progress,
      if (StateElapsedTime.shows(_act)) StateElapsedTime(_act),
    ];
    if (children.isEmpty) {
      return null;
    }
    return Wrap(
      spacing: defaultComponentPadding,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }

  Widget? _countLabel() {
    final labels = _labels(TargetUnit.count);
    if (labels.isEmpty) return null;
    if (labels.length == 1) return labels.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(height: defaultComponentPadding),
          labels[i],
        ],
      ],
    );
  }

  List<Widget> _labels(TargetUnit unit) => [
        for (final item in _progress)
          if (item.rate.unit == unit && TargetProgressLabel.shows(item.rate))
            TargetProgressLabel(
              item.rate,
              count: item.count,
              duration: item.duration,
              shownIn: _shownIn,
              act: _act,
            ),
      ];
}
