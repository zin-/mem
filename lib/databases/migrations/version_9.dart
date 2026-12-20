import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';

// 空になった mem_repeated_notifications を落とす版
const schemaVersionWithoutRepeatedNotifications = 9;

Future<void> migrate8To9(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from >= schemaVersionWithoutRepeatedNotifications ||
      to < schemaVersionWithoutRepeatedNotifications) {
    return;
  }
  await m.drop(db.memRepeatedNotifications);
}

Future<void> migrate9To8(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from <= to ||
      from < schemaVersionWithoutRepeatedNotifications ||
      to >= schemaVersionWithoutRepeatedNotifications) {
    return;
  }
  await m.createTable(db.memRepeatedNotifications);
}
