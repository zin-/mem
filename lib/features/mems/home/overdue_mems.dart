import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overdue_mems.g.dart';

@Riverpod()
class OverdueMems extends _$OverdueMems {
  @override
  List<MemEntity> build(DateAndTime now) => v(
        () {
          ref.listen(loadMemListProvider, (_, __) {});

          final mems = ref.watch(memEntitiesProvider);
          final excludeMemIds =
              ref.watch(activeMemsProvider)?.memIds ?? const <int>{};

          return MemsByDueAt.of(
            mems.where((mem) => !excludeMemIds.contains(mem.id)),
            include: (dueAt) => dueAt.isBefore(now),
          ).mems;
        },
        {"now": now},
      );
}
