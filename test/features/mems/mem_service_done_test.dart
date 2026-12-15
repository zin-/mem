import 'package:flutter_test/flutter_test.dart';
import 'package:mem/databases/database.dart' hide Mem;
import 'package:mem/features/acts/act.dart';
import 'package:mem/features/acts/act_repository.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';

void main() {
  late MemRepository repository;

  setUp(() {
    final db = AppDatabase.memory();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(db),
    );
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    Singleton.reset<ActRepository>();
    MemService.resetSingleton();
    repository = MemRepository();
  });

  tearDown(() async {
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<TargetRepository>();
    Singleton.reset<ActRepository>();
    MemService.resetSingleton();
  });

  Future<MemEntity> saveMem(Mem mem) async =>
      (await MemService().save((
        MemViewData(mem),
        <MemItemEntityV1>[],
        null,
        null,
        null,
      )))
          .$5;

  Future<void> pause(int memId) => ActRepository().receive(
        PausedAct(memId, DateTime.now()),
      );

  test('doneByMemId reloads a latest act that is not paused', () async {
    final mem = await saveMem(Mem(null, 'paused', null, null));
    await pause(mem.id);

    final done = await MemService().doneByMemId(mem.id);

    expect(done.latestAct, isNot(isA<PausedAct>()));
  });

  test('saving a done mem removes the paused act', () async {
    final mem = await saveMem(Mem(null, 'paused', null, null));
    await pause(mem.id);

    await saveMem(Mem(mem.id, mem.name, DateTime.now(), null));

    final reloaded = await repository.shipById(mem.id, loadLatestAct: true);
    expect(reloaded.latestAct, isNot(isA<PausedAct>()));
  });

  test('saving an undone mem leaves the paused act', () async {
    final mem = await saveMem(Mem(null, 'paused', null, null));
    await pause(mem.id);

    await saveMem(Mem(mem.id, 'renamed', null, null));

    final reloaded = await repository.shipById(mem.id, loadLatestAct: true);
    expect(reloaded.latestAct, isA<PausedAct>());
  });
}
