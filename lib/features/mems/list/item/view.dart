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
          final periodCount = _periodCount(ref, _mem.id as int);
          final progress = _progress(
            ref,
            _mem,
            rates,
            periodCount,
            startOfDay,
          );
          final listAt = _needsPeriodCount(target) && periodCount == null
              ? null
              : _mem
                  .memListAt(
                    DateTimeExt.startOfToday(startOfDay),
                    notifications,
                    target: target,
                    rates: rates,
                    periodCount: periodCount ?? 0,
                  )
                  ?.at;
          return _render(
            _mem,
            () => showMemDetailPage(context, ref, _mem.id as int),
            _mem.latestAct,
            status,
            hasEnabledNotifications,
            target,
            progress,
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
  bool hasEnabledNotifications,
  Target? target,
  List<RateProgress> progress,
  DateTime? listAt,
  Widget? subtitle,
) =>
    v(
      () => ListTile(
        title: _title(mem, latestActByMem, progress),
        onTap: onTap,
        leading: LeadingIconButton(mem, status),
        tileColor: mem.isArchived ? secondaryGreyColor : null,
        trailing: TrailingIconButton.of(mem, status),
        subtitle: subtitle ??
            (mem.period == null && !hasEnabledNotifications && listAt == null
                ? null
                : MemListItemSubtitle(mem.id as int, listAt)),
        isThreeLine:
            subtitle == null && mem.period != null && hasEnabledNotifications,
      ),
      {
        'mem': mem,
        'latestActByMem': latestActByMem,
        'status': status,
        'hasEnabledNotifications': hasEnabledNotifications,
        'target': target,
        'progress': progress,
        'listAt': listAt,
      },
    );

bool _needsPeriodCount(Target? target) => CountTarget.of(target, 0) != null;

int? _periodCount(WidgetRef ref, int memId) {
  final counts = ref.watch(listPeriodCountByMemIdProvider);
  if (!counts.hasValue) return null;
  return counts.value![memId] ?? 0;
}

({ActCount count, ActDuration duration})? _dayAmount(
  WidgetRef ref,
  int memId,
  TimeOfDay startOfDay,
) {
  final day = DateAndTime.now().logicalDay(startOfDay);
  final acts = ref.watch(actsByMemIdAndDayProvider(memId, day)).value;
  if (acts == null) return null;
  return (
    count: ActCount(memId: memId, acts: acts),
    duration: ActDuration(memId: memId, acts: acts),
  );
}

List<RateProgress> _progress(
  WidgetRef ref,
  Mem mem,
  Iterable<Rate> rates,
  int? periodCount,
  TimeOfDay startOfDay,
) {
  final memId = mem.id as int;
  ({ActCount count, ActDuration duration})? day;
  var watchedDay = false;
  ({ActCount count, ActDuration duration})? dayTotals() {
    if (!watchedDay) {
      day = _dayAmount(ref, memId, startOfDay);
      watchedDay = true;
    }
    return day;
  }

  final progress = <RateProgress>[];
  for (final rate in rates) {
    final item = _progressFor(memId, rate, periodCount, dayTotals);
    if (item == null) continue;
    progress.add(item);
  }
  return progress;
}

RateProgress? _progressFor(
  int memId,
  Rate rate,
  int? periodCount,
  ({ActCount count, ActDuration duration})? Function() dayTotals,
) {
  switch (rate.unit) {
    case TargetUnit.time:
      final duration = dayTotals()?.duration;
      if (duration == null) return null;
      return (rate: rate, count: null, duration: duration);
    case TargetUnit.count:
      if (rate.isOneDayCount) {
        if (periodCount == null) return null;
        final shown = periodCount >= rate.measure ? 0 : periodCount;
        return (
          rate: rate,
          count: _count(memId, shown),
          duration: null,
        );
      }
      final count = dayTotals()?.count;
      if (count == null) return null;
      return (rate: rate, count: count, duration: null);
  }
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
  List<RateProgress> progress,
) =>
    ActStatusLabels(
      latestAct,
      progress,
      leading: MemNameText(mem.id),
      shownIn: Period.aDay,
    );
