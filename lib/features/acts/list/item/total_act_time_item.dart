import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/date_and_time_period_view.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_status_labels.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/acts/list/act_list_group.dart';
import 'package:mem/framework/date_and_time/duration_ext.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';

class TotalActTimeListItem extends ConsumerWidget {
  final List<SavedActEntityV1> _actList;
  final Mem? _mem;
  final Iterable<Rate> _rates;
  final ActListGroup _group;

  const TotalActTimeListItem(
    this._actList,
    this._mem,
    this._rates,
    this._group, {
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final actMemId = _actList.first.value.memId;
          final loadedMem = ref.watch(
            memByMemIdProvider(_mem?.id ?? actMemId),
          );
          final memId = _mem?.id ?? loadedMem?.id ?? actMemId;
          // 実行中が前日始まりでも、今の行のボタンがずれないように期間内 Act は見ない
          final latestAct =
              loadedMem != null ? loadedMem.latestAct : _mem?.latestAct;
          final now = DateAndTime.now();
          final showsActions = _group.contains(now);
          final actions = showsActions
              ? _actions(ref, memId, latestAct)
              : (leading: null, trailing: null);
          final statusAct = _group.isCurrentDay(now) ? latestAct : null;
          final acts = _actList.map((act) => act.value);
          final groupCount = ActCount(memId: memId, acts: acts);
          final groupDuration = ActDuration(memId: memId, acts: acts);
          final totals = _totals(ref, memId, groupCount, groupDuration);

          return ListTile(
            leading: actions.leading,
            title: _title(
              statusAct,
              totals,
              groupDuration,
            ),
            subtitle: _mem == null ? null : Text(_mem.name),
            trailing: actions.trailing,
            onTap: () => showMemDetailPage(context, ref, memId),
          );
        },
        {
          '_actList': _actList,
          '_mem': _mem,
          '_group': _group,
        },
      );

  ({ActCount count, ActDuration duration})? _totals(
    WidgetRef ref,
    int memId,
    ActCount groupCount,
    ActDuration groupDuration,
  ) {
    if (_rates.isEmpty) return null;
    if (_group.unit == Period.aDay) {
      final acts =
          ref.watch(actsByMemIdAndDayProvider(memId, _group.start!)).value;
      if (acts == null) return null;
      return (
        count: ActCount(memId: memId, acts: acts),
        duration: ActDuration(memId: memId, acts: acts),
      );
    }
    return (count: groupCount, duration: groupDuration);
  }

  Widget _title(
    Act? statusAct,
    ({ActCount count, ActDuration duration})? totals,
    ActDuration groupDuration,
  ) {
    final range = _actListRange(_actList.map((act) => act.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ActStatusLabels(
          statusAct,
          [
            if (totals != null)
              for (final rate in _rates)
                (
                  rate: rate,
                  count: rate.unit == TargetUnit.count ? totals.count : null,
                  duration:
                      rate.unit == TargetUnit.time ? totals.duration : null,
                ),
          ],
          shownIn: _group.unit,
          time: _groupDuration(groupDuration, totals?.duration),
          centerTime: false,
        ),
        if (range != null)
          DateAndTimePeriodTexts(
            range,
            showDate: _group.unit != Period.aDay,
          ),
      ],
    );
  }

  // 進捗がグループ合計そのもののときは、合計時間を重ねて出さない
  Widget? _groupDuration(
    ActDuration groupDuration,
    ActDuration? progress,
  ) {
    final showsTime = _rates.any((rate) => rate.unit == TargetUnit.time);
    if (_group.unit != Period.aDay &&
        progress != null &&
        progress.value == groupDuration.value &&
        showsTime) {
      return null;
    }
    return Text(groupDuration.value.format());
  }

  ({Widget? leading, Widget? trailing}) _actions(
    WidgetRef ref,
    int memId,
    Act? latestAct,
  ) {
    IconButton button(IconData icon, void Function() onPressed) => IconButton(
          onPressed: onPressed,
          icon: Icon(icon),
        );

    ActEntities acts() => ref.read(actEntitiesProvider.notifier);

    return switch (latestAct) {
      ActiveAct() => (
          leading: button(Icons.pause, () => acts().pauseByMemId(memId)),
          trailing: button(Icons.stop, () => acts().finishActby(memId)),
        ),
      PausedAct() => (
          leading: button(Icons.close, () => acts().unpauseByMemId(memId)),
          trailing: button(Icons.play_arrow, () => acts().resumeActBy(memId)),
        ),
      _ => (
          leading: button(Icons.stop, () => acts().finishActby(memId)),
          trailing: button(Icons.play_arrow, () => acts().startActby(memId)),
        ),
    };
  }
}

DateAndTimePeriod? _actListRange(Iterable<Act> acts) {
  final started = [
    for (final act in acts)
      if (act.period?.start != null) act,
  ];
  if (started.isEmpty) {
    return null;
  }

  final earliest = started
      .map((act) => act.period!.start!)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  final latest = started.reduce(_laterEnd);
  final end = _endCandidate(latest);

  // 実行中の開始が最初と同時なら終了側は空（10:00 ~）
  if (latest.isActive && !end.isAfter(earliest)) {
    return DateAndTimePeriod(start: earliest);
  }
  return DateAndTimePeriod(start: earliest, end: end);
}

DateAndTime _endCandidate(Act act) => act.period!.end ?? act.period!.start!;

Act _laterEnd(Act current, Act next) {
  final compared = _endCandidate(next).compareTo(_endCandidate(current));
  // 同時刻なら実行中を採用し、終了済みの終了より後の開始として見せる
  if (compared > 0 || (compared == 0 && next.isActive)) {
    return next;
  }
  return current;
}
