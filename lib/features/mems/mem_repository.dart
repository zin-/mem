import 'dart:math' as math;

import 'package:drift/drift.dart' as drift;
import 'package:mem/databases/child_fk_cascade.dart';
import 'package:mem/databases/database.dart' as drift_schema;
import 'package:mem/databases/table_definitions/mems.dart';
import 'package:mem/features/acts/act_entity.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_notifications/mem_notification_entity.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mem_preposts/mem_prepost.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/features/logger/log_service.dart';

part 'mem_repository_acts.dart';
part 'mem_repository_items.dart';
part 'mem_repository_notifications.dart';
part 'mem_repository_parents.dart';
part 'mem_repository_preposts.dart';
part 'mem_repository_rates.dart';

const _latestActPerMemChunkSize = 900;

class MemRepository extends DriftRepository
    with
        MemRepositoryActs,
        MemRepositoryItems,
        MemRepositoryNotifications,
        MemRepositoryParents,
        MemRepositoryPrePosts,
        MemRepositoryRates {
  Future<List<MemEntity>> ship({
    int? id,
    bool? archived,
    bool? done,
    int? offset,
    int? limit,
    bool loadLatestAct = false,
  }) =>
      v(
        () async {
          var query = driftDb.select(driftDb.mems);
          if (id != null) {
            query = query..where((t) => t.id.equals(id));
          }
          if (archived == true) {
            query = query..where((t) => t.archivedAt.isNotNull());
          } else if (archived == false) {
            query = query..where((t) => t.archivedAt.isNull());
          }
          if (done == true) {
            query = query..where((t) => t.doneAt.isNotNull());
          } else if (done == false) {
            query = query..where((t) => t.doneAt.isNull());
          }
          if (limit != null || offset != null) {
            query = query..limit(limit ?? 999999999, offset: offset ?? 0);
          }
          final rows = await query.get();
          final entities = await _attachItems(rows);

          if (!loadLatestAct || entities.isEmpty) {
            return entities;
          }
          return _attachLatestActs(entities);
        },
        {
          'id': id,
          'archived': archived,
          'done': done,
          'offset': offset,
          'limit': limit,
          'loadLatestAct': loadLatestAct,
        },
      );

  Future<MemEntity> shipById(
    int id, {
    bool loadLatestAct = false,
  }) =>
      v(
        () async {
          final rows = await ship(
            id: id,
            loadLatestAct: loadLatestAct,
          );
          return rows.single;
        },
        {'id': id, 'loadLatestAct': loadLatestAct},
      );

  Future<MemEntity> receive(
    Mem domain, {
    List<MemItem> items = const <MemItem>[],
    List<MemNotification> repeatedNotifications = const <MemNotification>[],
  }) =>
      v(
        () async {
          final inserted = await driftDb.into(driftDb.mems).insertReturning(
                convertIntoMemsInsertable(domain, DateTime.now()),
              );
          final savedItems = await _insertItems(inserted.id, items);
          final savedNotifications = await applyRepeatedNotifications(
            inserted.id,
            receiving: repeatedNotifications,
          );
          return MemEntity.fromTuple(inserted).updatedWith(
            items: () => savedItems,
            repeatedNotifications: savedNotifications == null
                ? null
                : () => savedNotifications,
          );
        },
        {
          'domain': domain,
          'items': items,
          'repeatedNotifications': repeatedNotifications,
        },
      );

  Future<MemEntity> replace(
    MemEntity entity, {
    List<MemItem> receivingItems = const <MemItem>[],
    List<MemNotification> receivingNotifications = const <MemNotification>[],
  }) =>
      v(
        () async {
          final updated = await (driftDb.update(driftDb.mems)
                ..where((t) => t.id.equals(entity.id)))
              .writeReturning(convertIntoMemsUpdateable(entity));
          var saved = MemEntity.fromTuple(updated.single);
          final touchItems =
              entity.items != null || receivingItems.isNotEmpty;
          final touchNotifications = entity.repeatedNotifications != null ||
              receivingNotifications.isNotEmpty;
          if (!touchItems && !touchNotifications) {
            return saved;
          }
          if (touchItems) {
            final savedItems = [
              if (entity.items != null)
                ...await _updateItems(saved.id, entity.items!),
              ...await _insertItems(saved.id, receivingItems),
            ];
            saved = saved.updatedWith(items: () => savedItems);
          }
          if (touchNotifications) {
            final savedNotifications = await applyRepeatedNotifications(
              saved.id,
              replacing: entity.repeatedNotifications,
              receiving: receivingNotifications,
            );
            saved = saved.updatedWith(
              repeatedNotifications: () => savedNotifications ?? const [],
            );
          }
          return saved;
        },
        {
          'entity': entity,
          'receivingItems': receivingItems,
          'receivingNotifications': receivingNotifications,
        },
      );

  Future<List<MemEntity>> waste({int? id}) => v(
        () async {
          var selectQuery = driftDb.select(driftDb.mems);
          if (id != null) {
            selectQuery = selectQuery..where((t) => t.id.equals(id));
          }
          final memIds = (await selectQuery.get()).map((r) => r.id).toList();
          await wasteChildRowsReferencingMemIds(driftDb, memIds);

          var deleteQuery = driftDb.delete(driftDb.mems);
          if (id != null) {
            deleteQuery = deleteQuery..where((t) => t.id.equals(id));
          }
          final deleted = await deleteQuery.goAndReturn();
          return deleted.map(MemEntity.fromTuple).toList();
        },
        {'id': id},
      );

  Future<List<MemEntity>> _attachItems(List<drift_schema.Mem> rows) async {
    if (rows.isEmpty) return [];
    final memIds = rows.map((row) => row.id);
    final itemsByMemId = await _itemsByMemId(memIds);
    final notificationsByMemId = await repeatedNotificationsByMemId(memIds);
    final prePostsBySourceMemId = await _prePostsBySourceMemId(memIds);
    final targetsByMemId = await _targetsByMemId(memIds);
    final ratesByMemId = await _amountsByMemId(memIds);
    return [
      for (final row in rows)
        MemEntity.fromTuple(
          row,
          children: {
            'mem_items': itemsByMemId[row.id] ?? const <MemItemEntity>[],
            'mem_repeated_notifications':
                notificationsByMemId[row.id] ?? const <MemNotificationEntity>[],
            'mem_preposts':
                prePostsBySourceMemId[row.id] ?? const <MemPrePostEntity>[],
            'target': targetsByMemId[row.id],
            'rates': ratesByMemId[row.id] ?? const <Rate>[],
          },
        ),
    ];
  }

  MemRepository._();

  factory MemRepository({MemRepository? mock}) {
    if (mock != null) {
      Singleton.override<MemRepository>(mock);
      return mock;
    }
    return Singleton.of(() => MemRepository._());
  }
}
