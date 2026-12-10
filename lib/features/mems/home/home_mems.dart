import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';

typedef SelectHomeMems = List<MemEntity> Function(
  Iterable<MemEntity> mems, {
  required DateTime now,
  Set<int> excludeMemIds,
});

class HomeMems {
  final Ref _ref;

  HomeMems._(this._ref);

  static List<MemEntity> of(Ref ref, SelectHomeMems select) =>
      HomeMems._(ref)._mems(select);

  List<MemEntity> _mems(SelectHomeMems select) {
    _ref.listen(loadMemListProvider, (_, __) {});

    final mems = _ref.watch(memEntitiesProvider);
    final excludeMemIds =
        _ref.watch(activeMemsProvider)?.memIds ?? const <int>{};

    return v(
      () => select(
        mems,
        now: DateTime.now(),
        excludeMemIds: excludeMemIds,
      ),
      {
        'mems': mems,
        'excludeMemIds': excludeMemIds,
      },
    );
  }
}
