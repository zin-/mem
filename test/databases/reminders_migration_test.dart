import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/databases/migrations/version_8.dart';
import 'package:mem/databases/migrations/version_9.dart'
    show schemaVersionWithoutRepeatedNotifications;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/reminders/reminder.dart' show ReminderKind;
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;

// reminders へ移す schema。その直前は afterActStarted がまだ通知にある
const _schemaBeforeReminders = schemaVersionWithReminders - 1;

// 種類が違う。一意は Mem だけではなく、種類との組
const _otherKind = 'later';

void main() {
  test(
    'reminders columns follow kind, seconds, message, one row per mem and kind',
    () async {
      final db = AppDatabase.memory();
      await Migrator(db).createAll();
      final info = await db.customSelect('PRAGMA table_info(reminders)').get();
      // BaseColumns と id は他の表と同じ位置。続けて種類、秒、文言。mem_id は rates と同じく末尾
      expect(
        info.map((row) => row.read<String>('name')),
        [
          'created_at',
          'updated_at',
          'archived_at',
          'id',
          'kind',
          'seconds',
          'message',
          'mem_id',
        ],
      );
      int notNullOf(String name) => info
          .singleWhere((row) => row.read<String>('name') == name)
          .read<int>('notnull');
      expect(notNullOf('kind'), 1);
      expect(notNullOf('seconds'), 1);
      expect(notNullOf('message'), 1);
      expect(notNullOf('mem_id'), 1);

      final createdAt = DateTime(2024, 6, 3, 12);
      // 秒。開始から 15 分
      final afterStart = Duration(minutes: 15).inSeconds;
      final memId = await _insertMem(db, 'one', createdAt);
      await _insertReminder(
        db,
        memId: memId,
        kind: ReminderKind.afterActStarted.name,
        seconds: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
      );
      // 秒。同じ種類の 2 行目。一意なので入らない
      final again = Duration(minutes: 30).inSeconds;
      await expectLater(
        _insertReminder(
          db,
          memId: memId,
          kind: ReminderKind.afterActStarted.name,
          seconds: again,
          message: 'again',
          createdAt: createdAt,
        ),
        throwsA(anything),
      );
      expect(await db.select(db.reminders).get(), hasLength(1));

      await _insertReminder(
        db,
        memId: memId,
        kind: _otherKind,
        seconds: afterStart,
        message: 'later',
        createdAt: createdAt,
      );
      final other = await _insertMem(db, 'other', createdAt);
      await _insertReminder(
        db,
        memId: other,
        kind: ReminderKind.afterActStarted.name,
        seconds: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
      );
      expect(await db.select(db.reminders).get(), hasLength(3));
      await db.close();
    },
  );

  test(
    'onUpgrade from 7 to 8 copies afterActStarted into reminders',
    () async {
      final db = await _openBeforeReminders();
      final createdAt = DateTime(2024, 10, 1, 8);
      final updatedAt = DateTime(2024, 10, 2, 9);
      final archivedAt = DateTime(2024, 10, 3, 10);
      final laterCreatedAt = DateTime(2024, 10, 4, 11);
      // 秒。開始から 15 分。移す対象
      final afterStart = Duration(minutes: 15).inSeconds;
      // 秒。後から保存した 30 分は捨て、先の 15 分を残す
      final laterAfterStart = Duration(minutes: 30).inSeconds;
      // 日。2 日に 1 回。N日ごとは通知のまま残す
      const everyTwoDays = 2;

      final timed = await _insertMem(db, 'timed', createdAt);
      await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.afterActStarted,
        time: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.afterActStarted,
        time: laterAfterStart,
        message: 'later finish',
        createdAt: laterCreatedAt,
      );
      final everyTwoDaysId = await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'every two days',
        createdAt: createdAt,
      );
      await _insertRoutine(db, memId: timed, createdAt: createdAt);
      await _insertRate(db, memId: timed, createdAt: createdAt);

      final other = await _insertMem(db, 'other', createdAt);
      await _insertNotification(
        db,
        memId: other,
        type: MemNotificationType.afterActStarted,
        time: afterStart,
        message: 'Finish?',
        createdAt: createdAt,
      );

      await _upgrade(db);

      // アプリの schema は 9 まで進んでいる。この onUpgrade は 7→8 だけを呼ぶ
      expect(db.schemaVersion, schemaVersionWithoutRepeatedNotifications);
      final rows = await db.select(db.reminders).get();
      expect(rows, hasLength(2));
      _expectReminder(
        rows,
        memId: timed,
        kind: ReminderKind.afterActStarted.name,
        seconds: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectReminder(
        rows,
        memId: other,
        kind: ReminderKind.afterActStarted.name,
        seconds: afterStart,
        message: 'Finish?',
        createdAt: createdAt,
      );

      final notifications = await db.select(db.memRepeatedNotifications).get();
      expect(notifications.map((row) => row.id), [everyTwoDaysId]);
      expect(notifications.single.message, 'every two days');
      expect(notifications.single.timeOfDaySeconds, everyTwoDays);
      expect((await db.select(db.routines).get()).single.memId, timed);
      expect((await db.select(db.rates).get()).single.memId, timed);
      await db.close();
    },
  );

  test(
    'onDowngrade from 8 to 7 restores afterActStarted',
    () async {
      final db = AppDatabase.memory();
      // 9 の onCreate は通知表を落とす。8 から戻す前の形に戻す
      await Migrator(db).createAll();
      final createdAt = DateTime(2024, 12, 1, 8);
      final updatedAt = DateTime(2024, 12, 2, 9);
      final archivedAt = DateTime(2024, 12, 3, 10);
      // 秒。戻した afterActStarted の経過
      final afterStart = Duration(minutes: 15).inSeconds;
      // 日。2 日に 1 回。N日ごとは通知のまま残す
      const everyTwoDays = 2;

      final timed = await _insertMem(db, 'timed', createdAt);
      await _insertReminder(
        db,
        memId: timed,
        kind: ReminderKind.afterActStarted.name,
        seconds: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final everyTwoDaysId = await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'every two days',
        createdAt: createdAt,
      );
      await _insertRoutine(db, memId: timed, createdAt: createdAt);
      await _insertRate(db, memId: timed, createdAt: createdAt);

      await _downgrade(db);

      final notifications = await db.select(db.memRepeatedNotifications).get();
      final restored = notifications.singleWhere(
        (row) => row.type == MemNotificationType.afterActStarted.name,
      );
      expect(restored.memId, timed);
      expect(restored.timeOfDaySeconds, afterStart);
      // reminders は文言を持つので、戻した通知もその文
      expect(restored.message, 'Still going?');
      expect(restored.createdAt, createdAt);
      expect(restored.updatedAt, updatedAt);
      expect(restored.archivedAt, archivedAt);
      expect(
        notifications.map((row) => row.id),
        contains(everyTwoDaysId),
      );
      expect((await db.select(db.routines).get()).single.memId, timed);
      expect((await db.select(db.rates).get()).single.memId, timed);
      expect(await _tableNames(db, 'reminders'), isEmpty);
      await db.close();
    },
  );

  test('onCreate creates reminders', () async {
    final db = AppDatabase.memory();
    expect(await _tableNames(db, 'reminders'), ['reminders']);
    await db.close();
  });
}

Future<AppDatabase> _openBeforeReminders() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  await db.customStatement('DROP TABLE reminders');
  return db;
}

Future<void> _upgrade(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      _schemaBeforeReminders,
      schemaVersionWithReminders,
    );

Future<void> _downgrade(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      schemaVersionWithReminders,
      _schemaBeforeReminders,
    );

Future<int> _insertMem(AppDatabase db, String name, DateTime createdAt) async {
  final mem = await db.into(db.mems).insertReturning(
        MemsCompanion.insert(name: name, createdAt: createdAt),
      );
  return mem.id;
}

Future<int> _insertNotification(
  AppDatabase db, {
  required int memId,
  required MemNotificationType type,
  required int time,
  required String message,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) async {
  final row = await db.into(db.memRepeatedNotifications).insertReturning(
        MemRepeatedNotificationsCompanion.insert(
          memId: memId,
          type: type.name,
          timeOfDaySeconds: time,
          message: message,
          createdAt: createdAt,
          updatedAt: Value(updatedAt),
          archivedAt: Value(archivedAt),
        ),
      );
  return row.id;
}

Future<void> _insertReminder(
  AppDatabase db, {
  required int memId,
  required String kind,
  required int seconds,
  required String message,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) =>
    db.into(db.reminders).insert(
          RemindersCompanion.insert(
            memId: memId,
            kind: kind,
            seconds: seconds,
            message: message,
            createdAt: createdAt,
            updatedAt: Value(updatedAt),
            archivedAt: Value(archivedAt),
          ),
        );

Future<void> _insertRoutine(
  AppDatabase db, {
  required int memId,
  required DateTime createdAt,
}) =>
    db.into(db.routines).insert(
          RoutinesCompanion.insert(
            memId: memId,
            createdAt: createdAt,
          ),
        );

Future<void> _insertRate(
  AppDatabase db, {
  required int memId,
  required DateTime createdAt,
}) =>
    db.into(db.rates).insert(
          RatesCompanion.insert(
            memId: memId,
            type: TargetType.equalTo.name,
            unit: TargetUnit.count.name,
            amount: 1,
            periodUnitCount: const Value(1),
            periodUnit: Value(PeriodUnit.day.name),
            createdAt: createdAt,
          ),
        );

void _expectReminder(
  List<Reminder> rows, {
  required int memId,
  required String kind,
  required int seconds,
  required String message,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) => row.memId == memId && row.kind == kind,
  );
  expect(row.seconds, seconds);
  expect(row.message, message);
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

Future<List<String>> _tableNames(AppDatabase db, String name) async {
  final rows = await db.customSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    variables: [Variable.withString(name)],
  ).get();
  return rows.map((row) => row.read<String>('name')).toList();
}
