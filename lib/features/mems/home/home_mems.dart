import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/home/active_mems.dart';
import 'package:mem/features/mems/list/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';

typedef SelectHomeMems = List<MemEntity> Function(
  Iterable<MemEntity> mems, {
  required DateTime now,
  required DateTime startOfToday,
  Map<int, int> periodCountByMemId,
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
    final periodCountByMemId =
        _ref.watch(listPeriodCountByMemIdProvider).value ?? const {};
    final startOfToday = DateTimeExt.startOfToday(
      _ref.watch(preferenceProvider(startOfDayKey)),
    );
    final excludeMemIds =
        _ref.watch(activeMemsProvider)?.memIds ?? const <int>{};

    return v(
      () => select(
        mems,
        now: DateTime.now(),
        startOfToday: startOfToday,
        periodCountByMemId: periodCountByMemId,
        excludeMemIds: excludeMemIds,
      ),
      {
        'mems': mems,
        'startOfToday': startOfToday,
        'periodCountByMemId': periodCountByMemId,
        'excludeMemIds': excludeMemIds,
      },
    );
  }
}
