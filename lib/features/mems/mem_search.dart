import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';

Future<void> loadMemsForSearch(MemEntities cache) => v(
      () => cache.loadMemList(),
    );

List<MemEntity> cachedMemsMatching(
  Iterable<MemEntity> cache,
  bool Function(MemEntity mem) matches,
) =>
    [
      for (final mem in cache)
        if (matches(mem)) mem,
    ];
