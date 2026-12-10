import 'package:mem/features/mems/mem_entity.dart';

class MemsByDueAt {
  final List<MemEntity> mems;

  MemsByDueAt._(this.mems);

  static MemsByDueAt of(
    Iterable<MemEntity> mems, {
    required DateTime startOfToday,
    required Map<int, int> periodCountByMemId,
    required bool Function(DateTime dueAt) include,
  }) {
    final selected = <({MemEntity mem, DateTime dueAt})>[];
    for (final mem in mems) {
      if (mem.isArchived || mem.doneAt != null) {
        continue;
      }
      final dueAt = mem
          .dueAtFor(
            startOfToday,
            periodCount: periodCountByMemId[mem.id] ?? 0,
          )
          ?.at;
      if (dueAt == null || !include(dueAt)) {
        continue;
      }
      selected.add((mem: mem, dueAt: dueAt));
    }

    selected.sort((a, b) {
      final compared = a.dueAt.compareTo(b.dueAt);
      if (compared != 0) {
        return compared;
      }
      return a.mem.id.compareTo(b.mem.id);
    });

    return MemsByDueAt._(selected.map((entry) => entry.mem).toList());
  }
}
