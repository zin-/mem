import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate, Target;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/targets/rate.dart';
import 'package:mem/features/targets/target.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/period.dart';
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

  // 単位の数。1 日や 1 週は、その単位の 1 つ
  const onePeriod = 1;
  // 回。6 時間に 1 回
  const oneCount = 1;
  // 回。1 日 2 回と 6 時間に 1 回は、同じ Mem の別々の Rate
  const twiceADay = 2;
  const sixHours = 6;
  // 回。全期間の 5 回は period が all で、amount は空。回数は periodUnitCount
  const lifetimeCount = 5;

  Rate countRate({
    required int periodUnitCount,
    required int amount,
    required PeriodUnit periodUnit,
    TargetType type = TargetType.equalTo,
  }) =>
      Rate(
        type: type,
        periodUnitCount: periodUnitCount,
        unit: TargetUnit.count,
        amount: amount,
        periodUnit: periodUnit,
      );

  Rate rateOf(Iterable<Rate> rates, PeriodUnit periodUnit) =>
      rates.singleWhere((rate) => rate.periodUnit == periodUnit);

  test('saves multiple rates and a lifetime amount and reloads them', () async {
    final twice = countRate(
      periodUnitCount: onePeriod,
      amount: twiceADay,
      periodUnit: PeriodUnit.day,
      type: TargetType.moreThan,
    );
    final everySixHours = countRate(
      periodUnitCount: sixHours,
      amount: oneCount,
      periodUnit: PeriodUnit.hour,
    );
    final lifetime = Rate(
      type: TargetType.equalTo,
      periodUnitCount: lifetimeCount,
      unit: TargetUnit.count,
      amount: null,
      periodUnit: PeriodUnit.all,
    );

    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [twice, everySixHours, lifetime],
    ))
        .$4;

    expect(saved.rates, hasLength(3));
    final savedDay = rateOf(saved.rates, PeriodUnit.day);
    expect(savedDay.periodUnitCount, onePeriod);
    expect(savedDay.amount, twiceADay);
    expect(savedDay.unit, TargetUnit.count);
    expect(savedDay.type, TargetType.moreThan);
    final savedHour = rateOf(saved.rates, PeriodUnit.hour);
    expect(savedHour.periodUnitCount, sixHours);
    expect(savedHour.amount, oneCount);
    final savedAll = rateOf(saved.rates, PeriodUnit.all);
    expect(savedAll.periodUnitCount, lifetimeCount);
    expect(savedAll.amount, isNull);
    expect(savedAll.unit, TargetUnit.count);
    expect(savedAll.type, TargetType.equalTo);

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates, hasLength(3));
    final reloadedDay = rateOf(reloaded.rates, PeriodUnit.day);
    expect(reloadedDay.periodUnitCount, onePeriod);
    expect(reloadedDay.amount, twiceADay);
    expect(reloadedDay.type, TargetType.moreThan);
    final reloadedHour = rateOf(reloaded.rates, PeriodUnit.hour);
    expect(reloadedHour.periodUnitCount, sixHours);
    final reloadedAll = rateOf(reloaded.rates, PeriodUnit.all);
    expect(reloadedAll.periodUnitCount, lifetimeCount);
    expect(reloadedAll.amount, isNull);
    expect(reloadedAll.type, TargetType.equalTo);
  });

  test('replacing amounts drops the previous ones and leaves other mems',
      () async {
    // 回。置き換え後に残る、週 3 回
    const threeTimesAWeek = 3;

    final first = (await MemService().save(
      (
        MemViewData(Mem(null, 'first', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        countRate(
          periodUnitCount: onePeriod,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: lifetimeCount,
          unit: TargetUnit.count,
          amount: null,
          periodUnit: PeriodUnit.all,
        ),
      ],
    ))
        .$4;
    final second = (await MemService().save(
      (
        MemViewData(Mem(null, 'second', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        countRate(
          periodUnitCount: sixHours,
          amount: oneCount,
          periodUnit: PeriodUnit.hour,
        ),
      ],
    ))
        .$4;

    final replaced = (await MemService().save(
      (
        MemViewData.fromEntity(first),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        countRate(
          periodUnitCount: onePeriod,
          amount: threeTimesAWeek,
          periodUnit: PeriodUnit.week,
        ),
      ],
    ))
        .$4;

    expect(replaced.rates, hasLength(1));
    expect(replaced.rates.single.amount, threeTimesAWeek);
    expect(replaced.rates.single.periodUnit, PeriodUnit.week);

    final reloaded = await repository.shipById(first.id);
    expect(reloaded.rates, hasLength(1));
    expect(reloaded.rates.single.amount, threeTimesAWeek);
    expect(reloaded.rates.single.periodUnit, PeriodUnit.week);

    final kept = (await MemService().save(
      (
        MemViewData.fromEntity(reloaded),
        <MemItemEntityV1>[],
        null,
        null,
      ),
    ))
        .$4;
    expect(kept.rates.single.amount, threeTimesAWeek);
    expect(
      (await repository.shipById(first.id)).rates.single.amount,
      threeTimesAWeek,
    );

    final other = await repository.shipById(second.id);
    expect(other.rates.single.periodUnitCount, sixHours);
    expect(other.rates.single.periodUnit, PeriodUnit.hour);
  });

  test('skips stored rates with non-positive periodUnitCount or amount',
      () async {
    // 0 は自然数下限未満。DB に残っていても読み込まない
    const invalidCount = 0;

    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        countRate(
          periodUnitCount: onePeriod,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
      ],
    ))
        .$4;
    final now = DateTime(2024, 9, 1, 8);
    await db.into(db.rates).insert(
          RatesCompanion.insert(
            memId: saved.id,
            type: TargetType.equalTo.name,
            unit: TargetUnit.count.name,
            amount: twiceADay,
            periodUnitCount: const Value(invalidCount),
            periodUnit: Value(PeriodUnit.day.name),
            createdAt: now,
          ),
        );
    await db.into(db.rates).insert(
          RatesCompanion.insert(
            memId: saved.id,
            type: TargetType.equalTo.name,
            unit: TargetUnit.count.name,
            amount: invalidCount,
            periodUnitCount: const Value(onePeriod),
            periodUnit: Value(PeriodUnit.day.name),
            createdAt: now,
          ),
        );

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates, hasLength(1));
    expect(reloaded.rates.single.periodUnitCount, onePeriod);
    expect(reloaded.rates.single.amount, twiceADay);
  });

  test('saves daily counts by weekday and reloads them', () async {
    final mondayOnce = Rate(
      type: TargetType.equalTo,
      periodUnitCount: onePeriod,
      unit: TargetUnit.count,
      amount: oneCount,
      periodUnit: PeriodUnit.day,
      weekdays: {DateTime.monday},
    );
    final tuesdayTwice = Rate(
      type: TargetType.equalTo,
      periodUnitCount: onePeriod,
      unit: TargetUnit.count,
      amount: twiceADay,
      periodUnit: PeriodUnit.day,
      weekdays: {DateTime.tuesday},
    );

    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [mondayOnce, tuesdayTwice],
    ))
        .$4;

    expect(saved.rates, hasLength(2));
    expect(
      saved.rates.singleWhere((rate) => rate.amount == oneCount).weekdays,
      {DateTime.monday},
    );
    expect(
      saved.rates.singleWhere((rate) => rate.amount == twiceADay).weekdays,
      {DateTime.tuesday},
    );

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates, hasLength(2));
    expect(
      reloaded.rates.singleWhere((rate) => rate.amount == oneCount).weekdays,
      {DateTime.monday},
    );
    expect(
      reloaded.rates.singleWhere((rate) => rate.amount == twiceADay).weekdays,
      {DateTime.tuesday},
    );

    final rows = await db.select(db.rates).get();
    expect(rows, hasLength(2));
    expect(
      rows.singleWhere((row) => row.amount == oneCount).weekdays,
      '${DateTime.monday}',
    );
    expect(
      rows.singleWhere((row) => row.amount == twiceADay).weekdays,
      '${DateTime.tuesday}',
    );
  });

  test('stores one daily count row when several weekdays share the amount',
      () async {
    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        Rate(
          type: TargetType.equalTo,
          periodUnitCount: onePeriod,
          unit: TargetUnit.count,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
          // 金曜を先に渡しても、保存は月、金の昇順
          weekdays: {DateTime.friday, DateTime.monday},
        ),
      ],
    ))
        .$4;

    final row = await db.select(db.rates).getSingle();
    expect(row.amount, twiceADay);
    expect(row.weekdays, '${DateTime.monday},${DateTime.friday}');

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates.single.weekdays, {DateTime.monday, DateTime.friday});
  });

  test('reloads a daily count without weekdays as every day', () async {
    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
      rates: [
        countRate(
          periodUnitCount: onePeriod,
          amount: twiceADay,
          periodUnit: PeriodUnit.day,
        ),
      ],
    ))
        .$4;

    final row = await db.select(db.rates).getSingle();
    expect(row.weekdays, isNull);

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates.single.amount, twiceADay);
    expect(reloaded.rates.single.weekdays, isEmpty);
    expect(reloaded.rates.single.appliesOn(DateTime(2026, 12, 21)), isTrue);
    expect(reloaded.rates.single.appliesOn(DateTime(2026, 12, 22)), isTrue);
    expect(saved.id, reloaded.id);
  });

  test('loads targets and returns empty rates when rates table is absent',
      () async {
    // 回。schema 5 の targets から読む 1 日 3 回の目標
    const targetCount = 3;

    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'downgraded', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
      ),
    ))
        .$4;
    await Migrator(db).createTable(db.targets);
    await db.customStatement('DROP TABLE rates');
    await db.into(db.targets).insert(
          TargetsCompanion.insert(
            memId: saved.id,
            type: TargetType.moreThan.name,
            unit: TargetUnit.count.name,
            value: targetCount,
            period: Period.aDay.name,
            createdAt: DateTime(2024, 9, 1, 8),
          ),
        );

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates, isEmpty);
    expect(reloaded.target, isNotNull);
    expect(reloaded.target!.targetType, TargetType.moreThan);
    expect(reloaded.target!.targetUnit, TargetUnit.count);
    expect(reloaded.target!.value, targetCount);
    expect(reloaded.target!.period, Period.aDay);
  });
}
