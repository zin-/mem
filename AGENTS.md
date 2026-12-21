# ルールの索引

本文は `documents/conventions/` にある。索引の節は次の四つ。毎ターン、見出しから見る。見出しが今の依頼と作業対象に当たらない節は、中を見ない。当たる節では、行に条件がなければ本文を読む。行に条件があれば、それにも当たるときだけ本文を読む。

## 常に

- [安全](documents/conventions/safety-guardrails.md)

## コード、ルール、ドキュメントを書くか直すとき、またはレビューするとき

- [KISS](documents/conventions/principal_kiss.md)
- [DRY](documents/conventions/principal_dry.md)
- [No Magic Number](documents/conventions/principal_no_magic_number.md): 数値や固定値を書くか直すとき、またはレビューするとき

## 行の対象を書くか直すとき

- [ドメインは型](documents/conventions/domain_type.md): ドメインの値や型
- [Entity](documents/conventions/entity.md): Entity
- [一塊の表示](documents/conventions/display_component.md): 一塊の表示
- [meta パッケージ禁止](documents/conventions/no_meta.md): package:meta やテスト用の公開
- [Material Design 3](documents/conventions/material_design_3.md): `lib/**/*.dart` の画面
- [固定幅禁止](documents/conventions/layout_no_fixed_width.md): `lib/**/*.dart` のレイアウト幅
- [service は Flutter に依存しない](documents/conventions/service_no_flutter.md): `lib/**/*_service.dart`
- [Mock を使う](documents/conventions/use_mock.md): テストで依存を差し替えるとき、またはそのテストをレビューするとき

## 行の作業に当たるとき

- [Red-Green](documents/conventions/workflow_red_green.md): 機能追加かバグ修正で実装するとき
- [ブランチ](documents/conventions/workflow_branch.md): Issue に着手してブランチを切るとき
- [GitHub](documents/conventions/workflow_github.md): Issue、PR、Actions、リポジトリを参照するとき
- [コミット](documents/conventions/workflow_commit.md): コミットを作るか、コミットの分け方を決めるとき
- [merge](documents/conventions/workflow_merge.md): ブランチへ別ブランチを取り込むとき
- [レビュー指摘](documents/conventions/workflow_review_fix.md): レビュー指摘を直すとき
- [worktree](documents/conventions/workflow_worktree.md): 別 Issue のブランチにいるとき、または worktree を使うとき
- [review](documents/conventions/review.md): レビューするとき

## ルールを足すとき

- 本文は `documents/conventions/<名前>.md` に一つ。frontmatter は付けない。一つの関心ごと。
- 当たる節に一行足す。節の見出しと同じ条件なら名前とリンクだけ。狭い条件なら行に書く。
- 本文を `AGENTS.md`、`.cursor/rules`、`.grok/rules`、`CLAUDE.md` に置かない。ツールごとの複製も足さない。
