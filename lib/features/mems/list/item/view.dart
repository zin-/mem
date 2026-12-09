import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/count_target.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_status.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/acts/act_status_labels.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/values/colors.dart';

import 'leading_icon_button.dart';
import 'subtitle.dart';
import 'trailing_icon_button.dart';

class MemListItemView extends ConsumerWidget {
  final Mem _mem;
  final Widget? _subtitle;

  const MemListItemView(
    this._mem, {
    Widget? subtitle,
    super.key,
  }) : _subtitle = subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final entity = ref.watch(
            memEntitiesProvider.select(
              (mems) => mems
                  .where((candidate) => candidate.id == _mem.id)
                  .firstOrNull,
            ),
          );
          final target = entity?.target;
          final rates = entity?.progressRates ?? const <Rate>[];
          final notifications = entity?.repeatedNotifications
              ?.map((notification) => notification.toDomain());
          final hasEnabledNotifications =
              notifications?.any((notification) => notification.isEnabled()) ??
                  false;
          final hasUndoneChildren = ref.watch(
            parentMemIdsWithUndoneChildrenProvider.select(
              (ids) => ids.contains(_mem.id),
            ),
          );
          final status = _mem.status(
            hasEnabledNotifications: hasEnabledNotifications,
            hasUndoneChildren: hasUndoneChildren,
          );
          final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
          final memId = _mem.id as int;
          final periodCount = _periodCount(ref, memId);
          final dayActs = _dayActs(ref, memId, rates, startOfDay);
          final listAt = _needsPeriodCount(target) && periodCount == null
              ? null
              : _mem
                  .dueAt(
                    DateTimeExt.startOfToday(startOfDay),
                    notifications,
                    target: target,
                    rates: rates,
                    periodCount: periodCount ?? 0,
                  )
                  ?.at;
          final hasTime = listAt != null ||
              (notifications?.any(
                    (notification) =>
                        notification.isEnabled() && notification.isRepeated(),
                  ) ??
                  false);
          return _render(
            _mem,
            () => showMemDetailPage(context, ref, memId),
            _mem.latestAct,
            status,
            hasTime,
            target,
            rates,
            (rate) => _countAmount(memId, rate, periodCount, dayActs),
            (_) => _durationAmount(memId, dayActs),
            listAt,
            _subtitle,
          );
        },
        {
          '_mem': _mem,
        },
      );
}

ListTile _render(
  Mem mem,
  void Function() onTap,
  Act? latestActByMem,
  MemStatus status,
  bool hasTime,
  Target? target,
  Iterable<Rate> rates,
  ActCount? Function(Rate rate) count,
  ActDuration? Function(Rate rate) duration,
  DateTime? listAt,
  Widget? subtitle,
) =>
    v(
      () => ListTile(
        title: _title(mem, latestActByMem, rates, count, duration),
        onTap: onTap,
        leading: LeadingIconButton(mem, status),
        tileColor: mem.isArchived ? secondaryGreyColor : null,
        trailing: TrailingIconButton.of(mem, status),
        subtitle: subtitle ??
            (mem.period == null && !hasTime
                ? null
                : MemListItemSubtitle(mem.id as int, listAt)),
        // 曜日と n 日ごとの文言を出さないので、期間と時刻は 2 行に収まる
        isThreeLine: false,
      ),
      {
        'mem': mem,
        'latestActByMem': latestActByMem,
        'status': status,
        'hasTime': hasTime,
        'target': target,
        'rates': rates,
        'listAt': listAt,
      },
    );

bool _needsPeriodCount(Target? target) => CountTarget.of(target, 0) != null;

int? _periodCount(WidgetRef ref, int memId) {
  final counts = ref.watch(listPeriodCountByMemIdProvider);
  if (!counts.hasValue) return null;
  return counts.value![memId] ?? 0;
}

List<Act>? _viewedDayActs(
  WidgetRef ref,
  int memId,
  TimeOfDay startOfDay,
) {
  final day = DateAndTime.now().logicalDay(startOfDay);
  return ref.watch(actsByMemIdAndDayProvider(memId, day)).value;
}

List<Act>? _dayActs(
  WidgetRef ref,
  int memId,
  Iterable<Rate> rates,
  TimeOfDay startOfDay,
) {
  final needsDay = rates.any(
    (rate) =>
        rate.unit == TargetUnit.time ||
        (rate.unit == TargetUnit.count && !rate.isOneDayCount),
  );
  if (!needsDay) return null;
  return _viewedDayActs(ref, memId, startOfDay);
}

ActCount? _countAmount(
  int memId,
  Rate rate,
  int? periodCount,
  List<Act>? dayActs,
) {
  if (rate.isOneDayCount) {
    if (periodCount == null) return null;
    final shown = periodCount >= rate.measure ? 0 : periodCount;
    return _count(memId, shown);
  }
  if (dayActs == null) return null;
  return ActCount(memId: memId, acts: dayActs);
}

ActDuration? _durationAmount(int memId, List<Act>? dayActs) {
  if (dayActs == null) return null;
  return ActDuration(memId: memId, acts: dayActs);
}

// 件数は Act の本数。時刻は見ない
ActCount _count(int memId, int shown) {
  final at = DateAndTime(2026, 1, 1, 0);
  return ActCount(
    memId: memId,
    acts: [
      for (var index = 0; index < shown; index++) FinishedAct(memId, at, at),
    ],
  );
}

Widget _title(
  Mem mem,
  Act? latestAct,
  Iterable<Rate> rates,
  ActCount? Function(Rate rate) count,
  ActDuration? Function(Rate rate) duration,
) =>
    ActStatusLabels(
      latestAct,
      rates,
      count: count,
      duration: duration,
      leading: MemNameText(mem.id),
      shownIn: Period.aDay,
    );
