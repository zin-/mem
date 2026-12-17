import 'dart:math' as math;

import 'package:drift/drift.dart' as drift;
import 'package:material_ui/material_ui.dart';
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
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_entity.dart';
import 'package:mem/framework/date_and_time/time_of_day.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/features/logger/log_service.dart';

part 'mem_repository_acts.dart';
part 'mem_repository_items.dart';
part 'mem_repository_notifications.dart';
part 'mem_repository_parents.dart';
part 'mem_repository_preposts.dart';
part 'mem_repository_rates.dart';
part 'mem_repository_reminders.dart';
part 'mem_repository_routines.dart';

const _latestActPerMemChunkSize = 900;

class MemRepository extends DriftRepository
    with
        MemRepositoryActs,
        MemRepositoryItems,
        MemRepositoryNotifications,
        MemRepositoryParents,
        MemRepositoryPrePosts,
        MemRepositoryRates,
        MemRepositoryReminders,
        MemRepositoryRoutines {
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
    Routine? Function()? routine,
    Iterable<Reminder>? reminders,
  }) =>
      v(
        () async {
          final inserted = await driftDb.into(driftDb.mems).insertReturning(
                convertIntoMemsInsertable(domain, DateTime.now()),
              );
          final savedItems = await _insertItems(inserted.id, items);
          var saved = await applyRepeatedNotifications(
            MemEntity.fromTuple(inserted).updatedWith(
              items: () => savedItems,
            ),
            receiving: repeatedNotifications,
          );
          // 新しい Mem に残す行は無い
          if (routine != null) {
            saved = await _storeRoutine(saved, routine);
          }
          if (reminders == null) return saved;
          return _storeReminders(saved, reminders);
        },
        {
          'domain': domain,
          'items': items,
          'repeatedNotifications': repeatedNotifications,
          'routine': routine,
          'reminders': reminders,
        },
      );

  Future<MemEntity> replace(
    MemEntity entity, {
    List<MemItem> receivingItems = const <MemItem>[],
    List<MemNotification> receivingNotifications = const <MemNotification>[],
    Routine? Function()? routine,
    Iterable<Reminder>? reminders,
  }) =>
      v(
        () async {
          final updated = await (driftDb.update(driftDb.mems)
                ..where((t) => t.id.equals(entity.id)))
              .writeReturning(convertIntoMemsUpdateable(entity));
          var saved = MemEntity.fromTuple(updated.single);
          if (entity.items != null || receivingItems.isNotEmpty) {
            final savedItems = [
              if (entity.items != null)
                ...await _updateItems(saved.id, entity.items!),
              ...await _insertItems(saved.id, receivingItems),
            ];
            saved = saved.updatedWith(items: () => savedItems);
          }
          var notified = await applyRepeatedNotifications(
            saved,
            replacing: entity.repeatedNotifications,
            receiving: receivingNotifications,
          );
          // 渡さない更新は今の行を残し、戻り値にその Routine を載せる
          if (routine == null) {
            final stored = (await _routinesByMemId([notified.id]))[notified.id];
            notified = notified.updatedWith(routine: () => stored);
          } else {
            notified = await _storeRoutine(notified, routine);
          }
          // 渡さない更新は今の行を残し、戻り値にその Reminder を載せる
          if (reminders == null) {
            final stored =
                (await _remindersByMemId([notified.id]))[notified.id] ??
                    const <Reminder>[];
            return notified.updatedWith(reminders: () => stored);
          }
          return _storeReminders(notified, reminders);
        },
        {
          'entity': entity,
          'receivingItems': receivingItems,
          'receivingNotifications': receivingNotifications,
          'routine': routine,
          'reminders': reminders,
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
    final routinesByMemId = await _routinesByMemId(memIds);
    final remindersByMemId = await _remindersByMemId(memIds);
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
            'routine': routinesByMemId[row.id],
            'reminders': remindersByMemId[row.id] ?? const <Reminder>[],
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
