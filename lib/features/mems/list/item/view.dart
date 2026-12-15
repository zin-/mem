import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/list/list_period_count.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_due_at.dart';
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
          final periodActs = _periodActs(
            ref,
            memId,
            target,
            rates,
            entity?.latestAct ?? _mem.latestAct,
            entity?.scheduleAnchorAct ?? _mem.scheduleAnchorAct,
            startOfDay,
          );

          final dueAt = MemDueAt.from(
            MemDueAt.of(
              mem: _mem,
              startOfToday: DateTimeExt.startOfToday(startOfDay),
              memNotifications: notifications,
              target: target,
              rates: rates,
            ).atFor(periodCount),
          );

          return _render(
            _mem,
            () => showMemDetailPage(context, ref, memId),
            _mem.latestAct,
            status,
            target,
            rates,
            (rate) => _countAmount(memId, rate, periodCount, periodActs),
            (_) => _durationAmount(memId, periodActs),
            dueAt,
            _subtitle,
            entity?.isArchived == true,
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
  Target? target,
  Iterable<Rate> rates,
  ActCount? Function(Rate rate) count,
  ActDuration? Function(Rate rate) duration,
  MemDueAt? dueAt,
  Widget? subtitle,
  bool isArchived,
) =>
    v(
      () => ListTile(
        title: _title(mem, latestActByMem, rates, count, duration),
        onTap: onTap,
        leading: LeadingIconButton(mem, status),
        tileColor: isArchived ? secondaryGreyColor : null,
        trailing: TrailingIconButton.of(mem, status),
        subtitle: subtitle ??
            (mem.period == null && dueAt == null
                ? null
                : MemListItemSubtitle(mem.id as int, dueAt)),
      ),
      {
        'mem': mem,
        'latestActByMem': latestActByMem,
        'status': status,
        'target': target,
        'rates': rates,
        'dueAt': dueAt,
        'isArchived': isArchived,
      },
    );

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

List<Act>? _periodActs(
  WidgetRef ref,
  int memId,
  Target? target,
  Iterable<Rate> rates,
  Act? latestAct,
  Act? scheduleAnchorAct,
  TimeOfDay startOfDay,
) {
  final needsActs = rates.any(
    (rate) =>
        rate.unit == TargetUnit.time ||
        (rate.unit == TargetUnit.count && !rate.isOneDayCount),
  );
  if (!needsActs) return null;

  final now = DateTime.now();
  // countedPeriod は回数集計用。時間目標は Target の期間へ落とす
  final period = ListPeriodCount.countedPeriod(
        target: target,
        rates: rates,
        latestAct: latestAct,
        scheduleAnchorAct: scheduleAnchorAct,
        startOfDay: startOfDay,
        now: now,
      ) ??
      (target == null
          ? null
          : ListPeriodCount.period(
                target: target,
                latestAct: latestAct,
                scheduleAnchorAct: scheduleAnchorAct,
                startOfDay: startOfDay,
                now: now,
              ) ??
              target.period.toPeriod(
                DateAndTime.from(now, timeOfDay: now),
                startOfDay,
              ));
  final start = period?.start;
  final end = period?.end;
  if (start != null && end != null) {
    return ref.watch(actsByMemIdAndPeriodProvider(memId, start, end)).value;
  }
  return _viewedDayActs(ref, memId, startOfDay);
}

ActCount? _countAmount(
  int memId,
  Rate rate,
  int? periodCount,
  List<Act>? periodActs,
) {
  if (rate.isOneDayCount) {
    if (periodCount == null) return null;
    final shown = periodCount >= rate.measure ? 0 : periodCount;
    return _count(memId, shown);
  }
  if (periodActs == null) return null;
  return ActCount(memId: memId, acts: periodActs);
}

ActDuration? _durationAmount(int memId, List<Act>? periodActs) {
  if (periodActs == null) return null;
  return ActDuration(memId: memId, acts: periodActs);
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
