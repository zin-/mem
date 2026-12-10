import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mem/databases/database.dart' hide Mem, MemItem, MemParent;
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mem_notifications/mem_notification_repository.dart';
import 'package:mem/features/mem_parents/mem_parent.dart';
import 'package:mem/features/mems/list/filter_value.dart';
import 'package:mem/features/mems/list/states.dart';
import '../../entity_factories.dart';
import 'list/helpers.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_client.dart';
import 'package:mem/features/mems/mem_due_at.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mem_service.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mem/features/mems/states.dart';
import 'package:mem/features/settings/preference/keys.dart';
import 'package:mem/features/settings/states.dart';
import 'package:mem/features/targets/target_repository.dart';
import 'package:mem/framework/database/accessor.dart';
import 'package:mem/framework/lazy.dart';
import 'package:mem/framework/repository/drift_repository.dart';
import 'package:mem/framework/singleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MemClient.resetSingleton();
    MemService.resetSingleton();
    Singleton.reset<MemRepository>();
    Singleton.reset<MemNotificationRepository>();
    Singleton.reset<TargetRepository>();
    Singleton.override<DriftDatabaseAccessor>(
      DriftDatabaseAccessor.withDatabase(AppDatabase.memory()),
    );
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    MemClient.resetSingleton();
    MemService.resetSingleton();
    await DriftRepository.close();
    Singleton.reset<MemRepository>();
    Singleton.reset<MemNotificationRepository>();
    Singleton.reset<TargetRepository>();
  });

  MemEntities notifier() => container.read(memEntitiesProvider.notifier);

  MemEntity cachedMem(int id) => container
      .read(memEntitiesProvider)
      .singleWhere((entity) => entity.id == id);

  Future<MemEntity> insertMem(String name) =>
      MemRepository().receive(Mem(null, name, null, null));

  Future<void> deleteMemRow(int id) async {
    final db = DriftDatabaseAccessor().driftDatabase;
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await (db.delete(db.mems)..where((t) => t.id.equals(id))).go();
    await db.customStatement('PRAGMA foreign_keys = ON');
  }

  test(
      'default reload keeps active mems, later reloads grow the cache, and the list follows the filter',
      () async {
    final active = await insertMem('active');
    final archived = await insertMem('archived');
    final done = await insertMem('done');
    await MemRepository().replace(
      archived.updatedWith(archivedAt: () => DateTime(2024, 1, 2)),
    );
    await MemRepository().replace(
      done.updatedWith(update: (mem) => mem.done(DateTime(2024, 1, 3))),
    );

    container.dispose();
    container = ProviderContainer(
      overrides: [
        memEntitiesProvider.overrideWith(() => FakeMemEntities()),
        preferenceProvider(startOfDayKey)
            .overrideWith(() => FakeStartOfDayPreference()),
      ],
    );

    final subscription = container.listen(memListProvider, (_, __) {});
    addTearDown(subscription.close);
    await container.read(loadMemListProvider.future);

    expect(
      container.read(memEntitiesProvider).map((mem) => mem.id).toSet(),
      {active.id},
    );
    expect(sortedMemIds(container), [active.id]);

    container.read(memListFilterStateProvider.notifier).updatedBy(
          const MemListFilterValue(
            showNotArchived: false,
            showArchived: true,
          ),
        );
    await container.read(loadMemListProvider.future);

    expect(
      container.read(memEntitiesProvider).map((mem) => mem.id).toSet(),
      {active.id, archived.id},
    );
    expect(sortedMemIds(container), [archived.id]);

    container.read(memListFilterStateProvider.notifier).updatedBy(
          const MemListFilterValue(
            showNotDone: false,
            showDone: true,
          ),
        );
    await container.read(loadMemListProvider.future);

    expect(
      container.read(memEntitiesProvider).map((mem) => mem.id).toSet(),
      {active.id, archived.id, done.id},
    );
    expect(sortedMemIds(container), [done.id]);
  });

  test('refreshLatestActForMem ignores a missing id and reloads a saved mem',
      () async {
    await notifier().refreshLatestActForMem(-1);
    expect(container.read(memEntitiesProvider), isEmpty);

    final saved = await insertMem('reloaded');
    await notifier().refreshLatestActForMem(saved.id);

    expect(container.read(memEntitiesProvider).single.name, 'reloaded');
  });

  test('undoRemove puts the mem back and removeMem drops it', () async {
    final saved = await insertMem('gone');
    await notifier().loadMemList();

    container.read(removedMemProvider(saved.id).notifier).updatedBy(
          MemViewData(Mem(saved.id, 'back', null, null)),
        );
    await notifier().undoRemove(saved.id);
    expect(container.read(memEntitiesProvider).single.name, 'back');

    await notifier().removeMem(saved.id, []);
    expect(container.read(memEntitiesProvider), isEmpty);
  });

  test('removeMem keeps the mem and items for undo', () async {
    final saved = await insertMem('gone');
    await notifier().loadMemList();
    final items = [
      MemItemEntityV1(MemItem(saved.id, MemItemType.memo, 'note')),
    ];

    await notifier().removeMem(saved.id, items);

    expect(container.read(memEntitiesProvider), isEmpty);
    expect(
      container.read(removedMemProvider(saved.id))?.value.name,
      'gone',
    );
    expect(container.read(removedMemItemsProvider(saved.id)), items);
  });

  test('archive and unarchive update state, and ignore an unknown id',
      () async {
    final saved = await insertMem('live');
    await notifier().loadMemList();

    await notifier().archive(null);
    expect(container.read(memEntitiesProvider).single.archivedAt, isNull);

    await notifier().archive(saved.id);
    expect(container.read(memEntitiesProvider).single.archivedAt, isNotNull);

    await notifier().unarchive(null);
    expect(container.read(memEntitiesProvider).single.archivedAt, isNotNull);

    await notifier().unarchive(saved.id);
    expect(container.read(memEntitiesProvider).single.archivedAt, isNull);
  });

  test('loadDetail caches parent links and does not replace a cached mem',
      () async {
    final parent = await insertMem('Parent');
    final child = await insertMem('Child');
    final other = await insertMem('Other');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );
    await MemRepository().receiveParent(
      MemParent(memId: other.id, parentMemId: child.id),
    );
    notifier().upsert([
      parent.updatedWith(
        update: (mem) => Mem(mem.id, 'kept', mem.doneAt, mem.period),
      ),
    ]);

    final first = notifier().loadDetail(child.id);
    final second = notifier().loadDetail(child.id);
    expect(second, same(first));
    await first;

    final loadedChild = cachedMem(child.id);
    expect(loadedChild.parentsLoaded, isTrue);
    expect(loadedChild.parentMemId, parent.id);
    expect(loadedChild.childMemIds, [other.id]);
    expect(cachedMem(parent.id).name, 'kept');
    expect(cachedMem(parent.id).parentsLoaded, isFalse);
    expect(cachedMem(other.id).name, 'Other');
    expect(cachedMem(other.id).parentsLoaded, isFalse);

    await MemRepository().wasteParents(memId: child.id);
    await notifier().loadDetail(child.id);

    expect(cachedMem(child.id).parentsLoaded, isTrue);
    expect(cachedMem(child.id).parentMemId, isNull);
    expect(cachedMem(child.id).childMemIds, [other.id]);
    expect(cachedMem(parent.id).name, 'kept');

    await notifier().loadByMemId(child.id);

    expect(cachedMem(child.id).parentsLoaded, isTrue);
    expect(cachedMem(child.id).parentMemId, isNull);
    expect(cachedMem(child.id).childMemIds, [other.id]);
  });

  test('loadByMemId and loadDetail leave state empty when the mem is gone',
      () async {
    expect(await notifier().loadByMemId(1), isNull);
    expect(container.read(memEntitiesProvider), isEmpty);

    await notifier().loadDetail(1);
    expect(container.read(memEntitiesProvider), isEmpty);
  });

  test('loadDetail stops when a cached mem row is already gone', () async {
    final saved = await insertMem('gone');
    notifier().upsert([saved]);
    await deleteMemRow(saved.id);

    await notifier().loadDetail(saved.id);

    expect(cachedMem(saved.id).parentsLoaded, isTrue);
  });

  test('loadDetail skips a parent mem that is already gone', () async {
    final parent = await insertMem('Parent');
    final child = await insertMem('Child');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );
    await deleteMemRow(parent.id);

    await notifier().loadDetail(child.id);

    final loadedChild = cachedMem(child.id);
    expect(loadedChild.parentsLoaded, isTrue);
    expect(loadedChild.parentMemId, parent.id);
    expect(
      container.read(memEntitiesProvider).where((e) => e.id == parent.id),
      isEmpty,
    );
  });

  test('doneMem and undoneMem update state', () async {
    final saved = await insertMem('open');
    await notifier().loadMemList();

    await notifier().doneMem(saved.id);
    expect(container.read(memEntitiesProvider).single.doneAt, isNotNull);

    await notifier().undoneMem(saved.id);
    expect(container.read(memEntitiesProvider).single.doneAt, isNull);
  });

  test('refreshes parent ids with undone children after list and mem changes',
      () async {
    final parent = await insertMem('parent');
    final child = await insertMem('child');
    await MemRepository().receiveParent(
      MemParent(memId: child.id, parentMemId: parent.id),
    );

    Set<int> parentIds() =>
        container.read(parentMemIdsWithUndoneChildrenProvider);

    expect(parentIds(), isEmpty);

    await notifier().loadMemList();
    expect(parentIds(), {parent.id});

    await notifier().doneMem(child.id);
    expect(parentIds(), isEmpty);

    await notifier().undoneMem(child.id);
    expect(parentIds(), {parent.id});

    await notifier().archive(child.id);
    expect(parentIds(), isEmpty);

    await notifier().unarchive(child.id);
    expect(parentIds(), {parent.id});

    await notifier().removeMem(child.id, []);
    expect(parentIds(), isEmpty);
  });

  test('ship upsert keeps a computed dueAt, including when there is none', () {
    // 時刻。この 9:00 を計算済みの期限として、ship のあとも残す
    final dueAt = MemDueAt.from(DateTime(2024, 10, 12, 9))!;
    final held = Lazy<MemDueAt?>.of(dueAt);
    final none = Lazy<MemDueAt?>.of(null);
    notifier().upsert([
      savedMem(id: 1, name: 'with-due').updatedWith(dueAt: () => held),
      savedMem(id: 2, name: 'no-due').updatedWith(dueAt: () => none),
    ]);

    notifier().upsert([
      savedMem(id: 1, name: 'shipped-with-due'),
      savedMem(id: 2, name: 'shipped-no-due'),
    ]);

    final keptDue = cachedMem(1);
    expect(keptDue.name, 'shipped-with-due');
    expect(keptDue.dueAt, held);

    final keptNone = cachedMem(2);
    expect(keptNone.name, 'shipped-no-due');
    expect(keptNone.dueAt, none);

    // 時刻。9:00 とは別なので、載っている計算が置き換わる
    final replacedAt = MemDueAt.from(DateTime(2024, 10, 12, 15))!;
    final replaced = Lazy<MemDueAt?>.of(replacedAt);
    notifier().upsert([
      savedMem(id: 1, name: 'replaced').updatedWith(dueAt: () => replaced),
    ]);

    final replacedMem = cachedMem(1);
    expect(replacedMem.name, 'replaced');
    expect(replacedMem.dueAt, replaced);

    notifier().upsert([savedMem(id: 3, name: 'uncomputed')]);
    expect(cachedMem(3).dueAt, Lazy<MemDueAt?>.uncomputed());
  });
}
