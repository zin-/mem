import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem, MemParent;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/acts/act_query_service.dart';
import 'package:mem/features/acts/pie_chart/act_pie_chart_provider.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/date_and_time/date_and_time.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  // 回。2の冪なので、ボトムスだけ・デニムだけ・両方のどれか値が重ならない
  const clothesCount = 1;
  const bottomsCount = 2;
  const jeansCount = 4;

  // 時間。1件あたりこの長さ。回数と同じ2の冪になり、和が別の内訳と重ならない
  const actDuration = Duration(hours: 1);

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

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final loaded =
          await container.read(actPieChartProvider(clothes.id).future);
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
}
