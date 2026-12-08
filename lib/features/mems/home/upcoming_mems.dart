import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/mems/home/home_mems.dart';
import 'package:mem/features/mems/home/mems_by_notify_at.dart';
import 'package:mem/features/mems/mem_entity.dart';

const _upcomingMemsCount = 3;

final upcomingMemsProvider = Provider.autoDispose<List<MemEntity>>(
  (ref) => HomeMems.of(ref, upcomingMems),
);

List<MemEntity> upcomingMems(
  Iterable<MemEntity> mems, {
  required DateTime now,
  required DateTime startOfToday,
  Map<int, int> periodCountByMemId = const {},
  Set<int> excludeMemIds = const {},
}) =>
    MemsByNotifyAt.of(
      mems.where((mem) => !excludeMemIds.contains(mem.id)),
      startOfToday: startOfToday,
      periodCountByMemId: periodCountByMemId,
      include: (notifyAt) => !notifyAt.isBefore(now),
    ).mems.take(_upcomingMemsCount).toList();
