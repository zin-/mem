import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mem_preposts/mem_prepost_state.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/targets/target_states.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/reminders/reminder_edits.dart';
import 'package:mem/features/routines/routine_edits.dart';

import 'states.dart';

final saveMem =
    Provider.autoDispose.family<Future<DateTime?>, int?>((ref, memId) => v(
          () async {
            final link = ref.keepAlive();
            try {
              final ((savedMemItems, _, _, memEntityV2), nextNotifyAt) =
                  await MemClient().save(
                ref.read(editingMemByMemIdProvider(memId)),
                ref.read(memItemsByMemIdProvider(memId)),
                null,
                ref
                    .read(memPrePostEntitiesByMemIdProvider(memId))
                    .value
                    ?.toList(),
                rates: ref.read(targetStateProvider(memId)).value?.toRates(),
                routine:
                    ref.read(routineEditsProvider.notifier).replacement(memId),
                reminders: ref.read(reminderEditsProvider.notifier).replacement(
                      memId,
                      ref.read(memByMemIdProvider(memId))?.reminders ??
                          const [],
                    ),
              );

              if (!ref.mounted) return nextNotifyAt;

              ref.read(routineEditsProvider.notifier).saved(memId);
              ref.read(reminderEditsProvider.notifier).saved(memId);
              ref.read(memEntitiesProvider.notifier).upsert([memEntityV2]);
              await ref
                  .read(parentMemIdsWithUndoneChildrenProvider.notifier)
                  .refresh();

              ref
                  .read(editingMemByMemIdProvider(memId).notifier)
                  .updatedBy(MemViewData.fromEntity(memEntityV2));

              ref.read(memItemsByMemIdProvider(memId).notifier).updatedBy(
                    List<MemItemEntityV1>.of(savedMemItems),
                  );

              return nextNotifyAt;
            } finally {
              link.close();
            }
          },
          memId,
        ));
