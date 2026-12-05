import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_count.dart';
import 'package:mem/features/acts/act_duration.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_shown_value.dart';
import 'package:mem/values/dimens.dart';

const _tickInterval = Duration(seconds: 1);
const _approximateMark = '~';

class TargetProgressLabel extends StatefulWidget {
  final ActCount? _count;
  final ActDuration? _duration;
  final Rate _rate;
  final Period _shownIn;
  final Act? _act;

  const TargetProgressLabel(
    this._rate, {
    ActCount? count,
    ActDuration? duration,
    required Period shownIn,
    Act? act,
    super.key,
  })  : _count = count,
        _duration = duration,
        _shownIn = shownIn,
        _act = act;

  static bool shows(Rate? rate) =>
      rate != null && rate.measure >= minimumNaturalAmount;

  // 一時停止してからの時間は作業時間ではない
  DateTime? _runningSince() {
    final act = _act;
    return switch (act) {
      ActiveAct() => act.period?.start,
      _ => null,
    };
  }

  String _currentText(DateTime now) => switch (_rate.unit) {
        TargetUnit.count => _count!.value.toString(),
        TargetUnit.time => _recordedAt(now).format(),
      };

  TargetShownValue? _shownValue() {
    int? minutes(Period period) {
      final days = period.fixedDays;
      if (days == null) return null;
      return days * Duration.minutesPerDay;
    }

    final from = _rate.lengthInMinutes;
    // 1 日の行は、ちょうど 1 日の Rate だけ換算する。週や 2 日は期間の印を残す
    if (_shownIn == Period.aDay && from != minutes(Period.aDay)) {
      return null;
    }
    return TargetShownValue.ofLengths(
      value: _rate.measure,
      fromLength: from,
      toLength: minutes(_shownIn),
    );
  }

  String _targetText() {
    String textOf(int value) => switch (_rate.unit) {
          TargetUnit.count => value.toString(),
          TargetUnit.time => Duration(seconds: value).format(),
        };

    final shown = _shownValue();
    if (shown == null) {
      return textOf(_rate.measure);
    }
    final text = textOf(shown.value);
    if (!shown.approximate) {
      return text;
    }
    return '$text$_approximateMark';
  }

  Duration _recordedAt(DateTime now) {
    final since = _runningSince();
    final recorded = _duration!.value;
    if (since == null) {
      return recorded;
    }
    return recorded + now.difference(since);
  }

  String? _periodLabel() {
    if (_shownValue() != null) {
      return null;
    }
    return _periodMark();
  }

  String _periodMark() {
    final unit = _rate.periodUnit;
    if (unit == PeriodUnit.all) return 'all';
    final letter = switch (unit) {
      PeriodUnit.minute => 'min',
      PeriodUnit.hour => 'h',
      PeriodUnit.day => 'd',
      PeriodUnit.week => 'w',
      PeriodUnit.month => 'm',
      PeriodUnit.year => 'y',
      PeriodUnit.all => 'all',
    };
    if (_rate.periodUnitCount == minimumNaturalAmount) return letter;
    return '${_rate.periodUnitCount}$letter';
  }

  IconData? _boundIcon() => switch (_rate.type) {
        TargetType.equalTo => null,
        TargetType.lessThan => Icons.arrow_downward,
        TargetType.moreThan => Icons.arrow_upward,
      };

  @override
  State<TargetProgressLabel> createState() => _TargetProgressLabelState();
}

class _TargetProgressLabelState extends State<TargetProgressLabel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant TargetProgressLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._runningSince() != widget._runningSince() ||
        oldWidget._rate.unit != widget._rate.unit) {
      _timer?.cancel();
      _timer = null;
      _arm();
    }
  }

  void _arm() {
    if (widget._rate.unit != TargetUnit.time ||
        widget._runningSince() == null) {
      return;
    }
    _timer = Timer.periodic(_tickInterval, (_) {
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => v(
        () {
          const separator = Text(' / ');
          final periodLabel = widget._periodLabel();
          final boundIcon = widget._boundIcon();
          final style = DefaultTextStyle.of(context).style;
          return Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(widget._currentText(DateTime.now())),
              separator,
              Text(widget._targetText()),
              if (boundIcon != null)
                Padding(
                  padding: const EdgeInsets.only(left: targetBoundIconGap),
                  child: Icon(
                    boundIcon,
                    size: style.fontSize,
                    color: style.color,
                  ),
                ),
              if (periodLabel != null) ...[
                separator,
                Text(periodLabel),
              ],
            ],
          );
        },
        {
          '_count': widget._count,
          '_duration': widget._duration,
          '_rate': widget._rate,
          '_shownIn': widget._shownIn,
          '_act': widget._act,
        },
      );

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
