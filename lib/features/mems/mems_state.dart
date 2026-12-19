import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/acts_by_mem_id_and_day.dart';
import 'package:mem/features/logger/log_service.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mems/list/list_acts_period.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/date_time_ext.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/shared/entities_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mems_state.g.dart';

@Riverpod(keepAlive: true)
class MemEntities extends _$MemEntities
    with EntitiesStateMixinV1<MemEntity, int> {
  final _detailLoads = <int, Future<void>>{};
  final _latestActEpochs = <int, int>{};

  static const _initialLatestActEpoch = 0;

  @override
  Iterable<MemEntity> build() => v(() => []);

  @override
  Iterable<MemEntity> upsert(Iterable<MemEntity> entities) => super.upsert([
        for (final entity in entities)
          _keepingLoadedDueAt(_keepingLoadedParents(entity)),
      ]);

  Future<void> loadMemList({bool? archived, bool? done}) => v(
        () async {
          final epochsAtStart = Map<int, int>.of(_latestActEpochs);
          final mems = await MemRepository().ship(
            archived: archived,
            done: done,
            loadLatestAct: true,
          );

          upsert([
            for (final mem in mems) _keepingRefreshedAct(mem, epochsAtStart),
          ]);

          await loadRepeatedNotifications(mems.map((e) => e.id));
          await _refreshParentMemIdsWithUndoneChildren();
        },
        {
          'archived': archived,
          'done': done,
        },
      );

  Future<void> loadRepeatedNotifications(Iterable<int> memIds) => v(
        () async {
          await _upsertRepeatedNotifications(await _entitiesFor(memIds));
          await _writeUncomputedDueAt(memIds);
        },
        {'memIds': memIds},
      );

  Future<MemEntity?> loadByMemId(int memId) => v(
        () async {
          final epochsAtStart = Map<int, int>.of(_latestActEpochs);
          final mem = await _shipOne(
            MemRepository(),
            memId,
            loadLatestAct: true,
          );
          if (mem == null) return null;

          upsert([_keepingRefreshedAct(mem, epochsAtStart)]);

          return _entity(mem.id) ?? mem;
        },
        {'memId': memId},
      );

  Future<void> loadDetail(int memId) => v(
        () {
          final inFlight = _detailLoads[memId];
          if (inFlight != null) return inFlight;

          late final Future<void> future;
          future = _fetchDetail(memId).whenComplete(() {
            if (identical(_detailLoads[memId], future)) {
              _detailLoads.remove(memId);
            }
          });
          _detailLoads[memId] = future;
          return future;
        },
        {'memId': memId},
      );

  Future<void> refreshLatestActForMem(int memId) => v(
        () async {
          final epoch = _advanceLatestActEpoch(memId);
          final mem = await _shipOne(
            MemRepository(),
            memId,
            loadLatestAct: true,
          );
          if (mem == null) return;
          // 待っている間に次の refresh が進んでいれば、古い ship は棄てる
          if (_latestActEpoch(memId) != epoch) return;
          upsert([mem]);
          await _rewriteDueAt(memId, epoch);
        },
        {'memId': memId},
      );

  Future<void> removeMem(int memId, List<MemItemEntityV1> items) => v(
        () async {
          await MemClient().remove(memId);

          final removed = remove([memId]);
          await _refreshParentMemIdsWithUndoneChildren();
          for (final entity in removed) {
            ref
                .read(removedMemProvider(entity.id).notifier)
                .updatedBy(MemViewData.fromEntity(entity));
            ref
                .read(removedMemItemsProvider(entity.id).notifier)
                .updatedBy(items);
          }
        },
        {'memId': memId},
      );

  Future<void> undoRemove(int id) => v(
        () async {
          // ignore: avoid_manual_providers_as_generated_provider_dependency
          final removedMemDetail = ref.read(removedMemDetailProvider(id));

          if (removedMemDetail != null) {
            final (
              (
                _,
                undoneRemovedMemNotifications,
                undoneRemovedTarget,
                undoneRemovedMemPrePosts,
                undoneRemovedMemEntity,
              ),
              undoneRemovedMemEntityV2,
            ) = await MemClient().save(
              removedMemDetail.$1,
              removedMemDetail.$2,
              removedMemDetail.$3!,
              removedMemDetail.$4,
              removedMemDetail.$5,
              // undo: true,
            );

            upsert([undoneRemovedMemEntity]);
          }
        },
        {'id': id},
      );

  Future<void> doneMem(int memId) => v(
        () async {
          final doneMem = await MemClient().done(memId);

          upsert([doneMem]);
          await _refreshParentMemIdsWithUndoneChildren();
        },
        {'memId': memId},
      );

  Future<void> undoneMem(int memId) => v(
        () async {
          final undoneMem = await MemClient().undone(memId);

          upsert([undoneMem]);
          await _refreshParentMemIdsWithUndoneChildren();
        },
        {'memId': memId},
      );

  Future<void> archive(int? memId) => v(
        () async {
          final targetMem = state.singleWhereOrNull((e) => e.id == memId);

          if (targetMem == null) {
            return;
          }

          final archived = await MemClient().archive(targetMem);

          upsert([archived]);
          await _refreshParentMemIdsWithUndoneChildren();
        },
        {'memId': memId},
      );

  Future<void> unarchive(int? memId) => v(
        () async {
          final targetMem = state.singleWhereOrNull((e) => e.id == memId);

          if (targetMem == null) {
            return;
          }

          final unarchived = await MemClient().unarchive(targetMem);

          upsert([unarchived]);
          await _refreshParentMemIdsWithUndoneChildren();
        },
      );

  Future<List<MemEntity>> _entitiesFor(Iterable<int> memIds) async {
    final entities = <MemEntity>[];
    for (final memId in memIds) {
      final existing = _entity(memId);
      if (existing != null) {
        entities.add(existing);
        continue;
      }
      final shipped = await _shipOne(
        MemRepository(),
        memId,
        loadLatestAct: true,
      );
      if (shipped == null) continue;
      entities.add(shipped);
    }
    return entities;
  }

  Future<void> _upsertRepeatedNotifications(
    Iterable<MemEntity> entities,
  ) async {
    if (entities.isEmpty) return;
    final missingIds = [
      for (final entity in entities)
        // ship が既に載せている。loadMemList は直後に同じ id を渡すので取り直さない
        if (entity.repeatedNotifications == null) entity.id,
    ];
    final loaded = missingIds.isEmpty
        ? const <int, List<MemNotificationEntity>>{}
        : await MemRepository().repeatedNotificationsByMemId(missingIds);
    upsert([
      for (final entity in entities)
        entity.repeatedNotifications == null
            ? entity.updatedWith(
                // 行が無い id は未取得の null と分ける
                repeatedNotifications: () =>
                    loaded[entity.id] ?? const <MemNotificationEntity>[],
              )
            : entity,
    ]);
  }

  Future<MemEntity?> _shipOne(
    MemRepository repository,
    int memId, {
    bool loadLatestAct = false,
  }) async {
    final rows = await repository.ship(
      id: memId,
      loadLatestAct: loadLatestAct,
    );
    if (rows.isEmpty) return null;
    return rows.single;
  }

  Future<void> _fetchDetail(int memId) async {
    final epochsAtStart = Map<int, int>.of(_latestActEpochs);
    final repository = MemRepository();
    final mem = await _shipOne(
      repository,
      memId,
      loadLatestAct: true,
    );
    if (mem == null) {
      final cached = _entity(memId);
      if (cached != null && !cached.parentsLoaded) {
        upsert([cached.updatedWith(parentsLoaded: () => true)]);
      }
      return;
    }
    final parent = await repository.shipParentByMemId(memId);
    final children = await repository.shipChildrenByParentMemId(memId);

    final childIds = <int>{
      for (final child in children) child.memId,
    };
    final relatedIds = <int>{
      if (parent != null) parent.parentMemId,
      ...childIds,
    };
    final missing = <MemEntity>[];
    for (final id in relatedIds) {
      if (id == memId || _entity(id) != null) continue;
      final related = await _shipOne(
        repository,
        id,
        loadLatestAct: childIds.contains(id),
      );
      if (related == null) continue;
      missing.add(related);
    }
    final toInsert = [
      for (final entity in missing)
        if (_entity(entity.id) == null) entity,
    ];
    if (toInsert.isNotEmpty) {
      upsert(toInsert);
    }

    upsert([
      _keepingRefreshedAct(
        mem.updatedWith(
          parentsLoaded: () => true,
          parentMemId: () => parent?.parentMemId,
          childMemIds: () => [
            for (final child in children) child.memId,
          ],
        ),
        epochsAtStart,
      ),
    ]);
  }

  MemEntity? _entity(int id) {
    for (final entity in state) {
      if (entity.id == id) return entity;
    }
    return null;
  }

  int _epochIn(Map<int, int> epochs, int memId) =>
      epochs[memId] ?? _initialLatestActEpoch;

  int _latestActEpoch(int memId) => _epochIn(_latestActEpochs, memId);

  int _advanceLatestActEpoch(int memId) {
    final next = _latestActEpoch(memId) + 1;
    _latestActEpochs[memId] = next;
    return next;
  }

  // 先に始まった ship の act で、その後に refresh した act を戻さない
  MemEntity _keepingRefreshedAct(
    MemEntity shipped,
    Map<int, int> epochsAtStart,
  ) {
    final atStart = _epochIn(epochsAtStart, shipped.id);
    if (_latestActEpoch(shipped.id) == atStart) return shipped;
    final existing = _entity(shipped.id);
    if (existing == null) return shipped;
    return shipped.updatedWith(
      latestAct: () => existing.latestAct,
      scheduleAnchorAct: () => existing.scheduleAnchorAct,
    );
  }

  // 通知が未取得のあいだは書かない。計算済みは withDueAt が残す
  Future<void> _writeUncomputedDueAt(Iterable<int> memIds) async {
    final pending = [
      for (final id in memIds)
        if (_entity(id) case final entity?)
          if (!entity.dueAt.isComputed && entity.repeatedNotifications != null)
            entity,
    ];
    if (pending.isEmpty) return;

    final due = await _loadDueAt(pending);
    final written = [
      for (final entity in pending)
        if (_entity(entity.id) case final latest?)
          if (!latest.dueAt.isComputed && latest.repeatedNotifications != null)
            latest.withDueAt(
              due.startOfToday,
              acts: due.acts[latest.id] ?? const [],
            ),
    ];
    if (written.isEmpty) return;
    upsert(written);
  }

  // withDueAt は計算済みを残す。act のあとは取り直した回数で書き直す
  Future<void> _rewriteDueAt(int memId, int epoch) async {
    final entity = _entity(memId);
    if (entity == null || entity.repeatedNotifications == null) return;

    final due = await _loadDueAt([entity]);
    if (_latestActEpoch(memId) != epoch) return;
    final latest = _entity(memId);
    if (latest == null || latest.repeatedNotifications == null) return;
    upsert([
      latest.updatedWith(
        dueAt: () => Lazy.of(
          latest.dueAtFor(
            due.startOfToday,
            acts: due.acts[latest.id] ?? const [],
          ),
        ),
      ),
    ]);
  }

  Future<({DateTime startOfToday, Map<int, List<Act>> acts})> _loadDueAt(
    Iterable<MemEntity> entities,
  ) async {
    final now = DateTime.now();
    final startOfDay = ref.read(preferenceProvider(startOfDayKey));
    return (
      startOfToday: DateTimeExt.startOfToday(startOfDay, now),
      acts: await _actsByMemId(entities),
    );
  }

  Future<Map<int, List<Act>>> _actsByMemId(Iterable<MemEntity> entities) async {
    final ids = {for (final mem in entities) mem.id};
    final rows = await ActQueryService().fetchByMemIds(ids, null);
    final acts = {for (final id in ids) id: <Act>[]};
    for (final row in rows) {
      acts[row.memId]?.add(row.toDomain());
    }
    return acts;
  }

  // ship は DueAt を含まない。計算済みの DueAt を後から来た ship で消さない
  MemEntity _keepingLoadedDueAt(MemEntity shipped) {
    if (shipped.dueAt.isComputed) return shipped;
    final existing = _entity(shipped.id);
    final kept = existing?.dueAt;
    if (kept == null || !kept.isComputed) return shipped;
    return shipped.updatedWith(dueAt: () => kept);
  }

  // ship は親リンクを含まない。取得済みのリンクを後から来た ship で消さない
  MemEntity _keepingLoadedParents(MemEntity shipped) {
    if (shipped.parentsLoaded) return shipped;
    final existing = _entity(shipped.id);
    if (existing == null || !existing.parentsLoaded) return shipped;
    return shipped.updatedWith(
      parentsLoaded: () => true,
      parentMemId: () => existing.parentMemId,
      childMemIds: () => existing.childMemIds,
    );
  }

  Future<void> _refreshParentMemIdsWithUndoneChildren() =>
      ref.read(parentMemIdsWithUndoneChildrenProvider.notifier).refresh();
}

@riverpod
List<Act>? dueActs(Ref ref, int memId) => v(
      () {
        final mem = ref.watch(
          memEntitiesProvider.select(
            (mems) => mems.singleWhereOrNull((entity) => entity.id == memId),
          ),
        );
        if (mem == null) return const [];
        final rates = mem.progressRates;
        if (!rates.any((rate) => rate.periodUnit != PeriodUnit.all)) {
          return const [];
        }
        final startOfDay = ref.watch(preferenceProvider(startOfDayKey));
        final now = DateTime.now();
        final period = ListActsPeriod.of(
          target: mem.target,
          rates: rates,
          latestAct: mem.latestAct,
          scheduleAnchorAct: mem.scheduleAnchorAct,
          startOfDay: startOfDay,
          now: now,
        )?.period;
        final start = period?.start;
        final end = period?.end;
        if (start != null && end != null) {
          return ref
              .watch(actsByMemIdAndPeriodProvider(memId, start, end))
              .value;
        }
        final day =
            DateAndTime.from(now, timeOfDay: now).logicalDay(startOfDay);
        return ref
            .watch(
              actsByMemIdAndDayProvider(
                memId,
                DateTime(day.year, day.month, day.day),
              ),
            )
            .value;
      },
      {'memId': memId},
    );

@Riverpod(keepAlive: true)
class ParentMemIdsWithUndoneChildren extends _$ParentMemIdsWithUndoneChildren {
  @override
  Set<int> build() => const <int>{};

  Future<void> refresh() => v(
        () async {
          state = await MemRepository().shipParentMemIdsWithUndoneChildren();
        },
      );
}
