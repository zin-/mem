import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/databases/migrations/version_10.dart'
    show schemaVersionWithWeekdaySchedule;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/reminders/reminder.dart' show ReminderKind;
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;

// mem_repeated_notifications を落とす schema
const _schemaDroppedRepeatedNotifications = 9;

// その直前。行は rates / routines / reminders へ移して空にしてある
const _schemaBeforeDrop = _schemaDroppedRepeatedNotifications - 1;

// rates より前。targets と通知行がまだ元の表にある
const _schemaBeforeRates = 5;

void main() {
  test('onUpgrade from 8 to 9 drops mem_repeated_notifications', () async {
    final db = await _openAtSchema8();
    final createdAt = DateTime(2024, 6, 3, 12);
    // 秒。8 の時点で残っていても、9 では表ごと落とす
    final leftover = Duration(hours: 8).inSeconds;
    final memId = await _insertMem(db, 'kept', createdAt);
    await _insertNotification(
      db,
      memId: memId,
      type: MemNotificationType.repeat,
      time: leftover,
      message: 'leftover',
      createdAt: createdAt,
    );
    await _insertRate(db, memId: memId, createdAt: createdAt);
    await _insertRoutine(db, memId: memId, createdAt: createdAt);
    await _insertReminder(db, memId: memId, createdAt: createdAt);

    await _upgradeTo9(db);

    expect(db.schemaVersion, schemaVersionWithWeekdaySchedule);
    expect(await _tableNames(db, 'mem_repeated_notifications'), isEmpty);
    expect((await db.select(db.rates).get()).single.memId, memId);
    expect((await db.select(db.routines).get()).single.memId, memId);
    expect((await db.select(db.reminders).get()).single.memId, memId);
    await db.close();
  });

  test(
    'onDowngrade from 9 to 8 recreates an empty mem_repeated_notifications',
    () async {
      final db = await _openAtSchema8();
      final createdAt = DateTime(2024, 7, 1, 9);
      // 秒。戻しても行は復元しない。8 では既に移して消してある
      final leftover = Duration(hours: 9).inSeconds;
      final memId = await _insertMem(db, 'kept', createdAt);
      await _insertNotification(
        db,
        memId: memId,
        type: MemNotificationType.repeat,
        time: leftover,
        message: 'leftover',
        createdAt: createdAt,
      );
      await _insertRate(db, memId: memId, createdAt: createdAt);
      await _insertRoutine(db, memId: memId, createdAt: createdAt);
      await _insertReminder(db, memId: memId, createdAt: createdAt);

      await _upgradeTo9(db);
      await _downgradeTo8(db);

      expect(
        await _tableNames(db, 'mem_repeated_notifications'),
        ['mem_repeated_notifications'],
      );
      expect(await db.select(db.memRepeatedNotifications).get(), isEmpty);
      expect((await db.select(db.rates).get()).single.memId, memId);
      expect((await db.select(db.routines).get()).single.memId, memId);
      expect((await db.select(db.reminders).get()).single.memId, memId);
      await db.close();
    },
  );

  test(
    'onUpgrade from 5 to 9 still copies into rates, routines, and reminders',
    () async {
      final db = await _openBeforeRates();
      final createdAt = DateTime(2024, 8, 2, 7);
      // 日。2 日に 1 回。N日ごとは Rate になる
      const everyTwoDays = 2;
      // 秒。Routine の時刻
      final morning = Duration(hours: 8).inSeconds;
      // 秒。開始から 15 分。Reminder になる
      final afterStart = Duration(minutes: 15).inSeconds;

      final memId = await _insertMem(db, 'habit', createdAt);
      await _insertNotification(
        db,
        memId: memId,
        type: MemNotificationType.repeatByNDay,
        time: everyTwoDays,
        message: 'every two days',
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: memId,
        type: MemNotificationType.repeat,
        time: morning,
        message: 'at eight',
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: memId,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.monday,
        message: 'monday',
        createdAt: createdAt,
      );
      await _insertNotification(
        db,
        memId: memId,
        type: MemNotificationType.afterActStarted,
        time: afterStart,
        message: 'Still going?',
        createdAt: createdAt,
      );

      await db.migration.onUpgrade(
        Migrator(db),
        _schemaBeforeRates,
        _schemaDroppedRepeatedNotifications,
      );

      expect(await _tableNames(db, 'mem_repeated_notifications'), isEmpty);
      expect(await _tableNames(db, 'targets'), isEmpty);
      final rate = (await db.select(db.rates).get()).single;
      expect(rate.memId, memId);
      expect(rate.periodUnitCount, everyTwoDays);
      expect(rate.periodUnit, PeriodUnit.day.name);
      final routine = (await db.select(db.routines).get()).single;
      expect(routine.memId, memId);
      expect(routine.timeOfDaySeconds, morning);
      expect(routine.weekdays, '${DateTime.monday}');
      final reminder = (await db.select(db.reminders).get()).single;
      expect(reminder.memId, memId);
      expect(reminder.kind, ReminderKind.afterActStarted.name);
      expect(reminder.seconds, afterStart);
      expect(reminder.message, 'Still going?');
      await db.close();
    },
  );

  test('onCreate drops mem_repeated_notifications', () async {
    final db = AppDatabase.memory();
    expect(db.schemaVersion, schemaVersionWithWeekdaySchedule);
    expect(await _tableNames(db, 'mem_repeated_notifications'), isEmpty);
    expect(await _tableNames(db, 'rates'), ['rates']);
    expect(await _tableNames(db, 'routines'), ['routines']);
    expect(await _tableNames(db, 'reminders'), ['reminders']);
    await db.close();
  });
}

Future<AppDatabase> _openAtSchema8() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  return db;
}

Future<AppDatabase> _openBeforeRates() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  await db.customStatement('DROP TABLE rates');
  await db.customStatement('DROP TABLE routines');
  await db.customStatement('DROP TABLE reminders');
  return db;
}

Future<void> _upgradeTo9(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      _schemaBeforeDrop,
      _schemaDroppedRepeatedNotifications,
    );

Future<void> _downgradeTo8(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      _schemaDroppedRepeatedNotifications,
      _schemaBeforeDrop,
    );

Future<int> _insertMem(AppDatabase db, String name, DateTime createdAt) async {
  final mem = await db.into(db.mems).insertReturning(
        MemsCompanion.insert(name: name, createdAt: createdAt),
      );
  return mem.id;
}

Future<void> _insertNotification(
  AppDatabase db, {
  required int memId,
  required MemNotificationType type,
  required int time,
  required String message,
  required DateTime createdAt,
}) =>
    db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: memId,
            type: type.name,
            timeOfDaySeconds: time,
            message: message,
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

Future<void> _insertReminder(
  AppDatabase db, {
  required int memId,
  required DateTime createdAt,
}) =>
    db.into(db.reminders).insert(
          RemindersCompanion.insert(
            memId: memId,
            kind: ReminderKind.afterActStarted.name,
            // 秒。開始から 15 分。表を落としても Reminder は残る
            seconds: Duration(minutes: 15).inSeconds,
            message: 'Still going?',
            createdAt: createdAt,
          ),
        );

Future<List<String>> _tableNames(AppDatabase db, String name) async {
  final rows = await db.customSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    variables: [Variable.withString(name)],
  ).get();
  return rows.map((row) => row.read<String>('name')).toList();
}
