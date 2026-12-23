import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/home/mems_by_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overdue_mems.g.dart';

@Riverpod()
class OverdueMems extends _$OverdueMems {
  @override
  List<MemEntity> build(DateAndTime now) => v(
        () {
          final mems = ref.watch(memsByDueAtProvider);
          final excludeMemIds =
              ref.watch(activeMemsProvider)?.memIds ?? const <int>{};

          return [
            for (final mem in mems)
              if (!excludeMemIds.contains(mem.id) &&
                  !mem.hasLessThanRate &&
                  (mem.computedDueAt?.at.isBefore(now) ?? false))
                mem,
          ];
        },
        {"now": now},
      );
}
