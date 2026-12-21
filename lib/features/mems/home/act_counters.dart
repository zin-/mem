import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home_act_counter_mem_ids.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/today_act_count.dart';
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

final homeActCounterDayCountByMemIdProvider =
    FutureProvider.autoDispose<Map<int, int>>((ref) {
  final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
  final mems = ref.watch(homeActCounterMemsProvider);
  final period = TodayActCount.period(DateTime.now(), startOfDay);

  return v(
    () async {
      final counts = <int, int>{};
      for (final mem in mems) {
        counts[mem.id] = await ActQueryService().countByMemIdAndPeriod(
          mem.id,
          period,
        );
      }
      return counts;
    },
    {
      'mems': mems,
      'period': period,
    },
  );
});
