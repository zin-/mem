import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';

const cascadeChunkSize = 900;

Future<void> wasteChildRowsReferencingMemIds(
  AppDatabase db,
  List<int> memIds,
) async {
  if (memIds.isEmpty) return;

  Future<bool> tableExists(TableInfo table) async {
    final rows = await db.customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(table.actualTableName)],
    ).get();
    return rows.isNotEmpty;
  }

  // schema 6 で targets を削除し、その役割は rates に委譲された
  // もし残っている場合にはdeleteの対象とするため、確認する
  final targetsRemain = await tableExists(db.targets);
  // schema 9 で mem_repeated_notifications を削除した。残っているときだけ消す
  final repeatedNotificationsRemain =
      await tableExists(db.memRepeatedNotifications);

  for (var i = 0; i < memIds.length; i += cascadeChunkSize) {
    final chunk = memIds.sublist(
      i,
      math.min(i + cascadeChunkSize, memIds.length),
    );
    await (db.delete(db.memItems)..where((t) => t.memId.isIn(chunk))).go();
    await (db.delete(db.acts)..where((t) => t.memId.isIn(chunk))).go();
    if (repeatedNotificationsRemain) {
      await (db.delete(db.memRepeatedNotifications)
            ..where((t) => t.memId.isIn(chunk)))
          .go();
    }
    await (db.delete(db.rates)..where((t) => t.memId.isIn(chunk))).go();
    await (db.delete(db.routines)..where((t) => t.memId.isIn(chunk))).go();
    await (db.delete(db.reminders)..where((t) => t.memId.isIn(chunk))).go();
    if (targetsRemain) {
      await (db.delete(db.targets)..where((t) => t.memId.isIn(chunk))).go();
    }
    await (db.delete(db.memPrePosts)
          ..where(
            (t) => t.sourceMemId.isIn(chunk) | t.targetMemId.isIn(chunk),
          ))
        .go();
    await (db.delete(db.memParents)
          ..where(
            (t) => t.memId.isIn(chunk) | t.parentMemId.isIn(chunk),
          ))
        .go();
  }
}
