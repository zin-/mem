import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home_act_counter_mem_ids.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';

final homeActCounterMemIdsProvider = Provider<String>(
  (ref) => ref.watch(preferenceProvider(homeActCounterMemIdsKey)),
);

final homeActCounterMemsProvider = Provider.autoDispose<List<MemEntity>>(
  (ref) {
    ref.listen(loadMemListProvider, (_, __) {});

    final ids = HomeActCounterMemIds.of(
      ref.watch(homeActCounterMemIdsProvider),
    );
    final mems = [
      for (final mem in ref.watch(memEntitiesProvider))
        if (ids.shows(mem.id) && !mem.isArchived) mem,
    ]..sort((a, b) => a.id.compareTo(b.id));

    return v(
      () => mems,
      {
        'ids': ids.serialized,
        'mems': mems,
      },
    );
  },
);
