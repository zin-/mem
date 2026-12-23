import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem, Routine;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/routines/routine.dart';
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

  // 時と分。9:30 は時も分も 0 ではないので、どちらかを落とすと失敗する
  const morningHour = 9;
  const morningMinute = 30;
  const morning = TimeOfDay(hour: morningHour, minute: morningMinute);

  Future<MemEntity> save(
    MemViewData mem, {
    Routine? Function()? routine,
  }) async =>
      (await MemService().save(
        (
          mem,
          <MemItemEntityV1>[],
          null,
          null,
        ),
        routine: routine,
      ))
          .$4;

  MemViewData named(String name) => MemViewData(Mem(null, name, null, null));

  int secondsOf(TimeOfDay time) =>
      time.hour * Duration.secondsPerHour +
      time.minute * Duration.secondsPerMinute;

  test('saves a time and weekdays and reloads them in ascending order',
      () async {
    final saved = await save(
      named('habit'),
      routine: () => Routine.of(
        timeOfDay: morning,
        // 金曜を先に渡しても、保存は月、金の昇順
        weekdays: {DateTime.friday, DateTime.monday},
      ),
    );

    expect(saved.routine?.timeOfDay, morning);
    expect(saved.routine?.weekdays, {DateTime.monday, DateTime.friday});

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.routine?.timeOfDay, morning);
    expect(reloaded.routine?.weekdays, {DateTime.monday, DateTime.friday});

    final row = await db.select(db.routines).getSingle();
    expect(row.memId, saved.id);
    expect(row.timeOfDaySeconds, secondsOf(morning));
    expect(row.weekdays, '${DateTime.monday},${DateTime.friday}');
  });

  test('stores null weekdays when every day is included', () async {
    final everyDay = {
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) day,
    };

    final withTime = await save(
      named('daily'),
      routine: () => Routine.of(timeOfDay: morning),
    );
    final selectedAll = await save(
      named('all-days'),
      routine: () => Routine.of(timeOfDay: morning, weekdays: everyDay),
    );

    final rows = await db.select(db.routines).get();
    expect(rows, hasLength(2));
    expect(rows.map((row) => row.weekdays), everyElement(isNull));
    expect(rows.map((row) => row.timeOfDaySeconds),
        everyElement(secondsOf(morning)));

    final reloadedTime = await repository.shipById(withTime.id);
    expect(reloadedTime.routine?.timeOfDay, morning);
    expect(reloadedTime.routine?.weekdays, isEmpty);
    final reloadedAll = await repository.shipById(selectedAll.id);
    expect(reloadedAll.routine?.timeOfDay, morning);
    expect(reloadedAll.routine?.weekdays, isEmpty);
  });

  test('saves weekdays without a clock', () async {
    final saved = await save(
      named('days'),
      routine: () => Routine.of(weekdays: {DateTime.wednesday}),
    );

    final row = await db.select(db.routines).getSingle();
    expect(row.memId, saved.id);
    expect(row.timeOfDaySeconds, isNull);
    expect(row.weekdays, '${DateTime.wednesday}');

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.routine?.timeOfDay, isNull);
    expect(reloaded.routine?.weekdays, {DateTime.wednesday});
  });

  test('replacing a routine drops the previous one and leaves other mems',
      () async {
    // 時と分。朝 9:30 と違うので、置き換えたと分かる
    const eveningHour = 18;
    const eveningMinute = 15;
    const evening = TimeOfDay(hour: eveningHour, minute: eveningMinute);

    final first = await save(
      named('first'),
      routine: () => Routine.of(
        timeOfDay: morning,
        weekdays: {DateTime.monday},
      ),
    );
    final second = await save(
      named('second'),
      routine: () => Routine.of(weekdays: {DateTime.friday}),
    );

    final replaced = await save(
      MemViewData.fromEntity(first),
      routine: () => Routine.of(timeOfDay: evening),
    );

    expect(replaced.routine?.timeOfDay, evening);
    expect(replaced.routine?.weekdays, isEmpty);
    final reloaded = await repository.shipById(first.id);
    expect(reloaded.routine?.timeOfDay, evening);
    expect(reloaded.routine?.weekdays, isEmpty);
    final row = (await db.select(db.routines).get())
        .singleWhere((row) => row.memId == first.id);
    expect(row.timeOfDaySeconds, secondsOf(evening));
    expect(row.weekdays, isNull);

    final kept = await save(MemViewData.fromEntity(reloaded));
    expect(kept.routine?.timeOfDay, evening);
    expect(
      (await repository.shipById(first.id)).routine?.timeOfDay,
      evening,
    );

    final other = await repository.shipById(second.id);
    expect(other.routine?.timeOfDay, isNull);
    expect(other.routine?.weekdays, {DateTime.friday});
  });

  test('clearing a routine removes its row', () async {
    final saved = await save(
      named('habit'),
      routine: () => Routine.of(timeOfDay: morning),
    );

    final cleared = await save(
      MemViewData.fromEntity(saved),
      routine: () => null,
    );

    expect(cleared.routine, isNull);
    expect((await repository.shipById(saved.id)).routine, isNull);
    expect(await db.select(db.routines).get(), isEmpty);
  });

  test('removing a mem deletes its routine', () async {
    final saved = await save(
      named('habit'),
      routine: () => Routine.of(
        timeOfDay: morning,
        weekdays: {DateTime.monday},
      ),
    );
    expect(await db.select(db.routines).get(), hasLength(1));

    await MemService().remove(saved.id);

    expect(await db.select(db.mems).get(), isEmpty);
    expect(await db.select(db.routines).get(), isEmpty);
  });

  test('saves weekday times and reloads them', () async {
    // 時と分。火曜 10:00 は既定の 9:30 と違うので、曜日の時計が残ったと分かる
    const tuesdayHour = 10;
    const tuesdayMinute = 0;
    const tuesdayClock = TimeOfDay(hour: tuesdayHour, minute: tuesdayMinute);

    final saved = await save(
      named('habit'),
      routine: () => Routine.of(
        timeOfDay: morning,
        weekdays: {DateTime.monday, DateTime.tuesday},
        weekdayTimes: {DateTime.tuesday: tuesdayClock},
      ),
    );

    expect(saved.routine?.timeOfDay, morning);
    expect(saved.routine?.weekdayTimes, {DateTime.tuesday: tuesdayClock});

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.routine?.timeOfDay, morning);
    expect(reloaded.routine?.weekdays, {DateTime.monday, DateTime.tuesday});
    expect(reloaded.routine?.weekdayTimes, {DateTime.tuesday: tuesdayClock});

    final row = await db.select(db.routines).getSingle();
    expect(row.timeOfDaySeconds, secondsOf(morning));
    expect(
      row.weekdayTimes,
      '${DateTime.tuesday}:${secondsOf(tuesdayClock)}',
    );
  });

  test('saves weekday times without a default clock', () async {
    // 時と分。既定が無くても、その曜日の時計だけで Routine になる
    const mondayHour = 9;
    const mondayMinute = 0;
    const mondayClock = TimeOfDay(hour: mondayHour, minute: mondayMinute);

    final saved = await save(
      named('monday-only'),
      routine: () => Routine.of(
        weekdays: {DateTime.monday},
        weekdayTimes: {DateTime.monday: mondayClock},
      ),
    );

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.routine?.timeOfDay, isNull);
    expect(reloaded.routine?.weekdayTimes, {DateTime.monday: mondayClock});
  });

  test('reloads a routine without weekday times as the same clock', () async {
    final saved = await save(
      named('habit'),
      routine: () => Routine.of(
        timeOfDay: morning,
        weekdays: {DateTime.monday, DateTime.tuesday},
      ),
    );

    final row = await db.select(db.routines).getSingle();
    expect(row.weekdayTimes, isNull);

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.routine?.timeOfDay, morning);
    expect(reloaded.routine?.weekdayTimes, isEmpty);
    expect(
      reloaded.routine?.timeOn(DateTime(2026, 12, 21)),
      morning,
    );
    expect(
      reloaded.routine?.timeOn(DateTime(2026, 12, 22)),
      morning,
    );
    expect(saved.id, reloaded.id);
  });

  test('ship loads the mem when the routines table is absent', () async {
    // 7 から 6 へ戻した直後は routines が無い
    final mem = await repository.receive(Mem(null, 'kept', null, null));
    await db.customStatement('DROP TABLE routines');

    final loaded = await repository.shipById(mem.id);

    expect(loaded.name, 'kept');
    expect(loaded.routine, isNull);
  });
}
