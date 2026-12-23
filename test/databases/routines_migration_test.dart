import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart';
import 'package:mem/databases/migrations/version_7.dart';
import 'package:mem/databases/migrations/version_10.dart'
    show schemaVersionWithWeekdaySchedule;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart' show TargetType, TargetUnit;

// routines へ移す schema。その直前は時刻と曜日がまだ通知にある
const _schemaBeforeRoutines = schemaVersionWithRoutines - 1;

void main() {
  test('routines columns follow time then weekdays, one row per mem', () async {
    final db = AppDatabase.memory();
    await Migrator(db).createAll();
    final info = await db.customSelect('PRAGMA table_info(routines)').get();
    // BaseColumns と id は他の表と同じ位置。続けて時刻、曜日、曜日ごとの時刻。mem_id は rates と同じく末尾
    expect(
      info.map((row) => row.read<String>('name')),
      [
        'created_at',
        'updated_at',
        'archived_at',
        'id',
        'time_of_day_seconds',
        'weekdays',
        'weekday_times',
        'mem_id',
      ],
    );
    int notNullOf(String name) => info
        .singleWhere((row) => row.read<String>('name') == name)
        .read<int>('notnull');
    // 時刻が無い Routine と、すべての日と、曜日ごとの時刻が無い行は null
    expect(notNullOf('time_of_day_seconds'), 0);
    expect(notNullOf('weekdays'), 0);
    expect(notNullOf('weekday_times'), 0);
    expect(notNullOf('mem_id'), 1);

    final createdAt = DateTime(2024, 6, 3, 12);
    final memId = await _insertMem(db, 'one', createdAt);
    await _insertRoutine(
      db,
      memId: memId,
      timeOfDaySeconds: Duration(hours: 8).inSeconds,
      createdAt: createdAt,
    );
    // 時刻が違っても Mem は一つなので、2 行目は入らない
    await expectLater(
      _insertRoutine(
        db,
        memId: memId,
        timeOfDaySeconds: Duration(hours: 9).inSeconds,
        createdAt: createdAt,
      ),
      throwsA(anything),
    );
    expect(await db.select(db.routines).get(), hasLength(1));
    await db.close();
  });

  test(
    'onUpgrade from 6 to 7 copies repeat and weekdays into one routine',
    () async {
      final db = await _openBeforeRoutines();
      final createdAt = DateTime(2024, 10, 1, 8);
      final updatedAt = DateTime(2024, 10, 2, 9);
      final archivedAt = DateTime(2024, 10, 3, 10);
      final weekdayCreatedAt = DateTime(2024, 10, 4, 11);
      // 秒。0 は深夜なので、未設定と紛れる朝 8 時にする
      final morning = Duration(hours: 8).inSeconds;
      // 秒。開始から 15 分。afterActStarted は移さない
      final afterStart = Duration(minutes: 15).inSeconds;
      // 日。2 日に 1 回。N日ごとは通知のまま残す
      const everyTwoDays = 2;

      final timed = await _insertMem(db, 'timed', createdAt);
      await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.repeat,
        time: morning,
        message: 'at eight',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      // 金を先に入れて、保存順ではなく昇順の番号になることを見る
      await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.friday,
        message: 'friday',
        createdAt: weekdayCreatedAt,
      );
      await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.monday,
        message: 'monday',
        createdAt: weekdayCreatedAt,
      );
      final afterStartId = await _insertNotification(
        db,
        memId: timed,
        type: MemNotificationType.afterActStarted,
        time: afterStart,
        message: 'finish?',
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
      await _insertRate(db, memId: timed, createdAt: createdAt);

      // 秒。先に保存した 9 時を残し、後の 10 時は捨てる
      final earlier = Duration(hours: 9).inSeconds;
      final later = Duration(hours: 10).inSeconds;
      final twoClocks = await _insertMem(db, 'two clocks', createdAt);
      await _insertNotification(
        db,
        memId: twoClocks,
        type: MemNotificationType.repeat,
        time: earlier,
        message: 'nine',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      await _insertNotification(
        db,
        memId: twoClocks,
        type: MemNotificationType.repeat,
        time: later,
        message: 'ten',
        createdAt: weekdayCreatedAt,
      );

      final daysOnly = await _insertMem(db, 'days only', weekdayCreatedAt);
      // 月曜の作成の方が早い。残すのは先に保存した水曜の行
      await _insertNotification(
        db,
        memId: daysOnly,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.wednesday,
        message: 'wednesday',
        createdAt: weekdayCreatedAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      await _insertNotification(
        db,
        memId: daysOnly,
        type: MemNotificationType.repeatByDayOfWeek,
        time: DateTime.monday,
        message: 'monday',
        createdAt: createdAt,
      );

      await _upgrade(db);

      // アプリの schema は 10 まで進んでいる。この onUpgrade は 6→7 だけを呼ぶ
      expect(db.schemaVersion, schemaVersionWithWeekdaySchedule);
      final rows = await db.select(db.routines).get();
      expect(rows, hasLength(3));
      _expectRoutine(
        rows,
        memId: timed,
        timeOfDaySeconds: morning,
        weekdays: '${DateTime.monday},${DateTime.friday}',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectRoutine(
        rows,
        memId: twoClocks,
        timeOfDaySeconds: earlier,
        weekdays: null,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      _expectRoutine(
        rows,
        memId: daysOnly,
        timeOfDaySeconds: null,
        weekdays: '${DateTime.monday},${DateTime.wednesday}',
        createdAt: weekdayCreatedAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );

      final notifications = await db.select(db.memRepeatedNotifications).get();
      expect(
        notifications.map((row) => row.id),
        unorderedEquals([afterStartId, everyTwoDaysId]),
      );
      final afterStartRow =
          notifications.singleWhere((row) => row.id == afterStartId);
      expect(afterStartRow.timeOfDaySeconds, afterStart);
      expect(afterStartRow.message, 'finish?');
      expect(afterStartRow.updatedAt, updatedAt);
      expect(afterStartRow.archivedAt, archivedAt);
      final everyTwoDaysRow =
          notifications.singleWhere((row) => row.id == everyTwoDaysId);
      expect(everyTwoDaysRow.timeOfDaySeconds, everyTwoDays);
      expect(everyTwoDaysRow.message, 'every two days');
      expect((await db.select(db.rates).get()).single.memId, timed);
      await db.close();
    },
  );

  test(
    'onUpgrade from 6 to 7 stores null weekdays for every day',
    () async {
      final db = await _openBeforeRoutines();
      final createdAt = DateTime(2024, 11, 1, 8);
      // 秒。時刻だけの Routine はすべての日
      final morning = Duration(hours: 8).inSeconds;

      final timeOnly = await _insertMem(db, 'time only', createdAt);
      await _insertNotification(
        db,
        memId: timeOnly,
        type: MemNotificationType.repeat,
        time: morning,
        message: 'daily',
        createdAt: createdAt,
      );

      final everyDay = await _insertMem(db, 'every day', createdAt);
      await _insertNotification(
        db,
        memId: everyDay,
        type: MemNotificationType.repeat,
        time: morning,
        message: 'daily',
        createdAt: createdAt,
      );
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
        await _insertNotification(
          db,
          memId: everyDay,
          type: MemNotificationType.repeatByDayOfWeek,
          time: day,
          message: 'day',
          createdAt: createdAt,
        );
      }

      final everyDayWithoutClock =
          await _insertMem(db, 'days without clock', createdAt);
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
        await _insertNotification(
          db,
          memId: everyDayWithoutClock,
          type: MemNotificationType.repeatByDayOfWeek,
          time: day,
          message: 'day',
          createdAt: createdAt,
        );
      }

      final kept = await _insertMem(db, 'kept', createdAt);
      final keptId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.afterActStarted,
        time: Duration(minutes: 15).inSeconds,
        message: 'finish?',
        createdAt: createdAt,
      );

      await _upgrade(db);

      final rows = await db.select(db.routines).get();
      expect(
        rows.map((row) => row.memId),
        unorderedEquals([timeOnly, everyDay]),
      );
      _expectRoutine(
        rows,
        memId: timeOnly,
        timeOfDaySeconds: morning,
        weekdays: null,
        createdAt: createdAt,
      );
      _expectRoutine(
        rows,
        memId: everyDay,
        timeOfDaySeconds: morning,
        weekdays: null,
        createdAt: createdAt,
      );
      final notifications = await db.select(db.memRepeatedNotifications).get();
      expect(notifications.map((row) => row.id), [keptId]);
      await db.close();
    },
  );

  test(
    'onDowngrade from 7 to 6 restores repeat and repeatByDayOfWeek',
    () async {
      final db = AppDatabase.memory();
      // 9 の onCreate は通知表を落とす。7 へ戻す前の形に戻す
      await Migrator(db).createAll();
      final createdAt = DateTime(2024, 12, 1, 8);
      final updatedAt = DateTime(2024, 12, 2, 9);
      final archivedAt = DateTime(2024, 12, 3, 10);
      // 秒。戻した repeat の時刻
      final morning = Duration(hours: 8).inSeconds;
      // 秒。afterActStarted は戻す対象ではない
      final afterStart = Duration(minutes: 15).inSeconds;

      final both = await _insertMem(db, 'both', createdAt);
      await _insertRoutine(
        db,
        memId: both,
        timeOfDaySeconds: morning,
        weekdays: '${DateTime.friday},${DateTime.monday}',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      final timeOnly = await _insertMem(db, 'time only', createdAt);
      await _insertRoutine(
        db,
        memId: timeOnly,
        timeOfDaySeconds: morning,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      final daysOnly = await _insertMem(db, 'days only', createdAt);
      await _insertRoutine(
        db,
        memId: daysOnly,
        weekdays: '${DateTime.wednesday}',
        createdAt: createdAt,
        archivedAt: archivedAt,
      );
      final empty = await _insertMem(db, 'empty', createdAt);
      await _insertRoutine(db, memId: empty, createdAt: createdAt);

      final kept = await _insertMem(db, 'kept', createdAt);
      final keptId = await _insertNotification(
        db,
        memId: kept,
        type: MemNotificationType.afterActStarted,
        time: afterStart,
        message: 'finish?',
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      await _insertRate(db, memId: kept, createdAt: createdAt);

      await _downgrade(db);

      final notifications = await db.select(db.memRepeatedNotifications).get();
      _expectRepeat(
        notifications,
        memId: both,
        time: morning,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectWeekday(
        notifications,
        memId: both,
        weekday: DateTime.monday,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      _expectWeekday(
        notifications,
        memId: both,
        weekday: DateTime.friday,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archivedAt: archivedAt,
      );
      expect(
        notifications.where((row) => row.memId == both),
        hasLength(3),
      );
      _expectRepeat(
        notifications,
        memId: timeOnly,
        time: morning,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      expect(
        notifications.where(
          (row) =>
              row.memId == timeOnly &&
              row.type == MemNotificationType.repeatByDayOfWeek.name,
        ),
        isEmpty,
      );
      expect(
        notifications.where(
          (row) =>
              row.memId == daysOnly &&
              row.type == MemNotificationType.repeat.name,
        ),
        isEmpty,
      );
      _expectWeekday(
        notifications,
        memId: daysOnly,
        weekday: DateTime.wednesday,
        createdAt: createdAt,
        archivedAt: archivedAt,
      );
      expect(notifications.where((row) => row.memId == empty), isEmpty);
      expect(
        notifications.map((row) => row.id),
        contains(keptId),
      );
      final keptRow = notifications.singleWhere((row) => row.id == keptId);
      expect(keptRow.message, 'finish?');
      expect(keptRow.timeOfDaySeconds, afterStart);
      expect((await db.select(db.rates).get()).single.memId, kept);
      expect(await _tableNames(db, 'routines'), isEmpty);
      await db.close();
    },
  );

  test('onCreate creates routines', () async {
    final db = AppDatabase.memory();
    expect(await _tableNames(db, 'routines'), ['routines']);
    await db.close();
  });
}

Future<AppDatabase> _openBeforeRoutines() async {
  final db = AppDatabase.memory();
  await Migrator(db).createAll();
  await db.customStatement('DROP TABLE routines');
  return db;
}

Future<void> _upgrade(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      _schemaBeforeRoutines,
      schemaVersionWithRoutines,
    );

Future<void> _downgrade(AppDatabase db) => db.migration.onUpgrade(
      Migrator(db),
      schemaVersionWithRoutines,
      _schemaBeforeRoutines,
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

Future<void> _insertRoutine(
  AppDatabase db, {
  required int memId,
  int? timeOfDaySeconds,
  String? weekdays,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) =>
    db.into(db.routines).insert(
          RoutinesCompanion.insert(
            memId: memId,
            timeOfDaySeconds: Value(timeOfDaySeconds),
            weekdays: Value(weekdays),
            createdAt: createdAt,
            updatedAt: Value(updatedAt),
            archivedAt: Value(archivedAt),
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

void _expectRoutine(
  List<Routine> rows, {
  required int memId,
  required int? timeOfDaySeconds,
  required String? weekdays,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere((row) => row.memId == memId);
  expect(row.timeOfDaySeconds, timeOfDaySeconds);
  expect(row.weekdays, weekdays);
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

void _expectRepeat(
  List<MemRepeatedNotification> rows, {
  required int memId,
  required int time,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) =>
        row.memId == memId &&
        row.type == MemNotificationType.repeat.name &&
        row.timeOfDaySeconds == time,
  );
  // routines は通知文を持たない。未指定の repeat と同じ文に戻す
  expect(
    row.message,
    MemNotification.by(memId, MemNotificationType.repeat, time, null).message,
  );
  expect(row.createdAt, createdAt);
  expect(row.updatedAt, updatedAt);
  expect(row.archivedAt, archivedAt);
}

void _expectWeekday(
  List<MemRepeatedNotification> rows, {
  required int memId,
  required int weekday,
  required DateTime createdAt,
  DateTime? updatedAt,
  DateTime? archivedAt,
}) {
  final row = rows.singleWhere(
    (row) =>
        row.memId == memId &&
        row.type == MemNotificationType.repeatByDayOfWeek.name &&
        row.timeOfDaySeconds == weekday,
  );
  expect(
    row.message,
    MemNotification.by(
      memId,
      MemNotificationType.repeatByDayOfWeek,
      weekday,
      null,
    ).message,
  );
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
