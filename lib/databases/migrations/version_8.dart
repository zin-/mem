import 'package:drift/drift.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart'
    show MemNotificationType;
import 'package:mem/features/reminders/reminder.dart' show ReminderKind;

// afterActStarted を reminders へ移した版
const schemaVersionWithReminders = 8;

Future<void> migrate7To8(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from >= schemaVersionWithReminders || to < schemaVersionWithReminders) {
    return;
  }
  await m.createTable(db.reminders);
  await _copyAfterActStarted(db);
}

Future<void> _copyAfterActStarted(AppDatabase db) async {
  final notifications = await db.select(db.memRepeatedNotifications).get();
  final byMem = <int, List<MemRepeatedNotification>>{};
  for (final notification in notifications) {
    if (notification.type != MemNotificationType.afterActStarted.name) {
      continue;
    }
    (byMem[notification.memId] ??= []).add(notification);
  }

  for (final entry in byMem.entries) {
    final rows = entry.value..sort((a, b) => a.id.compareTo(b.id));
    // Mem と種類で一意。先に保存された開始後を残す
    final kept = rows.first;
    await db.into(db.reminders).insert(
          RemindersCompanion.insert(
            memId: entry.key,
            kind: ReminderKind.afterActStarted.name,
            seconds: kept.timeOfDaySeconds,
            message: kept.message,
            createdAt: kept.createdAt,
            updatedAt: Value(kept.updatedAt),
            archivedAt: Value(kept.archivedAt),
          ),
        );
  }

  await (db.delete(db.memRepeatedNotifications)
        ..where(
          (row) => row.type.equals(MemNotificationType.afterActStarted.name),
        ))
      .go();
}

Future<void> migrate8To7(
  AppDatabase db,
  Migrator m,
  int from,
  int to,
) async {
  if (from <= to ||
      from < schemaVersionWithReminders ||
      to >= schemaVersionWithReminders) {
    return;
  }
  await _restoreAfterActStarted(db);
  await m.drop(db.reminders);
}

Future<void> _restoreAfterActStarted(AppDatabase db) async {
  final reminders = await db.select(db.reminders).get();
  for (final reminder in reminders) {
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: reminder.memId,
            type: MemNotificationType.afterActStarted.name,
            timeOfDaySeconds: reminder.seconds,
            message: reminder.message,
            createdAt: reminder.createdAt,
            updatedAt: Value(reminder.updatedAt),
            archivedAt: Value(reminder.archivedAt),
          ),
        );
  }
}
