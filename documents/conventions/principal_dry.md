# Dry(Don't Repeat Yourself)

同じことを複数記述・定義してはならない

## Example(具体例)

### 同様の実装

ドメインが異なっている場合を除き、コードの重複はするべきではない

同じ処理を複数箇所で使うなら、ローカル変数やローカル関数にまとめて単一の定義にする。呼び出しごとに引数が違っても、共通部分はそこに置く。

**❌ 同じ更新を各所に書く:**

```dart
onChanged: (value) => ref
    .read(memListFilterStateProvider.notifier)
    .updatedBy(filter.copyWith(showNotArchived: value)),
onChanged: (value) => ref
    .read(memListFilterStateProvider.notifier)
    .updatedBy(filter.copyWith(showArchived: value)),
```

**✅ 共通の更新をローカル関数にする:**

```dart
void update(MemListFilterValue value) =>
    ref.read(memListFilterStateProvider.notifier).updatedBy(value);

onChanged: (value) => update(filter.copyWith(showNotArchived: value)),
onChanged: (value) => update(filter.copyWith(showArchived: value)),
```

### 実装とコメント

**❌ 不要なコメント（書いてはいけない）:**
```dart
// ユーザー情報を取得する
final user = getUser();
// データベースに保存する
await saveToDatabase(user);
```

**✅ 必要なコメント（書くべき）:**
```dart
// パフォーマンスのため、バッチ処理で一括更新
// 個別更新だとN+1問題が発生するため
await batchUpdate(users);
```

**❌ 関数名で言えることをコメントする:**
```dart
// 宣言順が後の期間の方が長い
bool isLongerThan(Period other) => index > other.index;
```

**✅ 比較の意味は関数名が持つ:**
```dart
bool isLongerThan(Period other) => index > other.index;
```

**原則**: コードが「何をしているか」は自明。コメントは「なぜそうしたか」のみ書く

**テストコードでの注意:**
```dart
// ❌ 不要: 何をテストしているかの説明
// Textウィジェットの内容を検証
expect(textWidget.data, equals(expectedText));

// ❌ 不要: 何をしているかの説明
// 開始時刻の値がデフォルト値（12:00 AM）であることを確認
final startOfDayValue = tester.widget<Text>(textWidgets.at(index)).data;

// ✅ 必要: なぜその順番で検証するかの理由
// AppBarのタイトルが最後（8番目）に来るため
final titleText = _getTextWidget(tester, _TestConstants.appBarTitleIndex);
```

固定値の意味（単位と、なぜその大きさか）は `principal_no_magic_number` に従い、定義の隣に書く。

**コメント禁止パターン:**
- `// 〜を取得する`
- `// 〜を検証する`
- `// 〜を確認する`
- `// 〜を設定する`
- `// 〜を表示する`

**コメント許可パターン:**
- `// なぜその実装にしたか`
- `// なぜその順番なのか`
- `// なぜその値なのか`
- `// なぜその処理が必要なのか`

## Relations(関連)

- SSOT(Single Source Of Trues)
