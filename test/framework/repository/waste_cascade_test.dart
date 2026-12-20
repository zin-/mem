import 'package:drift/drift.dart' show Migrator, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/reminders/reminder.dart' show ReminderKind;
import 'package:mem/features/targets/rate.dart' show PeriodUnit;
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  group('waste child cascade', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.memory();
      await Migrator(db).createAll();
      DriftDatabaseAccessor.reset();
      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(db),
      );
    });

    tearDown(() async {
      await db.close();
      DriftDatabaseAccessor.reset();
    });

    test('deletes child rows before parent mem', () async {
      final now = DateTime.now();
      final m1 = await db.into(db.mems).insertReturning(
            MemsCompanion.insert(name: 'm1', createdAt: now),
          );
      final m2 = await db.into(db.mems).insertReturning(
            MemsCompanion.insert(name: 'm2', createdAt: now),
          );

      await db.into(db.memItems).insert(
            MemItemsCompanion.insert(
              memId: m1.id,
              type: 'memo',
              value: 'a',
              createdAt: now,
            ),
          );
      await db.into(db.acts).insert(
            ActsCompanion.insert(createdAt: now, memId: m1.id),
          );
      await db.into(db.memRepeatedNotifications).insert(
            MemRepeatedNotificationsCompanion.insert(
              createdAt: now,
              timeOfDaySeconds: 0,
              type: MemNotificationType.repeat.name,
              message: 'm',
              memId: m1.id,
            ),
          );
      await db.into(db.targets).insert(
            TargetsCompanion.insert(
              createdAt: now,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              value: 1,
              period: Period.aDay.name,
              memId: m1.id,
            ),
          );
      await db.into(db.memPrePosts).insert(
            MemPrePostsCompanion.insert(
              createdAt: now,
              sourceMemId: m1.id,
              targetMemId: m2.id,
              minutes: const Value(0),
            ),
          );

      await MemRepository().waste(id: m1.id);

      expect(await db.select(db.mems).get(), hasLength(1));
      expect((await db.select(db.mems).get()).single.id, m2.id);

      expect(await db.select(db.memItems).get(), isEmpty);
      expect(await db.select(db.acts).get(), isEmpty);
      expect(await db.select(db.memRepeatedNotifications).get(), isEmpty);
      expect(await db.select(db.targets).get(), isEmpty);
      expect(await db.select(db.memPrePosts).get(), isEmpty);
    });

    test(
        'deletes rates, routines, and reminders after repeated notifications have been dropped',
        () async {
      await db.customStatement('DROP TABLE mem_repeated_notifications');
      final now = DateTime.now();
      final mem = await db.into(db.mems).insertReturning(
            MemsCompanion.insert(name: 'm', createdAt: now),
          );
      await db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: mem.id,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              amount: 1,
              periodUnitCount: const Value(1),
              periodUnit: Value(PeriodUnit.day.name),
              createdAt: now,
            ),
          );
      await db.into(db.routines).insert(
            RoutinesCompanion.insert(
              memId: mem.id,
              createdAt: now,
            ),
          );
      await db.into(db.reminders).insert(
            RemindersCompanion.insert(
              memId: mem.id,
              kind: ReminderKind.afterActStarted.name,
              // 秒。開始から 15 分。表が無くても子行は消える
              seconds: Duration(minutes: 15).inSeconds,
              message: 'Still going?',
              createdAt: now,
            ),
          );

      await MemRepository().waste(id: mem.id);

      expect(await db.select(db.mems).get(), isEmpty);
      expect(await db.select(db.rates).get(), isEmpty);
      expect(await db.select(db.routines).get(), isEmpty);
      expect(await db.select(db.reminders).get(), isEmpty);
    });

    test('deletes rates after targets have been dropped', () async {
      await db.customStatement('DROP TABLE targets');
      final now = DateTime.now();
      final mem = await db.into(db.mems).insertReturning(
            MemsCompanion.insert(name: 'm', createdAt: now),
          );
      await db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: mem.id,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              amount: 1,
              periodUnitCount: const Value(1),
              periodUnit: Value(PeriodUnit.day.name),
              createdAt: now,
            ),
          );

      await MemRepository().waste(id: mem.id);

      expect(await db.select(db.mems).get(), isEmpty);
      expect(await db.select(db.rates).get(), isEmpty);
    });

    test('does nothing when no mem ids are given', () async {
      // 存在しない id。waste は子行の対象が空になる
      const missingMemId = 99;

      await MemRepository().waste(id: missingMemId);

      expect(await db.select(db.mems).get(), isEmpty);
    });

    test('deletes routines with the mem', () async {
      final now = DateTime.now();
      final mem = await db.into(db.mems).insertReturning(
            MemsCompanion.insert(name: 'm', createdAt: now),
          );
      // 秒。削除される行だと分かる朝 8 時
      await db.into(db.routines).insert(
            RoutinesCompanion.insert(
              memId: mem.id,
              timeOfDaySeconds: Value(Duration(hours: 8).inSeconds),
              weekdays: Value('${DateTime.monday},${DateTime.friday}'),
              createdAt: now,
            ),
          );

      await MemRepository().waste(id: mem.id);

      expect(await db.select(db.mems).get(), isEmpty);
      expect(await db.select(db.routines).get(), isEmpty);
    });
  });
}
