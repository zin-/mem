import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate, Routine;
import 'package:mem/databases/migrations/version_9.dart'
    show schemaVersionWithoutRepeatedNotifications;
import 'package:mem/databases/migrations/version_10.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/reminders/reminder.dart' show ReminderKind;
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

// 曜日ごとの時刻と Rate の曜日を足す直前
const _schemaBeforeWeekdaySchedule = schemaVersionWithoutRepeatedNotifications;

// rates より前。targets と通知行がまだ元の表にある
const _schemaBeforeRates = 5;

void main() {
  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
  });

  test('schema is 10 with weekday times and rate weekdays', () async {
    final db = AppDatabase.memory();
    expect(db.schemaVersion, schemaVersionWithWeekdaySchedule);

    await Migrator(db).createAll();
    final routineInfo =
        await db.customSelect('PRAGMA table_info(routines)').get();
    expect(
      routineInfo.map((row) => row.read<String>('name')),
      contains('weekday_times'),
    );
    expect(
      routineInfo
          .singleWhere((row) => row.read<String>('name') == 'weekday_times')
          .read<int>('notnull'),
      0,
    );

    final rateInfo = await db.customSelect('PRAGMA table_info(rates)').get();
    expect(
      rateInfo.map((row) => row.read<String>('name')),
      contains('weekdays'),
    );
    expect(
      rateInfo
          .singleWhere((row) => row.read<String>('name') == 'weekdays')
          .read<int>('notnull'),
      0,
    );
    await db.close();
  });

  test(
    'onUpgrade from 9 to 10 adds columns and keeps existing time and count',
    () async {
      final db = AppDatabase.memory();
      await Migrator(db).createAll();
      final createdAt = DateTime(2024, 6, 3, 12);
      // 時と分。9:30 は時も分も 0 ではないので、どちらかを落とすと失敗する
      const morningHour = 9;
      const morningMinute = 30;
      const morning = TimeOfDay(hour: morningHour, minute: morningMinute);
      final morningSeconds = morning.hour * Duration.secondsPerHour +
          morning.minute * Duration.secondsPerMinute;
      // 回。既存の1日の回数
      const twiceADay = 2;
      // 1 日
      const onePeriod = 1;

      final memId = await _insertMem(db, 'habit', createdAt);
      await db.into(db.routines).insert(
            RoutinesCompanion.insert(
              memId: memId,
              timeOfDaySeconds: Value(morningSeconds),
              weekdays: Value('${DateTime.monday},${DateTime.tuesday}'),
              createdAt: createdAt,
            ),
          );
      await db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: memId,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              amount: twiceADay,
              periodUnitCount: const Value(onePeriod),
              periodUnit: Value(PeriodUnit.day.name),
              createdAt: createdAt,
            ),
          );
      await db.customStatement('ALTER TABLE routines DROP COLUMN weekday_times');
      await db.customStatement('ALTER TABLE rates DROP COLUMN weekdays');

      await db.migration.onUpgrade(
        Migrator(db),
        _schemaBeforeWeekdaySchedule,
        schemaVersionWithWeekdaySchedule,
      );

      final routine = (await db.select(db.routines).get()).single;
      expect(routine.timeOfDaySeconds, morningSeconds);
      expect(routine.weekdays, '${DateTime.monday},${DateTime.tuesday}');
      expect(routine.weekdayTimes, isNull);
      final rate = (await db.select(db.rates).get()).single;
      expect(rate.amount, twiceADay);
      expect(rate.weekdays, isNull);

      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(db),
      );
      Singleton.reset<MemRepository>();
      Singleton.reset<TargetRepository>();
      final loaded = await MemRepository().shipById(memId);
      expect(loaded.routine?.timeOfDay, morning);
      expect(loaded.routine?.weekdayTimes, isEmpty);
      expect(loaded.routine?.timeOn(DateTime(2026, 12, 21)), morning);
      expect(loaded.routine?.timeOn(DateTime(2026, 12, 22)), morning);
      expect(loaded.rates.single.amount, twiceADay);
      expect(loaded.rates.single.weekdays, isEmpty);
      expect(loaded.rates.single.appliesOn(DateTime(2026, 12, 21)), isTrue);
      expect(loaded.rates.single.appliesOn(DateTime(2026, 12, 22)), isTrue);
    },
  );

  test('onDowngrade from 10 to 9 drops weekday times and rate weekdays',
      () async {
    final db = AppDatabase.memory();
    await Migrator(db).createAll();
    final createdAt = DateTime(2024, 7, 1, 9);
    final memId = await _insertMem(db, 'kept', createdAt);
    await db.into(db.routines).insert(
          RoutinesCompanion.insert(
            memId: memId,
            createdAt: createdAt,
          ),
        );
    await db.into(db.rates).insert(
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

    await db.migration.onUpgrade(
      Migrator(db),
      schemaVersionWithWeekdaySchedule,
      _schemaBeforeWeekdaySchedule,
    );

    final routineInfo =
        await db.customSelect('PRAGMA table_info(routines)').get();
    expect(
      routineInfo.map((row) => row.read<String>('name')),
      isNot(contains('weekday_times')),
    );
    final rateInfo = await db.customSelect('PRAGMA table_info(rates)').get();
    expect(
      rateInfo.map((row) => row.read<String>('name')),
      isNot(contains('weekdays')),
    );
    await db.close();
  });

  test(
    'onUpgrade from 5 to 10 still copies into rates and routines',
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
        schemaVersionWithWeekdaySchedule,
      );

      final rate = (await db.select(db.rates).get()).single;
      expect(rate.memId, memId);
      expect(rate.periodUnitCount, everyTwoDays);
      expect(rate.periodUnit, PeriodUnit.day.name);
      expect(rate.weekdays, isNull);
      final routine = (await db.select(db.routines).get()).single;
      expect(routine.memId, memId);
      expect(routine.timeOfDaySeconds, morning);
      expect(routine.weekdays, '${DateTime.monday}');
      expect(routine.weekdayTimes, isNull);
      final reminder = (await db.select(db.reminders).get()).single;
      expect(reminder.memId, memId);
      expect(reminder.kind, ReminderKind.afterActStarted.name);
      expect(reminder.seconds, afterStart);
      await db.close();
    },
  );
}

Future<AppDatabase> _openBeforeRates() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  await db.customStatement('DROP TABLE rates');
  await db.customStatement('DROP TABLE routines');
  await db.customStatement('DROP TABLE reminders');
  return db;
}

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
