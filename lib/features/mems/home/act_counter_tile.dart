import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/values/dimens.dart';

const missingLastActTime = '--:--';

class ActCounterTile extends ConsumerWidget {
  final MemEntity _mem;
  final int? _todayCount;

  const ActCounterTile(
    this._mem,
    this._todayCount, {
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => v(
        () {
          final theme = Theme.of(context);
          final lastActAt = _lastActAt(_mem.latestAct);
          final lastActTime = lastActAt == null
              ? missingLastActTime
              : TimeOfDay.fromDateTime(lastActAt).format(context);

          return Card(
            margin: homeActCounterTileMargin,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () =>
                  ref.read(actEntitiesProvider.notifier).finishActby(_mem.id),
              child: Padding(
                padding: const EdgeInsets.all(defaultComponentPadding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _todayCount?.toString() ?? '',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      lastActTime,
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      _mem.name,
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
          '_mem': _mem,
          '_todayCount': _todayCount,
        },
      );

  static DateTime? _lastActAt(Act? latestAct) =>
      latestAct?.period?.end ?? latestAct?.period?.start;
}
