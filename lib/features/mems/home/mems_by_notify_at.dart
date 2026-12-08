import 'package:mem/features/mems/mem_entity.dart';

class MemsByNotifyAt {
  final List<MemEntity> mems;

  MemsByNotifyAt._(this.mems);

  static MemsByNotifyAt of(
    Iterable<MemEntity> mems, {
    required DateTime startOfToday,
    required Map<int, int> periodCountByMemId,
    required bool Function(DateTime notifyAt) include,
  }) {
    final selected = <({MemEntity mem, DateTime notifyAt})>[];
    for (final mem in mems) {
      if (mem.isArchived || mem.doneAt != null) {
        continue;
      }
      final notifyAt = mem
          .notifyAt(
            startOfToday,
            periodCount: periodCountByMemId[mem.id] ?? 0,
          )
          ?.at;
      if (notifyAt == null || !include(notifyAt)) {
        continue;
      }
      selected.add((mem: mem, notifyAt: notifyAt));
    }

    selected.sort((a, b) {
      final compared = a.notifyAt.compareTo(b.notifyAt);
      if (compared != 0) {
        return compared;
      }
      return a.mem.id.compareTo(b.mem.id);
    });

    return MemsByNotifyAt._(selected.map((entry) => entry.mem).toList());
  }
}
