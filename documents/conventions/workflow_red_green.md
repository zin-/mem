# Red-Green（失敗テスト先行）

機能追加・バグ修正のデフォルト手順は **Red → Green → Refactor** とする。

**1 つの振る舞い = 1 つの To-do** とし、その To-do の中で Red → Green（必要なら Refactor）まで一気にやる。Red だけ・Green だけの To-do に分けない。

analyze（`task lint`、変更ファイルの `flutter analyze`、または `ReadLints`）とテストは、その変更の Red / Green / Refactor の中で実行する。計画の To-do の最後に、analyze とテストだけの項目を置かない。

変更が複数あるとき、最後にまとめて一度通ればよい、ではない。変更ごとに、その変更のテストが失敗または成功することを確認する。

## 手順

1. **Red**: 期待する振る舞いを表すテストを先に書き、`flutter test`（または対象ファイル）で **失敗することを確認** する
2. **Green**: テストが通る **最小** の実装だけを足す。続けてその変更の analyze を実行し、指摘を直す。対象の `flutter test` で **パスすることを確認** する
3. **Refactor**: Green を維持したまま重複・命名・構造を整理する（同一変更でもよい）。整理したあとも、その変更の analyze と対象テストをその場で通す

## Example(具体例)

**❌ Red と Green を別 To-do にする**

1. Red: 週・月の期待を期間件数に変えて失敗確認
2. Green: 期間 Act を取得して表示する

**✅ 1 To-do で Red → Green までやる**

1. 週・月目標は期間の Act を表示する（失敗するテスト → 最小実装 → パスと analyze）

**❌ 実装を並べ、最後の To-do でだけ analyze とテストを実行する**

**✅ 各変更の To-do に、その変更のテストと analyze を含める**

## Red を省略してよい場合

- 振る舞いを変えないリファクタのみ
- 仕様が未確定の調査・スパイク（確定後にテストを足す）

## このリポジトリでの慣習

- テストは `test/` 配下の既存 `*_test.dart` に合わせる（配置・モック・`ProviderContainer` 等）
- 実装は `lib/` 配下
- 1 サイクルは愚鈍に小さく（KISS）。大量のテストと実装を一度に書かない

## Relations(関連)

- KISS
- DRY（テスト内コメントは `principal_dry` に従う）
- `no_meta`（テスト用公開はトップレベル関数等で行う）
- `workflow_commit`（同じ振る舞いの Red → Green は同じコミット）
