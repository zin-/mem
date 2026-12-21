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

final homeActCounterMemsProvider = Provider.autoDispose<List<MemEntity>>(
  (ref) {
    ref.listen(loadMemListProvider, (_, __) {});

    final serialized = ref.watch(preferenceProvider(homeActCounterMemIdsKey));
    final ids = HomeActCounterMemIds.of(serialized);
    final source = [...ref.watch(memEntitiesProvider)];
    // ignore: avoid_print
    print({
      'providerSerialized': serialized,
      'providerMemIds': [for (final mem in source) mem.id],
    });
    final mems = [
      for (final mem in source)
        if (ids.shows(mem.id) && !mem.isArchived) mem,
    ]..sort(compareMemListEntries);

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
