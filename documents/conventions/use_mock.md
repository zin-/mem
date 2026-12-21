# Mock が必要なら Mock を使う

テストで Repository や Client など依存先を差し替えるときは、mockito の Mock を使う。`@GenerateMocks` で生成し、呼ぶメソッドは `when` で返す。

手書きの stub や、何もしない実装クラスは置かない。

## Example(具体例)

**❌ 何もしない Repository を手で書く:**

```dart
class SilentActCounterRepository extends ActCounterRepository {
  @override
  Future<void> replace(ActCounterEntity entity) async {}
}

ActsClient(
  actCounterRepository: SilentActCounterRepository(),
);
```

**✅ `@GenerateMocks` で Mock を作り、呼ぶメソッドを stub する:**

```dart
@GenerateMocks([ActCounterRepository])
import 'skip_act_by_states_test.mocks.dart';

final mockActCounterRepository = MockActCounterRepository();
when(mockActCounterRepository.replace(any)).thenAnswer((_) async {});

ActsClient(
  actCounterRepository: mockActCounterRepository,
);
```

## Relations(関連)

- `documents/test.md`（Service の依存先は Mock や Fake に差し替える）
- KISS
