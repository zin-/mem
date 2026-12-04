import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/view/list_value_state_notifier.dart';
import 'package:mem/framework/view/value_state_notifier.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/count_period.dart';
import 'package:mem/features/mems/list/filter_value.dart';
import 'package:mem/features/mems/list/list_period_count.dart';
import 'package:mem/features/mems/today_act_count.dart';
import 'package:mem/features/targets/notify_rate.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'states.g.dart';

@riverpod
class MemListFilterState extends _$MemListFilterState {
  @override
  MemListFilterValue build() => v(() => const MemListFilterValue());

  MemListFilterValue updatedBy(MemListFilterValue value) => v(
        () => state = value,
        {'current': state, 'updating': value},
      );
}

final _filteredMemsProvider = StateNotifierProvider.autoDispose<
    ListValueStateNotifier<MemEntity>, List<MemEntity>>(
  (ref) {
    final savedMemEntities = ref.watch(memEntitiesProvider);
    final filter = ref.watch(memListFilterStateProvider);
    final searchText = ref.watch(searchTextProvider);

    bool matchesSearch(MemEntity mem, String text) {
      if (mem.name.contains(text)) {
        return true;
      }
      final items = mem.items;
      if (items == null) {
        return false;
      }
      return items.any(
        (item) => item.type == MemItemType.memo && item.value.contains(text),
      );
    }

    return ListValueStateNotifier(
      v(
        () => savedMemEntities.where((mem) {
          if (searchText == null || searchText.isEmpty) {
            return filter.matches(mem);
          }
          return matchesSearch(mem, searchText);
        }).toList(),
        {
          'savedMemEntities': savedMemEntities,
          'filter': filter,
          'searchText': searchText,
        },
      ),
    );
  },
);

final loadMemListProvider = FutureProvider.autoDispose<void>((ref) {
  final filter = ref.watch(memListFilterStateProvider);
  final searchOpen =
      ref.watch(searchTextProvider.select((text) => text != null));

  return v(
    () => ref.read(memEntitiesProvider.notifier).loadMemList(
          archived: searchOpen ? null : filter.archived,
          done: searchOpen ? null : filter.done,
        ),
    {
      'filter': filter,
      'searchOpen': searchOpen,
    },
  );
});

@Riverpod()
class MemList extends _$MemList {
  @override
  List<MemEntity> build() => d(() => []);
}

final listPeriodCountByMemIdProvider =
    FutureProvider.autoDispose<Map<int, int>>((ref) {
  final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
  final now = DateTime.now();

  final mems = ref.watch(memEntitiesProvider);

  final service = ActQueryService();
  return () async {
    final counts = await service.listPeriodCountsByMemId(
      mems: mems.map((mem) {
        final target = mem.target;
        return (
          id: mem.id,
          target: target,
          period: target == null
              ? null
              : ListPeriodCount.period(
                  target: target,
                  latestAct: mem.latestAct,
                  scheduleAnchorAct: mem.scheduleAnchorAct,
                  startOfDay: startOfDay,
                  now: now,
                ),
        );
      }),
    );
    for (final mem in mems) {
      if (counts.containsKey(mem.id)) continue;
      final period = NotifyRate.of(mem.rates).dailyCount != null
          ? TodayActCount.period(now, startOfDay)
          : CountPeriod.of(
              rates: mem.rates,
              latestAct: mem.latestAct,
              scheduleAnchorAct: mem.scheduleAnchorAct,
              startOfDay: startOfDay,
              now: now,
            )?.period;
      if (period == null) continue;
      counts[mem.id] = await service.countByMemIdAndPeriod(mem.id, period);
    }
    return counts;
  }();
});

int compareMemListEntries(
  MemEntity a,
  MemEntity b, {
  required DateTime startOfToday,
  required Iterable<SavedMemNotificationEntityV1> savedMemNotifications,
  Map<int, int> periodCountByMemId = const {},
}) {
  final latestActOfA = a.latestAct;
  final latestActOfB = b.latestAct;

  final comparedActState = (latestActOfA?.state ?? ActState.finished)
      .index
      .compareTo((latestActOfB?.state ?? ActState.finished).index);
  if (comparedActState != 0) {
    return comparedActState;
  } else if (latestActOfA is ActiveAct && latestActOfB is ActiveAct) {
    return latestActOfB.period!.start!.compareTo(latestActOfA.period!.start!);
  } else if (latestActOfA is PausedAct && latestActOfB is PausedAct) {
    return latestActOfB.pausedAt!.compareTo(latestActOfA.pausedAt!);
  }

  if ((a.archivedAt != null) != (b.archivedAt != null)) {
    return a.archivedAt != null ? 1 : -1;
  }

  if ((a.doneAt != null) != (b.doneAt != null)) {
    return a.doneAt != null ? 1 : -1;
  }

  final memNotificationsOfA =
      savedMemNotifications.where((e) => e.value.memId == a.id);
  final memNotificationsOfB =
      savedMemNotifications.where((e) => e.value.memId == b.id);

  final timeOfThis = a
      .toDomain()
      .memListAt(
        startOfToday,
        memNotificationsOfA.map((e) => e.value),
        target: a.target,
        rates: a.rates,
        periodCount: periodCountByMemId[a.id] ?? 0,
      )
      ?.at;
  final timeOfOther = b
      .toDomain()
      .memListAt(
        startOfToday,
        memNotificationsOfB.map((e) => e.value),
        target: b.target,
        rates: b.rates,
        periodCount: periodCountByMemId[b.id] ?? 0,
      )
      ?.at;

  if (timeOfThis != null || timeOfOther != null) {
    if (timeOfThis == null) {
      return 1;
    } else if (timeOfOther == null) {
      return -1;
    } else {
      return timeOfThis.compareTo(timeOfOther);
    }
  }

  final thisHasAfterActStarted =
      memNotificationsOfA.where((e) => e.value.isAfterActStarted()).isNotEmpty;
  final otherHasAfterActStarted =
      memNotificationsOfB.where((e) => e.value.isAfterActStarted()).isNotEmpty;
  if (thisHasAfterActStarted != otherHasAfterActStarted) {
    return thisHasAfterActStarted ? -1 : 1;
  }

  return a.id.compareTo(b.id);
}

final memListProviderV1 = StateNotifierProvider.autoDispose<
    ValueStateNotifier<List<MemEntity>>, List<MemEntity>>((ref) {
  ref.listen(loadMemListProvider, (_, __) {});

  final filtered = ref.watch(_filteredMemsProvider);
  final savedMemNotifications = ref.watch(savedMemNotificationsProvider);
  final periodCountByMemId =
      ref.watch(listPeriodCountByMemIdProvider).value ?? const {};

  final startOfToday = DateTimeExt.startOfToday(
    ref.watch(preferenceProvider(startOfDayKey)),
  );

  return ValueStateNotifier(
    v(
      () => filtered
          .sorted(
            (a, b) => compareMemListEntries(
              a,
              b,
              startOfToday: startOfToday,
              savedMemNotifications: savedMemNotifications,
              periodCountByMemId: periodCountByMemId,
            ),
          )
          .toList(),
      {
        'filtered': filtered,
        'savedMemNotifications': savedMemNotifications,
        'periodCountByMemId': periodCountByMemId,
      },
    ),
  );
});

final savedMemNotificationsProvider = StateNotifierProvider.autoDispose<
    ListValueStateNotifier<SavedMemNotificationEntityV1>,
    List<SavedMemNotificationEntityV1>>(
  (ref) => v(
    () => ListValueStateNotifier(
      ref.watch(
        memNotificationsProvider.select(
          (v) => v.whereType<SavedMemNotificationEntityV1>().toList(),
        ),
      ),
      initializer: (current, notifier) => v(
        () async {
          if (current.isEmpty) {
            await upsertSavedMemNotifications(
              ref,
              memIdsIn: ref.read(memEntitiesProvider).map((e) => e.id),
            );
          }
        },
        {'current': current},
      ),
    ),
  ),
);

final searchTextProvider =
    StateNotifierProvider.autoDispose<ValueStateNotifier<String?>, String?>(
  (ref) => ValueStateNotifier(null),
);
