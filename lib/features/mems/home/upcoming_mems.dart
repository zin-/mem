import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/habitual_mems.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

const _upcomingMemsCount = 3;

final upcomingMemsProvider = Provider.autoDispose<List<MemEntity>>(
  (ref) => _homeMems(ref, upcomingMems),
);

final nextDayMemsProvider = Provider.autoDispose<List<MemEntity>>((ref) {
  final shownHabitualMemIds = {
    for (final habitual in ref.watch(shownHabitualMemsProvider))
      habitual.mem.id,
  };
  return _homeMems(
    ref,
    nextDayMems,
    extraExcludeMemIds: shownHabitualMemIds,
  );
});

List<MemEntity> _homeMems(
  Ref ref,
  List<MemEntity> Function(
    Iterable<MemEntity> mems, {
    required DateTime now,
    required TimeOfDay startOfDay,
    Set<int> excludeMemIds,
  }) select, {
  Set<int> extraExcludeMemIds = const {},
}) {
  final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
  final mems = ref.watch(memsByDueAtProvider);
  final excludeMemIds = {
    ...ref.watch(activeMemsProvider)?.memIds ?? const <int>{},
    ...extraExcludeMemIds,
  };
  final now = DateTime.now();
  return v(
    () => select(
      mems,
      now: now,
      startOfDay: startOfDay,
      excludeMemIds: excludeMemIds,
    ),
    {
      'mems': mems,
      'excludeMemIds': excludeMemIds,
    },
  );
}

List<MemEntity> upcomingMems(
  Iterable<MemEntity> mems, {
  required DateTime now,
  required TimeOfDay startOfDay,
  Set<int> excludeMemIds = const {},
}) =>
    _MemsByDay.of(
      mems,
      now: now,
      startOfDay: startOfDay,
      excludeMemIds: excludeMemIds,
    ).today;

List<MemEntity> nextDayMems(
  Iterable<MemEntity> mems, {
  required DateTime now,
  required TimeOfDay startOfDay,
  Set<int> excludeMemIds = const {},
}) {
  final days = _MemsByDay.of(
    mems,
    now: now,
    startOfDay: startOfDay,
    excludeMemIds: excludeMemIds,
  );
  if (days.today.isNotEmpty) return const [];
  return days.afterToday;
}

class _MemsByDay {
  final List<MemEntity> today;
  final List<MemEntity> afterToday;

  _MemsByDay._(this.today, this.afterToday);

  static _MemsByDay of(
    Iterable<MemEntity> mems, {
    required DateTime now,
    required TimeOfDay startOfDay,
    required Set<int> excludeMemIds,
  }) {
    final startOfToday = DateTimeExt.startOfToday(startOfDay, now);
    final today = DateAndTime(
      startOfToday.year,
      startOfToday.month,
      startOfToday.day,
    );
    final todayMems = <MemEntity>[];
    final laterMems = <MemEntity>[];
    for (final mem in mems) {
      if (excludeMemIds.contains(mem.id)) continue;
      if (mem.hasLessThanRate) continue;
      final section = mem.memListSectionDate(startOfToday);
      if (section == null) continue;
      final compared = section.compareTo(today);
      if (compared == 0) {
        todayMems.add(mem);
      } else if (compared > 0) {
        laterMems.add(mem);
      }
    }

    return _MemsByDay._(
      _soonest(todayMems, now),
      _soonest(laterMems, now),
    );
  }

  static List<MemEntity> _soonest(Iterable<MemEntity> mems, DateTime now) => [
        for (final mem in mems)
          if (!(mem.computedDueAt?.at.isBefore(now) ?? true)) mem,
      ].take(_upcomingMemsCount).toList();
}
