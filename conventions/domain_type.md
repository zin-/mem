# ドメインは型にする

ドメインの値は、公開した個別の関数にしない。型として定義し、その型が値を持つ。

作れないときは `null` を返す。コンストラクタは外から呼べないようにし、生成は `of` に置く。

親が膨らむなら、サブドメインとして親が持つ。`Mem.dueAt` は `MemDueAt` を返す。

ドメイン型の手続きは、ファイル私有でもトップレベル関数にしない。その型の private メソッドにする。

一つの関数の中だけで繰り返す手続きは、ローカル関数でよい。テストから参照するための公開は `no_meta` のままトップレベル関数でよい。

## Example(具体例)

**❌ 次にやる日時を関数で返す:**

```dart
DateTime? dailyCountDueAt({
  required DateTime? withBase,
  required DateTime? withoutBase,
}) { /* ... */ }
```

**✅ 次にやる日時は型が持つ:**

```dart
class MemDueAt {
  final DateTime at;

  MemDueAt._(this.at);

  static MemDueAt? of({
    required DateTime? withBase,
    required DateTime? withoutBase,
  }) {
    final at = /* withBase か withoutBase */;
    if (at == null) return null;
    return MemDueAt._(at);
  }
}
```

**❌ ファイル私有のトップレベル関数:**

```dart
class ActListGroup {
  static ActListGroup? of({required DateTime at}) {
    final start = _bucketStart(at);
    if (start == null) return null;
    return ActListGroup._(start);
  }
}

DateTime? _bucketStart(DateTime at) { /* ... */ }
```

**✅ 手続きはその型の private メソッド:**

```dart
class ActListGroup {
  static ActListGroup? of({required DateTime at}) {
    final start = _bucketStart(at);
    if (start == null) return null;
    return ActListGroup._(start);
  }

  static DateTime? _bucketStart(DateTime at) { /* ... */ }
}
```

## Relations(関連)

- Entity（永続化される実体とは別）
- Dry（一つの関数の中の手続きはローカル関数）
- `no_meta`（テスト用の公開）
- `NextAtAfterLastAct`
- `CountTarget`
- `MemDueAt`
- `ActListGroup`
