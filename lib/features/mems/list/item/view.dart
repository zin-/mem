import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mems/count_target.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_status.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/transitions.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/acts/act_status_labels.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/mems/mem_name.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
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
          final notifications =
              ref.watch(memNotificationsByMemIdProvider(_mem.id as int));
          final hasEnabledNotifications = notifications
              .where(
                (e) => e is SavedMemNotificationEntityV1 && e.value.isEnabled(),
              )
              .isNotEmpty;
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
                    notifications.map((e) => e.value),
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

ActAmount? _dayAmount(
  WidgetRef ref,
  int memId,
  TimeOfDay startOfDay,
) {
  final day = DateAndTime.now().logicalDay(startOfDay);
  return ref.watch(viewedDayActAmountProvider(memId, day)).value;
}

List<RateProgress> _progress(
  WidgetRef ref,
  Mem mem,
  Iterable<Rate> rates,
  int? periodCount,
  TimeOfDay startOfDay,
) {
  final memId = mem.id as int;
  ActAmount? day;
  var watchedDay = false;
  ActAmount? dayAmount() {
    if (!watchedDay) {
      day = _dayAmount(ref, memId, startOfDay);
      watchedDay = true;
    }
    return day;
  }

  final progress = <RateProgress>[];
  for (final rate in rates) {
    final amount = _amountFor(rate, periodCount, dayAmount);
    if (amount == null) continue;
    progress.add((rate: rate, amount: amount));
  }
  return progress;
}

ActAmount? _amountFor(
  Rate rate,
  int? periodCount,
  ActAmount? Function() dayAmount,
) {
  if (rate.unit == TargetUnit.time) return dayAmount();
  if (rate.unit != TargetUnit.count) return null;
  if (rate.isOneDayCount) {
    if (periodCount == null) return null;
    final shown = periodCount >= rate.measure ? 0 : periodCount;
    return ActAmount(shown, Duration.zero);
  }
  final day = dayAmount();
  if (day == null) return null;
  return ActAmount(day.count, Duration.zero);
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
