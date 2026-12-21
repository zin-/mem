import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/values/dimens.dart';

const missingLastActTime = '--:--';

class ActCounterTile extends ConsumerWidget {
  final int _memId;

  const ActCounterTile(
    this._memId, {
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final mem = ref.watch(
            memEntitiesProvider.select(
              (mems) => mems.singleWhereOrNull((entity) => entity.id == _memId),
            ),
          );
          if (mem == null) {
            return const SizedBox.shrink();
          }

          final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
          final now = DateTime.now();
          final day =
              DateAndTime.from(now, timeOfDay: now).logicalDay(startOfDay);
          final acts = ref
              .watch(
                actsByMemIdAndDayProvider(
                  _memId,
                  DateTime(day.year, day.month, day.day),
                ),
              )
              .value;
          final todayCount =
              acts == null ? null : ActCount(memId: _memId, acts: acts).value;

          final theme = Theme.of(context);
          final lastActAt = _lastActAt(mem.latestAct);
          final lastActTime = lastActAt == null
              ? missingLastActTime
              : TimeOfDay.fromDateTime(lastActAt).format(context);

          return Card(
            margin: homeActCounterTileMargin,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () =>
                  ref.read(actEntitiesProvider.notifier).finishActby(_memId),
              child: Padding(
                padding: const EdgeInsets.all(defaultComponentPadding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      todayCount?.toString() ?? '',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      lastActTime,
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      mem.name,
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        {
          '_memId': _memId,
        },
      );

  static DateTime? _lastActAt(Act? latestAct) =>
      latestAct?.period?.end ?? latestAct?.period?.start;
}
