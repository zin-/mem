# No Magic Number

数値や固定値を使用箇所に直書きしない。

必要なら一箇所に名前を付けて定義し、すべての使用箇所はそこを参照する。

- レイアウトの固定値は `lib/values/dimens.dart`（`_pagePaddingValue` や `defaultNavigationBarHeight` がある場所）
- それ以外は、その値の意味が属する定義の隣

既存コードの一括置換はしない。新たに書く箇所と、その変更で触った箇所だけ従う。

## Example(具体例)

**❌ 見出しに高さと水平パディングを直書きする:**

```dart
header: Container(
  height: 60.0,
  padding: EdgeInsets.symmetric(horizontal: 16.0),
)
```

**✅ 高さと水平パディングは `dimens.dart` の定数を参照する:**

```dart
// lib/values/dimens.dart
const sectionHeaderHeight = 60.0;
const sectionHeaderHorizontalPadding = EdgeInsets.symmetric(
  horizontal: _pagePaddingValue,
);

header: Container(
  height: sectionHeaderHeight,
  padding: sectionHeaderHorizontalPadding,
)
```

## テスト

テストの固定値は、定義の隣にその意味を書く。名前は参照用であり、単位や、なぜその大きさなのかはコメントが持つ。

既存テストの一括置換はしない。新たに書く固定値と、その変更で触った固定値だけ従う。

**❌ 名前だけで、速さと距離の意味が分からない:**

```dart
const _flingSpeed = 1000.0;
const _pageFlingDistance = 300.0;
```

**✅ 単位と、その大きさである理由を書く:**

```dart
// px/秒。ページ送りの速度閾値より大きいので、離したページの隣へスナップする
const _flingSpeed = 1000.0;
// px。テスト画面（高さ 600）の1ページより短い。超えると2ページ進む
const _pageFlingDistance = 300.0;
```

## Relations(関連)

- Dry(Don't Repeat Yourself)（コメントは「なぜその値なのか」）
- `lib/values/dimens.dart`
