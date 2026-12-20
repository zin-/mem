import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Act, Routine;
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/notifications/notification/type.dart';
import 'package:mem/framework/notifications/notification_channels.dart';
import 'package:mem/framework/notifications/notification_client.dart';
import 'package:mem/framework/notifications/schedule_client.dart';
import 'package:mem/framework/singleton.dart';
import 'package:mem/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('NotificationClient today act count', () {
    late AppDatabase db;
    late NotificationClient client;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      setOnTest(true);
      db = AppDatabase.memory();
      await Migrator(db).createAll();
      DriftDatabaseAccessor.reset();
      Singleton.override<DriftDatabaseAccessor>(
        DriftDatabaseAccessor.withDatabase(db),
      );
      NotificationClient.resetSingleton();
      ScheduleClient.resetSingleton();
      Singleton.reset<MemRepository>();
      client = NotificationClient();
    });

    tearDown(() async {
      await db.close();
      DriftDatabaseAccessor.reset();
      NotificationClient.resetSingleton();
      ScheduleClient.resetSingleton();
      Singleton.reset<MemRepository>();
      setOnTest(false);
    });

    Future<int> insertMem() async {
      return (await db.into(db.mems).insertReturning(
                MemsCompanion.insert(name: 'm', createdAt: DateTime.now()),
              ))
          .id;
    }

    Future<void> insertTarget({
      required int memId,
      required int value,
      int? secondsAfterLastAct,
    }) async {
      await db.into(db.targets).insert(
            TargetsCompanion.insert(
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              value: value,
              period: Period.aDay.name,
              memId: memId,
              createdAt: DateTime.now(),
              secondsAfterLastAct: Value(secondsAfterLastAct),
            ),
          );
    }

    Future<void> insertAct({
      required int memId,
      required DateTime start,
      required DateTime end,
    }) async {
      await db.into(db.acts).insert(
            ActsCompanion.insert(
              memId: memId,
              createdAt: start,
              start: Value(start),
              end: Value(end),
              actKind: const Value('finished'),
            ),
          );
    }

    Future<void> insertRate({
      required int memId,
      required int amount,
      required int n,
      required PeriodUnit periodUnit,
    }) async {
      await db.into(db.rates).insert(
            RatesCompanion.insert(
              memId: memId,
              type: TargetType.equalTo.name,
              unit: TargetUnit.count.name,
              amount: amount,
              periodUnitCount: Value(n),
              periodUnit: Value(periodUnit.name),
              createdAt: DateTime.now(),
            ),
          );
    }

    Future<void> insertRepeat(int memId) async {
      await MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(
          timeOfDay: const TimeOfDay(hour: 9, minute: 0),
        ),
      );
    }

    test('registerMemNotifications keeps an unmet count on today\'s interval',
        () async {
      final memId = await insertMem();
      // 時。終了 12:10 のあと、間隔の 14:10 より前
      final now = DateTime(2026, 6, 15, 13);
      final noon = DateTime(now.year, now.month, now.day, 12);
      await insertTarget(
        memId: memId,
        value: 4,
        secondsAfterLastAct: 2 * 60 * 60,
      );
      await insertRate(
        memId: memId,
        amount: 1,
        n: 2,
        periodUnit: PeriodUnit.hour,
      );
      await insertAct(
        memId: memId,
        start: noon,
        end: noon.add(const Duration(minutes: 10)),
      );
      await insertRepeat(memId);
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      expect(
        registered,
        DateTime(noon.year, noon.month, noon.day, 14, 10),
      );
    });

    test('registerMemNotifications moves on once the count is reached',
        () async {
      final memId = await insertMem();
      final now = DateTime.now();
      final noon = DateTime(now.year, now.month, now.day, 12);
      await insertTarget(
        memId: memId,
        value: 4,
        secondsAfterLastAct: 2 * 60 * 60,
      );
      await insertRate(
        memId: memId,
        amount: 4,
        n: 1,
        periodUnit: PeriodUnit.day,
      );
      await insertRate(
        memId: memId,
        amount: 1,
        n: 2,
        periodUnit: PeriodUnit.hour,
      );
      for (var i = 0; i < 4; i++) {
        final start = noon.add(Duration(hours: i));
        await insertAct(
          memId: memId,
          start: start,
          end: start.add(const Duration(minutes: 10)),
        );
      }
      await insertRepeat(memId);
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain());

      final tomorrow = noon.add(const Duration(days: 1));
      expect(
        registered,
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9),
      );
    });

    test('shouldNotifyRepeat stays true while the daily count is unmet',
        () async {
      final memId = await insertMem();
      final now = DateTime(2026, 6, 15, 15);
      final end = now.subtract(const Duration(minutes: 30));
      await insertTarget(memId: memId, value: 4);
      await insertRepeat(memId);
      await insertAct(
        memId: memId,
        start: end.subtract(const Duration(minutes: 10)),
        end: end,
      );

      expect(await shouldNotifyRepeat(memId, now: now), isTrue);
    });

    test('shouldNotifyRepeat suppresses a reached count inside one day',
        () async {
      final memId = await insertMem();
      // 0時直後に実行すると、30分前の実績が前日へ入り当日の回数が未達になる
      final now = DateTime(2026, 6, 15, 15);
      final end = now.subtract(const Duration(minutes: 30));
      await insertTarget(memId: memId, value: 2);
      await insertRepeat(memId);
      for (var i = 0; i < 2; i++) {
        final start = end.subtract(Duration(hours: 2 - i));
        await insertAct(memId: memId, start: start, end: end);
      }

      expect(await shouldNotifyRepeat(memId, now: now), isFalse);
    });

    test('shouldNotifyRepeat keeps the one-day suppression for other targets',
        () async {
      final memId = await insertMem();
      final end = DateTime.now().subtract(const Duration(minutes: 30));
      await insertTarget(memId: memId, value: 1);
      await insertRepeat(memId);
      await insertAct(
        memId: memId,
        start: end.subtract(const Duration(minutes: 10)),
        end: end,
      );

      expect(await shouldNotifyRepeat(memId), isFalse);
    });

    test('registerMemNotifications keeps an unmet count from rates', () async {
      final memId = await insertMem();
      // 時。終了 12:10 のあと、間隔の 14:10 より前
      final now = DateTime(2026, 6, 15, 13);
      final noon = DateTime(now.year, now.month, now.day, 12);
      // 回。1日4回のうち1回だけ終わっている
      const fourTimes = 4;
      // 時間。終了の2時間後が次の時刻
      const twoHours = 2;
      await insertRate(
        memId: memId,
        amount: fourTimes,
        n: 1,
        periodUnit: PeriodUnit.day,
      );
      await insertRate(
        memId: memId,
        amount: 1,
        n: twoHours,
        periodUnit: PeriodUnit.hour,
      );
      await insertAct(
        memId: memId,
        start: noon,
        end: noon.add(const Duration(minutes: 10)),
      );
      await insertRepeat(memId);
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      expect(
        registered,
        DateTime(noon.year, noon.month, noon.day, 14, 10),
      );
    });

    test(
        'registerMemNotifications moves an unmet count to the next routine after the interval',
        () async {
      final memId = await insertMem();
      // 時。終了 12:10 の2時間後 14:10 を過ぎた時刻
      final now = DateTime(2026, 6, 15, 15);
      final noon = DateTime(now.year, now.month, now.day, 12);
      // 回。1日4回のうち1回だけ終わっている
      const fourTimes = 4;
      // 時間。終了の2時間後が次の時刻
      const twoHours = 2;
      await insertRate(
        memId: memId,
        amount: fourTimes,
        n: 1,
        periodUnit: PeriodUnit.day,
      );
      await insertRate(
        memId: memId,
        amount: 1,
        n: twoHours,
        periodUnit: PeriodUnit.hour,
      );
      await insertAct(
        memId: memId,
        start: noon,
        end: noon.add(const Duration(minutes: 10)),
      );
      await insertRepeat(memId);
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      final tomorrow = noon.add(const Duration(days: 1));
      expect(
        registered,
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9),
      );
    });

    test('shouldNotifyRepeat stays true while a rate count is unmet', () async {
      final memId = await insertMem();
      final now = DateTime(2026, 6, 15, 15);
      final end = now.subtract(const Duration(minutes: 30));
      await insertRate(
        memId: memId,
        amount: 4,
        n: 1,
        periodUnit: PeriodUnit.day,
      );
      await insertRepeat(memId);
      await insertAct(
        memId: memId,
        start: end.subtract(const Duration(minutes: 10)),
        end: end,
      );

      expect(await shouldNotifyRepeat(memId, now: now), isTrue);
    });

    test('shouldNotifyRepeat suppresses inside the day span of a rate',
        () async {
      final memId = await insertMem();
      // 30時間前。1日なら過ぎているが、2日にはまだ届かない
      final now = DateTime(2026, 6, 15, 15);
      final end = now.subtract(const Duration(hours: 30));
      // 日。2日に1回のあいだは知らせない
      const twoDays = 2;
      await insertRate(
        memId: memId,
        amount: 1,
        n: twoDays,
        periodUnit: PeriodUnit.day,
      );
      await insertRepeat(memId);
      await insertAct(
        memId: memId,
        start: end.subtract(const Duration(minutes: 10)),
        end: end,
      );

      expect(await shouldNotifyRepeat(memId, now: now), isFalse);
    });

    test('shouldNotifyRepeat is true when there is no routine or rate',
        () async {
      final memId = await insertMem();
      final now = DateTime(2026, 6, 15, 15);

      expect(await shouldNotifyRepeat(memId, now: now), isTrue);
    });

    test('shouldNotifyRepeat is false when today is not a selected weekday',
        () async {
      final memId = await insertMem();
      final now = DateTime(2026, 11, 9, 10);
      final otherWeekday =
          now.weekday == DateTime.monday ? DateTime.tuesday : DateTime.monday;
      await MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(weekdays: {otherWeekday}),
      );

      expect(await shouldNotifyRepeat(memId, now: now), isFalse);
    });

    test('shouldNotifyRepeat is false when the routine does not include today',
        () async {
      final memId = await insertMem();
      final now = DateTime(2026, 11, 9, 10);
      final otherWeekday =
          now.weekday == DateTime.monday ? DateTime.tuesday : DateTime.monday;
      await MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(weekdays: {otherWeekday}),
      );

      expect(await shouldNotifyRepeat(memId, now: now), isFalse);
    });

    test(
        'registerMemNotifications returns the routine time when the repeated notifications table is absent',
        () async {
      final memId = await insertMem();
      // 時。Routine の 9:00。一日の開始より後なので、当日のこの時刻が次になる
      const routineHour = 9;
      final now = DateTime(2026, 6, 15, 8);
      await MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(
          timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
        ),
      );
      await db.customStatement('DROP TABLE mem_repeated_notifications');
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      expect(registered, DateTime(now.year, now.month, now.day, routineHour));
    });

    test('repeat body is Repeat even when a leftover row has a custom message',
        () async {
      final memId = await insertMem();
      const leftoverMessage = 'from leftover row';
      await db.into(db.memRepeatedNotifications).insert(
            MemRepeatedNotificationsCompanion.insert(
              memId: memId,
              type: MemNotificationType.repeat.name,
              timeOfDaySeconds: 9 * Duration.secondsPerHour,
              message: leftoverMessage,
              createdAt: DateTime(2026, 6, 15),
            ),
          );

      final notification = await NotificationChannels(buildL10n())
          .buildNotification(NotificationType.repeat, memId);

      expect(notification.body, 'Repeat');
    });

    test(
        'registerMemNotifications uses the routine time when a leftover row has another clock',
        () async {
      final memId = await insertMem();
      // 時。Routine の 9:00。残った通知行の 7:00 とは違うので、どちらを見たか分かる
      const routineHour = 9;
      const leftoverHour = 7;
      final now = DateTime(2026, 6, 15, 8);
      await MemRepository().replaceRoutine(
        memId,
        routine: Routine.of(
          timeOfDay: const TimeOfDay(hour: routineHour, minute: 0),
        ),
      );
      await db.into(db.memRepeatedNotifications).insert(
            MemRepeatedNotificationsCompanion.insert(
              memId: memId,
              type: MemNotificationType.repeat.name,
              timeOfDaySeconds: leftoverHour * Duration.secondsPerHour,
              message: 'from leftover row',
              createdAt: DateTime(2026, 6, 15),
            ),
          );
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      expect(registered, DateTime(now.year, now.month, now.day, routineHour));
    });

    test(
        'registerMemNotifications returns the next start of day for a rate when the table is absent',
        () async {
      final memId = await insertMem();
      // 日。2 日に 1 回。Routine が無くても Rate だけで次の時刻が決まる
      const everyTwoDays = 2;
      // 時。一日の開始 0:00。8:00 ではその日の開始は過ぎている
      const startOfDayHour = 0;
      final now = DateTime(2026, 6, 15, 8);
      await insertRate(
        memId: memId,
        amount: 1,
        n: everyTwoDays,
        periodUnit: PeriodUnit.day,
      );
      await db.customStatement('DROP TABLE mem_repeated_notifications');
      final loaded =
          (await MemRepository().ship(id: memId, loadLatestAct: true)).single;

      final registered =
          await client.registerMemNotifications(loaded.toDomain(), now: now);

      final nextDay = now.add(const Duration(days: 1));
      expect(
        registered,
        DateTime(nextDay.year, nextDay.month, nextDay.day, startOfDayHour),
      );
    });

    test(
        'repeat body is Repeat when the repeated notifications table is absent',
        () async {
      final memId = await insertMem();
      await db.customStatement('DROP TABLE mem_repeated_notifications');

      final notification = await NotificationChannels(buildL10n())
          .buildNotification(NotificationType.repeat, memId);

      expect(notification.body, 'Repeat');
    });
  });
}
