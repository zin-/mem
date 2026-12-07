import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';

class ActiveMems {
  final List<MemEntity> active;
  final List<MemEntity> paused;

  ActiveMems._(this.active, this.paused);

  static ActiveMems? of(Iterable<MemEntity> mems) {
    final active = <({MemEntity mem, DateTime at})>[];
    final paused = <({MemEntity mem, DateTime at})>[];
    for (final mem in mems) {
      final latestAct = mem.latestAct;
      if (latestAct is ActiveAct) {
        active.add((mem: mem, at: latestAct.period!.start!));
      } else if (latestAct is PausedAct) {
        paused.add((mem: mem, at: latestAct.pausedAt!));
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

final activeMemsProvider = Provider.autoDispose<ActiveMems?>((ref) {
  ref.listen(loadMemListProvider, (_, __) {});

  final mems = ref.watch(memEntitiesProvider);
  return v(
    () => ActiveMems.of(mems),
    {'mems': mems},
  );
});
