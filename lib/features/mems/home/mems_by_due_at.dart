import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mems_by_due_at.g.dart';

@Riverpod()
class MemsByDueAt extends _$MemsByDueAt {
  @override
  List<MemEntity> build() => v(() {
        ref.listen(loadMemListProvider, (_, __) {});

        return _selected(
          ref.watch(memEntitiesProvider),
          include: (_) => true,
        );
      });

  static ({List<MemEntity> mems}) of(
    Iterable<MemEntity> mems, {
    required bool Function(DateTime dueAt) include,
  }) =>
      (mems: _selected(mems, include: include));

  static List<MemEntity> _selected(
    Iterable<MemEntity> mems, {
    required bool Function(DateTime dueAt) include,
  }) {
    final selected = <({MemEntity mem, DateTime dueAt})>[];
    for (final mem in mems) {
      if (mem.isArchived || mem.doneAt != null) {
        continue;
      }
      final dueAt = mem.computedDueAt?.at;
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

    return selected.map((entry) => entry.mem).toList();
  }
}
