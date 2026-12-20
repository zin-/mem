import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate, Reminder, Routine;
import 'package:mem/features/mem_notifications/mem_notification.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/reminders/reminder.dart';
import 'package:mem/features/routines/routine.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  late AppDatabase db;
  late MemRepository repository;

  setUp(() {
    db = AppDatabase.memory();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    MemService.resetSingleton();
    repository = MemRepository();
  });

  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    MemService.resetSingleton();
  });

  // 分。開始から 15 分経ったら知らせる
  const elapsedMinutes = 15;
  const elapsed = Duration(minutes: elapsedMinutes);
  // 開始後の既定。終わったかと聞く
  const finishMessage = "Finish?";
  // 既定とは別の文言。渡した文がそのまま残る
  const customMessage = "Still going?";

  Reminder afterStarted(Duration elapsed, {String? message}) => Reminder.of(
        kind: ReminderKind.afterActStarted,
        elapsed: elapsed,
        message: message,
      )!;

  Future<MemEntity> save(
    MemViewData mem, {
    Iterable<Reminder>? reminders,
    Iterable<Rate>? rates,
    Routine? Function()? routine,
  }) async =>
      (await MemService().save(
        (
          mem,
          <MemItemEntityV1>[],
          null,
          null,
        ),
        reminders: reminders,
        rates: rates,
        routine: routine,
      ))
          .$4;

  MemViewData named(String name) => MemViewData(Mem(null, name, null, null));

  test('saves a kind, elapsed, and message and reloads them', () async {
    final saved = await save(
      named('habit'),
      reminders: [afterStarted(elapsed, message: customMessage)],
    );

    expect(saved.reminders.single.kind, ReminderKind.afterActStarted);
    expect(saved.reminders.single.elapsed, elapsed);
    expect(saved.reminders.single.message, customMessage);
    expect(saved.rates, isEmpty);
    expect(saved.routine, isNull);

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.reminders.single.kind, ReminderKind.afterActStarted);
    expect(reloaded.reminders.single.elapsed, elapsed);
    expect(reloaded.reminders.single.message, customMessage);
    expect(reloaded.rates, isEmpty);
    expect(reloaded.routine, isNull);

    final row = await db.select(db.reminders).getSingle();
    expect(row.memId, saved.id);
    expect(row.kind, ReminderKind.afterActStarted.name);
    expect(row.seconds, elapsed.inSeconds);
    expect(row.message, customMessage);
    expect(await db.select(db.rates).get(), isEmpty);
    expect(await db.select(db.routines).get(), isEmpty);

    final withDefault = await save(
      named('default'),
      reminders: [afterStarted(elapsed)],
    );
    expect(withDefault.reminders.single.message, finishMessage);
    final reloadedDefault = await repository.shipById(withDefault.id);
    expect(reloadedDefault.reminders.single.message, finishMessage);
    final defaultRow = (await db.select(db.reminders).get())
        .singleWhere((row) => row.memId == withDefault.id);
    expect(defaultRow.message, finishMessage);
    expect(defaultRow.seconds, elapsed.inSeconds);
  });

  test('replacing reminders drops the previous ones and leaves other mems',
      () async {
    // 分。15 分とは違うので、置き換えたと分かる
    const replacedMinutes = 45;
    const replaced = Duration(minutes: replacedMinutes);
    // 既定とも最初の文とも違う。置き換えた文が残る
    const replacedMessage = "Wrap up?";
    // 回。1 日 2 回。Reminder を置き換えても残る
    const twiceADay = 2;
    const oneDay = 1;
    // 時と分。Reminder の秒とは別の列だと分かる
    const morningHour = 9;
    const morningMinute = 30;
    const morning = TimeOfDay(hour: morningHour, minute: morningMinute);
    final dayRate = Rate(
      type: TargetType.equalTo,
      periodUnitCount: oneDay,
      unit: TargetUnit.count,
      amount: twiceADay,
      periodUnit: PeriodUnit.day,
    );

    final first = await save(
      named('first'),
      reminders: [afterStarted(elapsed, message: customMessage)],
      rates: [dayRate],
      routine: () => Routine.of(timeOfDay: morning),
    );
    final second = await save(
      named('second'),
      reminders: [afterStarted(elapsed)],
    );

    final replacedMem = await save(
      MemViewData.fromEntity(first),
      reminders: [afterStarted(replaced, message: replacedMessage)],
    );

    expect(replacedMem.reminders.single.elapsed, replaced);
    expect(replacedMem.reminders.single.message, replacedMessage);
    expect(replacedMem.rates.single.amount, twiceADay);
    expect(replacedMem.routine?.timeOfDay, morning);
    final reloaded = await repository.shipById(first.id);
    expect(reloaded.reminders.single.elapsed, replaced);
    expect(reloaded.reminders.single.message, replacedMessage);
    expect(reloaded.rates.single.amount, twiceADay);
    expect(reloaded.routine?.timeOfDay, morning);
    final row = (await db.select(db.reminders).get())
        .singleWhere((row) => row.memId == first.id);
    expect(row.seconds, replaced.inSeconds);
    expect(row.message, replacedMessage);

    final kept = await save(MemViewData.fromEntity(reloaded));
    expect(kept.reminders.single.message, replacedMessage);
    expect(
      (await repository.shipById(first.id)).reminders.single.message,
      replacedMessage,
    );
    expect(kept.rates.single.amount, twiceADay);
    expect(kept.routine?.timeOfDay, morning);

    final other = await repository.shipById(second.id);
    expect(other.reminders.single.elapsed, elapsed);
    expect(other.reminders.single.message, finishMessage);
  });

  test('clearing reminders removes their rows', () async {
    final saved = await save(
      named('habit'),
      reminders: [afterStarted(elapsed, message: customMessage)],
    );

    final cleared = await save(
      MemViewData.fromEntity(saved),
      reminders: const [],
    );

    expect(cleared.reminders, isEmpty);
    expect((await repository.shipById(saved.id)).reminders, isEmpty);
    expect(await db.select(db.reminders).get(), isEmpty);
  });

  test('removing a mem deletes its reminders', () async {
    final saved = await save(
      named('habit'),
      reminders: [afterStarted(elapsed)],
    );
    expect(await db.select(db.reminders).get(), hasLength(1));

    await MemService().remove(saved.id);

    expect(await db.select(db.mems).get(), isEmpty);
    expect(await db.select(db.reminders).get(), isEmpty);
  });

  test('ship loads the mem when the reminders table is absent', () async {
    // 8 から 7 へ戻した直後は reminders が無い
    final mem = await repository.receive(Mem(null, 'kept', null, null));
    await db.customStatement('DROP TABLE reminders');

    final loaded = await repository.shipById(mem.id);

    expect(loaded.name, 'kept');
    expect(loaded.reminders, isEmpty);
  });

  test('saves rates, routine, and reminders without writing notification rows',
      () async {
    // 時と分。Routine の 9:30
    const morningHour = 9;
    const morningMinute = 30;
    const morning = TimeOfDay(hour: morningHour, minute: morningMinute);
    // 回。1 日 2 回
    const twiceADay = 2;
    const oneDay = 1;
    const leftoverMessage = 'from leftover row';

    final saved = await save(
      named('habit'),
      reminders: [afterStarted(elapsed, message: customMessage)],
      rates: [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: oneDay,
          unit: TargetUnit.count,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
      ],
      routine: () => Routine.of(timeOfDay: morning),
    );
    // 9 の onCreate は通知表を落とす。残行を置いて、保存がそれを見ないことを見る
    await Migrator(db).createTable(db.memRepeatedNotifications);
    await db.into(db.memRepeatedNotifications).insert(
          MemRepeatedNotificationsCompanion.insert(
            memId: saved.id,
            type: MemNotificationType.repeat.name,
            timeOfDaySeconds: morningHour * Duration.secondsPerHour,
            message: leftoverMessage,
            createdAt: DateTime(2024, 6, 1),
          ),
        );

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates.single.amount, twiceADay);
    expect(reloaded.routine?.timeOfDay, morning);
    expect(reloaded.reminders.single.message, customMessage);
    expect(reloaded.repeatedNotifications, isNull);

    final kept = await save(MemViewData.fromEntity(reloaded));
    expect(kept.rates.single.amount, twiceADay);
    expect(kept.routine?.timeOfDay, morning);
    expect(kept.reminders.single.message, customMessage);
    expect(kept.repeatedNotifications, isNull);

    final leftover = await db.select(db.memRepeatedNotifications).get();
    expect(leftover, hasLength(1));
    expect(leftover.single.message, leftoverMessage);
  });
}
