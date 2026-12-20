import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mem/features/mem_preposts/mem_prepost_entity.dart';
import 'package:mem/features/mem_preposts/mem_prepost_state.dart';
import 'package:mem/features/mems/mem.dart';
import 'package:mem/features/mems/mem_view_data.dart';
import 'package:mem/features/mems/states.dart';

void main() {
  test('removedMemDetail includes loaded preposts', () async {
    const memId = 1;
    const targetMemId = 2;
    // 分。前後関係の待ち時間
    const minutes = 5;
    final prepost = MemPrePostEntityV1.by(memId, targetMemId, minutes);

    final container = ProviderContainer(
      overrides: [
        memPrePostEntitiesByMemIdProvider(memId).overrideWith(
          () => _FakeMemPrePostEntitiesByMemId([prepost]),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.read(removedMemProvider(memId).notifier).updatedBy(
          MemViewData(Mem(memId, 'gone', null, null)),
        );
    await container.read(memPrePostEntitiesByMemIdProvider(memId).future);

    final detail = container.read(removedMemDetailProvider(memId));
    expect(detail?.$1.value.name, 'gone');
    expect(detail?.$4, [prepost]);
  });
}

class _FakeMemPrePostEntitiesByMemId extends MemPrePostEntitiesByMemId {
  final Iterable<MemPrePostEntityV1> _entities;

  _FakeMemPrePostEntitiesByMemId(this._entities);

  @override
  Future<Iterable<MemPrePostEntityV1>> build(int? memId) async => _entities;
}
