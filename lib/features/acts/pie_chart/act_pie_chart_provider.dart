import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_amount.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/mem_act_breakdown.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_and_time_period.dart';
import 'package:mem/framework/date_and_time/period.dart';

class ActPieChartLoad {
  final MemActBreakdown breakdown;
  final Map<int, String> nameByMemId;

  ActPieChartLoad._(this.breakdown, this.nameByMemId);

  static ActPieChartLoad of({
    required MemActBreakdown breakdown,
    required Map<int, String> nameByMemId,
  }) =>
      ActPieChartLoad._(breakdown, nameByMemId);

  static Future<ActPieChartLoad> _load(
    int memId,
    DateAndTimePeriod? period,
  ) async {
    final childIdsByParentId = await _childIdsByParentId(memId);
    final memIds = <int>{
      memId,
      for (final ids in childIdsByParentId.values) ...ids,
    };
    // Period.all の toPeriod は null。null は全期間の Act
    final entities = await ActQueryService().fetchByMemIds(memIds, period);
    final actsByMemId = <int, List<Act>>{};
    for (final entity in entities) {
      final act = entity.toDomain();
      (actsByMemId[act.memId] ??= <Act>[]).add(act);
    }

    List<Act> actsOf(int id) => actsByMemId[id] ?? const <Act>[];

    final breakdown = MemActBreakdown.of(
      memId: memId,
      childIdsByParentId: childIdsByParentId,
      counts: [
        for (final id in memIds) ActCount(memId: id, acts: actsOf(id)),
      ],
      durations: [
        for (final id in memIds) ActDuration(memId: id, acts: actsOf(id)),
      ],
    );
    if (breakdown == null) {
      throw StateError('act amounts repeat a mem id');
    }

    final nameByMemId = <int, String>{};
    final own = await MemRepository().shipById(memId);
    nameByMemId[own.id] = own.name;
    // 扇に出るのは自分と直下の子だけ。孫の名前は要らない
    for (final childId in childIdsByParentId[memId] ?? const <int>[]) {
      final child = await MemRepository().shipById(childId);
      nameByMemId[child.id] = child.name;
    }

    return ActPieChartLoad.of(
      breakdown: breakdown,
      nameByMemId: nameByMemId,
    );
  }

  static Future<Map<int, List<int>>> _childIdsByParentId(int rootId) async {
    final childIdsByParentId = <int, List<int>>{};
    final seen = <int>{rootId};

    Future<void> walk(int parentId) async {
      final children =
          await MemRepository().shipChildrenByParentMemId(parentId);
      final childIds = <int>[];
      for (final child in children) {
        // 見た id は子に足さない。循環すると辿りが終わらない
        if (!seen.add(child.memId)) continue;
        childIds.add(child.memId);
      }
      if (childIds.isNotEmpty) {
        childIdsByParentId[parentId] = childIds;
      }
      for (final childId in childIds) {
        await walk(childId);
      }
    }

    await walk(rootId);
    return childIdsByParentId;
  }
}

final actPieChartProvider = FutureProvider.autoDispose
    .family<ActPieChartLoad, ({int memId, Period period, int offset})>(
  (ref, query) => v(
    () => ActPieChartLoad._load(
      query.memId,
      query.period.toPeriod(
        DateAndTime.now(),
        ref.watch(preferenceProvider(startOfDayKey)),
        offset: query.offset,
      ),
    ),
    {
      'memId': query.memId,
      'period': query.period,
      'offset': query.offset,
    },
  ),
);
