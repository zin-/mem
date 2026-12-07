import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mem/databases/database.dart' hide Mem, MemParent;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/settings/constants.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/preference/preference_key.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/date_and_time/period.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  // 回。2の冪なので、ボトムスだけ・デニムだけ・両方のどれか値が重ならない
  const clothesCount = 1;
  const bottomsCount = 2;
  const jeansCount = 4;

  // 時間。1件あたりこの長さ。回数と同じ2の冪になり、和が別の内訳と重ならない
  const actDuration = Duration(hours: 1);

  // 回。今の週の終了以降。週の和に入ると、週の中の服の回数と重ならない
  const outsideCount = 8;

  // 回。1つ前の週。今の週のボトムスに入ると、週の中の和と重ならない
  const previousBottomsCount = 16;

  // 今の期間
  const currentOffset = 0;

  // 1期間過去
  const previousOffset = -1;

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
    DriftDatabaseAccessor.reset();
    Singleton.reset<MemRepository>();
    Singleton.reset<ActRepository>();
    Singleton.reset<ActQueryService>();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
  });

  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<ActRepository>();
    Singleton.reset<ActQueryService>();
  });

  test(
    'jeans acts roll into bottoms and jeans is not its own slice',
    () async {
      final clothes = await MemRepository().receive(Mem(null, '服', null, null));
      final bottoms =
          await MemRepository().receive(Mem(null, 'ボトムス', null, null));
      final jeans = await MemRepository().receive(Mem(null, 'デニム', null, null));
      await MemRepository().receiveParent(
        MemParent(memId: bottoms.id, parentMemId: clothes.id),
      );
      await MemRepository().receiveParent(
        MemParent(memId: jeans.id, parentMemId: bottoms.id),
      );

      Future<void> finished(int memId, int count, DateAndTime start) async {
        for (var index = 0; index < count; index++) {
          final end = start.add(actDuration);
          await ActRepository().receive(
            FinishedAct(
              memId,
              start,
              DateAndTime.from(end, timeOfDay: end),
            ),
          );
        }
      }

      // デニムは別の年。期間で切るとボトムスの和から落ちる
      await finished(clothes.id, clothesCount, DateAndTime(2026, 6, 1, 0));
      await finished(bottoms.id, bottomsCount, DateAndTime(2026, 6, 1, 0));
      await finished(jeans.id, jeansCount, DateAndTime(2020, 3, 1, 0));

      final container = ProviderContainer(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final loaded = await container.read(
        actPieChartProvider((
          memId: clothes.id,
          period: Period.all,
          offset: currentOffset,
        )).future,
      );
      final breakdown = loaded.breakdown;

      expect(breakdown.ownCount.value, clothesCount);
      expect(breakdown.ownDuration.value, actDuration * clothesCount);
      expect(breakdown.children.map((child) => child.memId), [bottoms.id]);
      expect(breakdown.children.single.count, bottomsCount + jeansCount);
      expect(
        breakdown.children.single.duration,
        actDuration * (bottomsCount + jeansCount),
      );
    },
  );

  test(
    'week window keeps acts inside it and drops the rest',
    () async {
      final clothes = await MemRepository().receive(Mem(null, '服', null, null));
      final bottoms =
          await MemRepository().receive(Mem(null, 'ボトムス', null, null));
      final jeans = await MemRepository().receive(Mem(null, 'デニム', null, null));
      await MemRepository().receiveParent(
        MemParent(memId: bottoms.id, parentMemId: clothes.id),
      );
      await MemRepository().receiveParent(
        MemParent(memId: jeans.id, parentMemId: bottoms.id),
      );

      final week = Period.aWeek.toPeriod(
        DateAndTime.now(),
        defaultStartOfDay,
      )!;
      final previous = Period.aWeek.toPeriod(
        DateAndTime.now(),
        defaultStartOfDay,
        offset: -1,
      )!;

      Future<void> finished(int memId, int count, DateAndTime start) async {
        for (var index = 0; index < count; index++) {
          final end = start.add(actDuration);
          await ActRepository().receive(
            FinishedAct(
              memId,
              start,
              DateAndTime.from(end, timeOfDay: end),
            ),
          );
        }
      }

      await finished(clothes.id, clothesCount, week.start);
      await finished(bottoms.id, bottomsCount, week.start);
      await finished(jeans.id, jeansCount, week.start);
      // end は含まない。ここから先は今の週の外
      await finished(clothes.id, outsideCount, week.end);
      await finished(bottoms.id, previousBottomsCount, previous.start);

      final container = ProviderContainer(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(),
          ),
        ],
      );
      addTearDown(container.dispose);

      Future<ActPieChartLoad> load(int offset) => container.read(
            actPieChartProvider((
              memId: clothes.id,
              period: Period.aWeek,
              offset: offset,
            )).future,
          );

      final current = await load(currentOffset);
      expect(current.breakdown.ownCount.value, clothesCount);
      expect(current.breakdown.children.map((child) => child.memId), [
        bottoms.id,
      ]);
      expect(
        current.breakdown.children.single.count,
        bottomsCount + jeansCount,
      );

      final prior = await load(previousOffset);
      expect(prior.breakdown.ownCount.value, 0);
      expect(prior.breakdown.children.single.count, previousBottomsCount);
    },
  );

  test(
    'a parent cycle is not walked again',
    () async {
      final clothes = await MemRepository().receive(Mem(null, '服', null, null));
      final bottoms =
          await MemRepository().receive(Mem(null, 'ボトムス', null, null));
      await MemRepository().receiveParent(
        MemParent(memId: bottoms.id, parentMemId: clothes.id),
      );
      // receiveParent は循環を拒む。保存済みの循環で、辿りが止まらなければ終わらない
      // createdAt は表の必須列。円グラフは読まない
      await db.into(db.memParents).insert(
            MemParentsCompanion.insert(
              memId: clothes.id,
              parentMemId: bottoms.id,
              createdAt: DateTime(2026, 6, 1),
            ),
          );

      // Period.all は日付で切らない。1件が自分の回数になる
      final start = DateAndTime(2026, 6, 1, 0);
      final end = start.add(actDuration);
      await ActRepository().receive(
        FinishedAct(
          clothes.id,
          start,
          DateAndTime.from(end, timeOfDay: end),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          preferenceProvider(startOfDayKey).overrideWith(
            () => _FakeStartOfDay(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final loaded = await container.read(
        actPieChartProvider((
          memId: clothes.id,
          period: Period.all,
          offset: currentOffset,
        )).future,
      );

      expect(loaded.breakdown.ownCount.value, clothesCount);
      expect(loaded.breakdown.children.map((child) => child.memId), [
        bottoms.id,
      ]);
      expect(loaded.breakdown.children.single.count, 0);
      expect(loaded.nameByMemId.keys, {clothes.id, bottoms.id});
    },
  );
}

class _FakeStartOfDay extends Preference<TimeOfDay> {
  @override
  TimeOfDay build(PreferenceKey<TimeOfDay> key) => defaultStartOfDay;
}
