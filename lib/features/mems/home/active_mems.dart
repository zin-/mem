import 'package:mem/features/acts/act.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'active_mems.g.dart';

class ActiveMems {
  final List<MemEntity> active;
  final List<MemEntity> paused;

  ActiveMems._(this.active, this.paused);

  Set<int> get memIds => {
        for (final mem in active) mem.id,
        for (final mem in paused) mem.id,
      };

  static ActiveMems? of(Iterable<Act> acts, Iterable<MemEntity> mems) {
    final memById = {for (final mem in mems) mem.id: mem};
    final active = <({MemEntity mem, DateTime at})>[];
    final paused = <({MemEntity mem, DateTime at})>[];
    // active と paused を一度の走査で分ける。並び時刻も同じ走査で取る
    // where にすると acts を二回歩く
    for (final act in acts) {
      if (!act.isActiveOrPaused) continue;
      final mem = memById[act.memId];
      if (mem == null || mem.doneAt != null) continue;
      final shown = mem.updatedWith(latestAct: () => act);
      if (act is ActiveAct) {
        active.add((mem: shown, at: act.period!.start!));
      } else if (act is PausedAct) {
        paused.add((mem: shown, at: act.pausedAt!));
      }
    }
    if (active.isEmpty && paused.isEmpty) {
      return null;
    }
    return ActiveMems._(
      _newestFirst(active),
      _newestFirst(paused),
    );
  }

  static List<MemEntity> _newestFirst(
    List<({MemEntity mem, DateTime at})> entries,
  ) {
    entries.sort((a, b) {
      final compared = b.at.compareTo(a.at);
      if (compared != 0) {
        return compared;
      }
      return a.mem.id.compareTo(b.mem.id);
    });
    return entries.map((entry) => entry.mem).toList();
  }
}

@riverpod
ActiveMems? activeMems(Ref ref) {
  ref.listen(loadMemListProvider, (_, __) {});

  final mems = ref.watch(memEntitiesProvider);
  return v(
    () => ActiveMems.of(
      [
        for (final mem in mems)
          if (mem.latestAct case final act?) act,
      ],
      mems,
    ),
    {'mems': mems},
  );
}
