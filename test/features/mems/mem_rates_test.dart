import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, Rate;
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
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
  // 回。全期間の 5 回は period が all で、m は空。回数は n
  const lifetimeCount = 5;

  Rate countRate({
    required int n,
    required int m,
    required PeriodUnit periodUnit,
    TargetType type = TargetType.equalTo,
  }) =>
      Rate(
        type: type,
        n: n,
        unit: TargetUnit.count,
        m: m,
        periodUnit: periodUnit,
      );

  test('saves multiple rates and a lifetime amount and reloads them', () async {
    final twice = countRate(
      n: onePeriod,
      m: twiceADay,
      periodUnit: PeriodUnit.day,
      type: TargetType.moreThan,
    );
    final everySixHours = countRate(
      n: sixHours,
      m: oneCount,
      periodUnit: PeriodUnit.hour,
    );
    final lifetime = Rate(
      type: TargetType.equalTo,
      n: lifetimeCount,
      unit: TargetUnit.count,
      m: null,
      periodUnit: PeriodUnit.all,
    );

    final saved = (await MemService().save(
      (
        MemViewData(Mem(null, 'habit', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
        null,
      ),
      rates: [twice, everySixHours, lifetime],
    ))
        .$5;

    expect(saved.rates, hasLength(3));
    expect(saved.rates[0].n, onePeriod);
    expect(saved.rates[0].m, twiceADay);
    expect(saved.rates[0].periodUnit, PeriodUnit.day);
    expect(saved.rates[0].unit, TargetUnit.count);
    expect(saved.rates[0].type, TargetType.moreThan);
    expect(saved.rates[1].n, sixHours);
    expect(saved.rates[1].m, oneCount);
    expect(saved.rates[1].periodUnit, PeriodUnit.hour);
    expect(saved.rates[2].n, lifetimeCount);
    expect(saved.rates[2].m, isNull);
    expect(saved.rates[2].periodUnit, PeriodUnit.all);
    expect(saved.rates[2].unit, TargetUnit.count);
    expect(saved.rates[2].type, TargetType.equalTo);

    final reloaded = await repository.shipById(saved.id);
    expect(reloaded.rates, hasLength(3));
    expect(reloaded.rates[0].n, onePeriod);
    expect(reloaded.rates[0].m, twiceADay);
    expect(reloaded.rates[0].periodUnit, PeriodUnit.day);
    expect(reloaded.rates[0].type, TargetType.moreThan);
    expect(reloaded.rates[1].n, sixHours);
    expect(reloaded.rates[1].periodUnit, PeriodUnit.hour);
    expect(reloaded.rates[2].n, lifetimeCount);
    expect(reloaded.rates[2].m, isNull);
    expect(reloaded.rates[2].periodUnit, PeriodUnit.all);
    expect(reloaded.rates[2].type, TargetType.equalTo);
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
        null,
      ),
      rates: [
        countRate(n: onePeriod, m: twiceADay, periodUnit: PeriodUnit.day),
        Rate(
          type: TargetType.equalTo,
          n: lifetimeCount,
          unit: TargetUnit.count,
          m: null,
          periodUnit: PeriodUnit.all,
        ),
      ],
    ))
        .$5;
    final second = (await MemService().save(
      (
        MemViewData(Mem(null, 'second', null, null)),
        <MemItemEntityV1>[],
        null,
        null,
        null,
      ),
      rates: [
        countRate(n: sixHours, m: oneCount, periodUnit: PeriodUnit.hour),
      ],
    ))
        .$5;

    final replaced = (await MemService().save(
      (
        MemViewData.fromEntity(first),
        <MemItemEntityV1>[],
        null,
        null,
        null,
      ),
      rates: [
        countRate(
          n: onePeriod,
          m: threeTimesAWeek,
          periodUnit: PeriodUnit.week,
        ),
      ],
    ))
        .$5;

    expect(replaced.rates, hasLength(1));
    expect(replaced.rates.single.m, threeTimesAWeek);
    expect(replaced.rates.single.periodUnit, PeriodUnit.week);

    final reloaded = await repository.shipById(first.id);
    expect(reloaded.rates, hasLength(1));
    expect(reloaded.rates.single.m, threeTimesAWeek);
    expect(reloaded.rates.single.periodUnit, PeriodUnit.week);

    final kept = (await MemService().save(
      (
        MemViewData.fromEntity(reloaded),
        <MemItemEntityV1>[],
        null,
        null,
        null,
      ),
    ))
        .$5;
    expect(kept.rates.single.m, threeTimesAWeek);
    expect(
        (await repository.shipById(first.id)).rates.single.m, threeTimesAWeek);

    final other = await repository.shipById(second.id);
    expect(other.rates.single.n, sixHours);
    expect(other.rates.single.periodUnit, PeriodUnit.hour);
  });
}
