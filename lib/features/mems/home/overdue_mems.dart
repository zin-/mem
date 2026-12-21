import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';

class OverdueMems {
  final List<MemEntity> mems;

  OverdueMems._(this.mems);

  static OverdueMems of(
    Iterable<MemEntity> mems, {
    required DateTime now,
    Set<int> excludeMemIds = const {},
  }) =>
      OverdueMems._(
        MemsByDueAt.of(
          mems.where((mem) => !excludeMemIds.contains(mem.id)),
          include: (dueAt) => dueAt.isBefore(now),
        ).mems,
      );
}

final overdueMemsProvider = Provider.autoDispose<List<MemEntity>>((ref) {
  ref.listen(loadMemListProvider, (_, __) {});

  final mems = ref.watch(memEntitiesProvider);
  final excludeMemIds =
      ref.watch(activeMemsProvider)?.memIds ?? const <int>{};

  return v(
    () => OverdueMems.of(
      mems,
      now: DateTime.now(),
      excludeMemIds: excludeMemIds,
    ).mems,
    {
      'mems': mems,
      'excludeMemIds': excludeMemIds,
    },
  );
});
