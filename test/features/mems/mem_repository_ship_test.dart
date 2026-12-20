import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart'
    hide Mem, Rate, Reminder, Routine, Target;
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  late MemRepository repository;

  setUp(() {
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
    );
    Singleton.reset<MemRepository>();
    repository = MemRepository();
  });

  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
  });

  test('ship filters archived and done, and applies limit and offset',
      () async {
    await repository.receive(Mem(null, 'active', null, null));
    final toArchive =
        await repository.receive(Mem(null, 'archived', null, null));
    await repository.replace(
      toArchive.updatedWith(archivedAt: () => DateTime(2024, 1, 1)),
    );
    await repository.receive(Mem(null, 'done', DateTime(2024, 2, 1), null));

    expect(
      (await repository.ship(archived: true)).map((mem) => mem.name),
      ['archived'],
    );
    expect(
      (await repository.ship(done: true)).map((mem) => mem.name),
      ['done'],
    );
    expect(await repository.ship(id: -1), isEmpty);
    expect(await repository.ship(limit: 1), hasLength(1));
    expect(await repository.ship(offset: 2), hasLength(1));
    expect(await repository.ship(limit: 1, offset: 1), hasLength(1));
  });

  test('ship attaches each mem target and leaves others null', () async {
    // 新規作成では targets は無い。残っている表から載せる動きを試す
    await Migrator(repository.driftDb).createTable(repository.driftDb.targets);
    final withTarget = await repository.receive(Mem(null, 'with', null, null));
    final withoutTarget =
        await repository.receive(Mem(null, 'without', null, null));
    await TargetRepository().receive(
      Target(
        memId: withTarget.id,
        targetType: TargetType.moreThan,
        targetUnit: TargetUnit.count,
        value: 3,
        period: Period.aWeek,
      ),
    );

    final all = await repository.ship();
    final loaded = all.singleWhere((mem) => mem.id == withTarget.id);
    expect(loaded.target?.memId, withTarget.id);
    expect(loaded.target?.targetType, TargetType.moreThan);
    expect(loaded.target?.targetUnit, TargetUnit.count);
    expect(loaded.target?.value, 3);
    expect(loaded.target?.period, Period.aWeek);
    expect(
      all.singleWhere((mem) => mem.id == withoutTarget.id).target,
      isNull,
    );

    final byId = await repository.shipById(withTarget.id);
    expect(byId.target?.value, 3);
    expect(byId.target?.memId, withTarget.id);
    expect((await repository.shipById(withoutTarget.id)).target, isNull);
  });

  test('ship loads when targets or rates has been dropped', () async {
    final mem = await repository.receive(Mem(null, 'kept', null, null));
    await repository.driftDb.customStatement('DROP TABLE rates');

    final withoutRates = await repository.shipById(mem.id);
    expect(withoutRates.name, 'kept');
    expect(withoutRates.rates, isEmpty);
    expect(withoutRates.target, isNull);

    // 新規作成ですでに無い。残っている場合だけ消す
    await repository.driftDb.customStatement('DROP TABLE IF EXISTS targets');
    final withoutEither = await repository.shipById(mem.id);
    expect(withoutEither.name, 'kept');
    expect(withoutEither.target, isNull);
    expect(withoutEither.rates, isEmpty);
  });

  test('ship does not attach leftover repeated notification rows', () async {
    // 時と分。Routine の 9:30。通知行の時刻とは別なので、載せた側が分かる
    const morningHour = 9;
    const morningMinute = 30;
    const morning = TimeOfDay(hour: morningHour, minute: morningMinute);
    // 回。1 日 2 回
    const twiceADay = 2;
    const oneDay = 1;
    // 分。開始から 15 分
    const elapsedMinutes = 15;
    const leftoverMessage = 'from leftover row';

    final mem = await repository.receive(
      Mem(null, 'habit', null, null),
      routine: () => Routine.of(timeOfDay: morning),
      reminders: [
        Reminder.of(
          kind: ReminderKind.afterActStarted,
          elapsed: const Duration(minutes: elapsedMinutes),
        )!,
      ],
    );
    await repository.replaceRates(
      mem.id,
      rates: [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: oneDay,
          unit: TargetUnit.count,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
      ],
    );
    // 9 の onCreate は通知表を落とす。残行を置いて、ship がそれを載せないことを見る
    await Migrator(repository.driftDb)
        .createTable(repository.driftDb.memRepeatedNotifications);
    await repository.driftDb
        .into(repository.driftDb.memRepeatedNotifications)
        .insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: mem.id,
            type: MemNotificationType.repeat.name,
            timeOfDaySeconds: morningHour * Duration.secondsPerHour,
            message: leftoverMessage,
            createdAt: DateTime(2024, 6, 1),
          ),
        );

    final loaded = await repository.shipById(mem.id);
    expect(loaded.repeatedNotifications, isNull);
    expect(loaded.routine?.timeOfDay, morning);
    expect(loaded.rates.single.amount, twiceADay);
    expect(
      loaded.reminders.single.elapsed,
      const Duration(minutes: elapsedMinutes),
    );
  });

  test(
      'ship loads rates, routine, and reminders when repeated notifications table is absent',
      () async {
    // 時と分。Routine の 9:30
    const morningHour = 9;
    const morningMinute = 30;
    const morning = TimeOfDay(hour: morningHour, minute: morningMinute);
    // 回。1 日 2 回
    const twiceADay = 2;
    const oneDay = 1;
    // 分。開始から 15 分
    const elapsedMinutes = 15;

    final mem = await repository.receive(
      Mem(null, 'habit', null, null),
      routine: () => Routine.of(timeOfDay: morning),
      reminders: [
        Reminder.of(
          kind: ReminderKind.afterActStarted,
          elapsed: const Duration(minutes: elapsedMinutes),
        )!,
      ],
    );
    await repository.replaceRates(
      mem.id,
      rates: [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: oneDay,
          unit: TargetUnit.count,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
      ],
    );
    await repository.driftDb
        .customStatement('DROP TABLE IF EXISTS mem_repeated_notifications');

    final loaded = await repository.shipById(mem.id);
    expect(loaded.name, 'habit');
    expect(loaded.repeatedNotifications, isNull);
    expect(loaded.routine?.timeOfDay, morning);
    expect(loaded.rates.single.amount, twiceADay);
    expect(
      loaded.reminders.single.elapsed,
      const Duration(minutes: elapsedMinutes),
    );
  });
}
