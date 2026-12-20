import '../../../entity_factories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_items/mem_item.dart';
import 'package:mem/features/mem_items/mem_item_entity.dart';
import 'package:mem/features/mems/detail/states.dart';
import 'package:mem/features/mems/mem_entity.dart';
import 'package:mem/features/mems/mem_repository.dart';
import 'package:mem/features/mems/mems_state.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'states_test.mocks.dart';

class _FakeMemEntities extends MemEntities {
  final Iterable<MemEntity> _initial;

  _FakeMemEntities(this._initial);

  @override
  Iterable<MemEntity> build() => _initial;
}

SavedMemItemEntityV1 _savedMemItem({
  required int id,
  required int memId,
  String value = 'memo',
}) {
  final now = DateTime(2024, 6, 1);
  return SavedMemItemEntityV1.fromEntityV2(
    MemItemEntity(
      memId,
      MemItemType.memo,
      value,
      id,
      now,
      now,
      null,
    ),
  );
}

@GenerateMocks([
  MemRepository,
])
void main() {
  final mockMemRepository = MockMemRepository();

  void whenShip({int? id, List<MemEntity> mems = const []}) {
    when(mockMemRepository.ship(
      id: id ?? anyNamed('id'),
      archived: anyNamed('archived'),
      done: anyNamed('done'),
      offset: anyNamed('offset'),
      limit: anyNamed('limit'),
      loadLatestAct: anyNamed('loadLatestAct'),
    )).thenAnswer((_) async => mems);
  }

  setUp(() {
    reset(mockMemRepository);

    MemRepository(mock: mockMemRepository);

    whenShip();
    when(mockMemRepository.shipById(
      any,
      loadLatestAct: anyNamed('loadLatestAct'),
    )).thenThrow(Exception('shipById not stubbed'));
  });

  ProviderContainer containerFor({
    Iterable<MemEntity> mems = const [],
  }) {
    return ProviderContainer(
      overrides: [
        memEntitiesProvider.overrideWith(() => _FakeMemEntities(mems)),
      ],
    );
  }

  group('editingMemByMemIdProvider', () {
    test('starts empty and syncs when mem loads', () {
      const memId = 1;
      final container = containerFor();
      addTearDown(container.dispose);

      final before = container.read(editingMemByMemIdProvider(memId));
      expect(before.value.name, '');

      container.read(memEntitiesProvider.notifier).upsert([
        savedMem(id: memId, name: 'Loaded mem'),
      ]);

      final after = container.read(editingMemByMemIdProvider(memId));
      expect(after.value.name, 'Loaded mem');
    });
  });

  group('memItemsByMemIdProvider', () {
    test('uses existing mem item from MemEntity.items', () {
      const memId = 1;
      final existing = _savedMemItem(id: 10, memId: memId, value: 'existing');
      final container = containerFor(
        mems: [
          savedMem(id: memId, name: 'cached').updatedWith(
            items: () => [existing.toEntityV2()],
          ),
        ],
      );
      addTearDown(container.dispose);

      final items = container.read(memItemsByMemIdProvider(memId));

      expect(items.single, isA<SavedMemItemEntityV1>());
      expect((items.single as SavedMemItemEntityV1).id, existing.id);
      expect(items.single.value.value, 'existing');
    });

    test('does not keep memo after new mem editing is disposed', () async {
      final container = containerFor();
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(null), (_, __) {});
      final current = container.read(memItemsByMemIdProvider(null)).single;
      container.read(memItemsByMemIdProvider(null).notifier).upsertAll(
        [current.copiedWith(value: () => 'previous memo')],
        (a, b) => a.value.type == b.value.type,
      );

      expect(
        container.read(memItemsByMemIdProvider(null)).single.value.value,
        'previous memo',
      );

      sub.close();
      await container.pump();

      expect(
        container.read(memItemsByMemIdProvider(null)).single.value.value,
        '',
      );
    });

    test('does not ship when saved items are already on the mem', () async {
      const memId = 1;
      final existing = _savedMemItem(id: 10, memId: memId, value: 'existing');
      final mem = savedMem(id: memId, name: 'cached').updatedWith(
        items: () => [existing.toEntityV2()],
      );
      final shipped = savedMem(id: memId, name: 'cached').updatedWith(
        items: () => [
          _savedMemItem(id: 10, memId: memId, value: 'shipped').toEntityV2(),
        ],
      );
      whenShip(id: memId, mems: [shipped]);
      when(mockMemRepository.shipById(
        memId,
        loadLatestAct: anyNamed('loadLatestAct'),
      )).thenAnswer((_) async => shipped);

      final container = containerFor(mems: [mem]);
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(memId), (_, __) {});
      addTearDown(sub.close);
      await container.pump();

      verifyNever(mockMemRepository.ship(
        id: memId,
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        offset: anyNamed('offset'),
        limit: anyNamed('limit'),
        loadLatestAct: anyNamed('loadLatestAct'),
      ));
      verifyNever(mockMemRepository.shipById(
        memId,
        loadLatestAct: anyNamed('loadLatestAct'),
      ));
      expect(
        container.read(memEntitiesProvider).single.items!.single.value,
        'existing',
      );
      expect(
        container.read(memItemsByMemIdProvider(memId)).single.value.value,
        'existing',
      );
    });

    test('copies loaded mem items into the draft once when none are cached',
        () async {
      const memId = 1;
      final shipped = MemItemEntity(
        memId,
        MemItemType.memo,
        'shipped',
        10,
        DateTime(2024, 6, 1),
        DateTime(2024, 6, 1),
        null,
      );
      whenShip(
        id: memId,
        mems: [
          savedMem(id: memId, name: 'loaded').updatedWith(
            items: () => [shipped],
          ),
        ],
      );

      final container = containerFor();
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(memId), (_, __) {});
      addTearDown(sub.close);

      expect(
        container.read(memItemsByMemIdProvider(memId)).single.value.value,
        '',
      );

      await container.pump();

      expect(
        container.read(memEntitiesProvider).single.items!.single.value,
        'shipped',
      );
      final copied = container.read(memItemsByMemIdProvider(memId)).single;
      expect(copied, isA<SavedMemItemEntityV1>());
      expect((copied as SavedMemItemEntityV1).id, shipped.id);
      expect(copied.value.value, 'shipped');

      container.read(memItemsByMemIdProvider(memId).notifier).upsertAll(
        [copied.copiedWith(value: () => 'editing')],
        (item, updating) => item.value.type == updating.value.type,
      );
      container.read(memEntitiesProvider.notifier).upsert([
        container.read(memEntitiesProvider).single.updatedWith(
              items: () => [
                _savedMemItem(id: shipped.id, memId: memId, value: 'later')
                    .toEntityV2(),
              ],
            ),
      ]);

      expect(
        container.read(memItemsByMemIdProvider(memId)).single.value.value,
        'editing',
      );
      expect(
        container.read(memEntitiesProvider).single.items!.single.value,
        'later',
      );
      verify(mockMemRepository.ship(
        id: memId,
        archived: anyNamed('archived'),
        done: anyNamed('done'),
        offset: anyNamed('offset'),
        limit: anyNamed('limit'),
        loadLatestAct: true,
      )).called(1);
    });

    test('keeps an edited draft when saved items arrive', () async {
      const memId = 1;
      final shipped = MemItemEntity(
        memId,
        MemItemType.memo,
        'shipped',
        10,
        DateTime(2024, 6, 1),
        DateTime(2024, 6, 1),
        null,
      );
      whenShip(
        id: memId,
        mems: [
          savedMem(id: memId, name: 'loaded').updatedWith(
            items: () => [shipped],
          ),
        ],
      );

      final container = containerFor();
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(memId), (_, __) {});
      addTearDown(sub.close);

      container.read(memItemsByMemIdProvider(memId).notifier).updatedBy([
        MemItemEntityV1(MemItem(memId, MemItemType.memo, 'typing')),
      ]);

      await container.pump();

      expect(
        container.read(memItemsByMemIdProvider(memId)).single.value.value,
        'typing',
      );
    });

    test('does not copy saved items onto a draft that already has two rows',
        () async {
      const memId = 1;
      final shipped = MemItemEntity(
        memId,
        MemItemType.memo,
        'shipped',
        10,
        DateTime(2024, 6, 1),
        DateTime(2024, 6, 1),
        null,
      );
      whenShip(
        id: memId,
        mems: [
          savedMem(id: memId, name: 'loaded').updatedWith(
            items: () => [shipped],
          ),
        ],
      );

      final container = containerFor();
      addTearDown(container.dispose);

      final sub = container.listen(memItemsByMemIdProvider(memId), (_, __) {});
      addTearDown(sub.close);

      container.read(memItemsByMemIdProvider(memId).notifier).updatedBy([
        MemItemEntityV1(MemItem(memId, MemItemType.memo, '')),
        MemItemEntityV1(MemItem(memId, MemItemType.memo, 'second')),
      ]);

      await container.pump();

      expect(
        container.read(memItemsByMemIdProvider(memId)).map((item) => item.value.value),
        ['', 'second'],
      );
      expect(
        container.read(memEntitiesProvider).single.items!.single.value,
        'shipped',
      );
    });
  });
}
