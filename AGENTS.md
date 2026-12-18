# ルールの索引

本文は `conventions/` にある。毎ターン、各行の条件を見る。その条件が今の依頼と作業対象に当たるときだけ、そのファイルの本文を読む。当たらない本文は読まない。

- [安全](conventions/safety-guardrails.md): 常に
- [KISS](conventions/principal_kiss.md): コード、ルール、ドキュメントを書くか直すとき、またはレビューするとき
- [DRY](conventions/principal_dry.md): コードを書くか直すとき、またはレビューするとき
- [No Magic Number](conventions/principal_no_magic_number.md): 数値や固定値を書くか直すとき、またはレビューするとき
- [ドメインは型](conventions/domain_type.md): ドメインの値や型を書くか直すとき
- [Entity](conventions/entity.md): Entity を書くか直すとき
- [一塊の表示](conventions/display_component.md): 一塊の表示を書くか直すとき
- [meta パッケージ禁止](conventions/no_meta.md): package:meta やテスト用の公開に触れるとき
- [Red-Green](conventions/workflow_red_green.md): 機能追加かバグ修正で実装するとき
- [ブランチ](conventions/workflow_branch.md): Issue に着手してブランチを切るとき
- [GitHub](conventions/workflow_github.md): Issue、PR、Actions、リポジトリを参照するとき
- [コミット](conventions/workflow_commit.md): コミットを作るか、コミットの分け方を決めるとき
- [merge](conventions/workflow_merge.md): ブランチへ別ブランチを取り込むとき
- [レビュー指摘](conventions/workflow_review_fix.md): レビュー指摘を直すとき
- [Material Design 3](conventions/material_design_3.md): `lib/**/*.dart` の画面を書くか直すとき
- [固定幅禁止](conventions/layout_no_fixed_width.md): `lib/**/*.dart` のレイアウト幅を書くか直すとき
- [service は Flutter に依存しない](conventions/service_no_flutter.md): `lib/**/*_service.dart` を書くか直すとき
- [worktree](conventions/workflow_worktree.md): 別 Issue のブランチにいるとき、または worktree を使うとき
- [review](conventions/review.md): レビューするとき

## ルールを足すとき

- 本文は `conventions/<名前>.md` に一つ。frontmatter は付けない。一つの関心ごと。
- 索引に、名前とリンクと、いつ読むかを一行足す。
- 本文を `AGENTS.md`、`.cursor/rules`、`.grok/rules`、`CLAUDE.md` に置かない。ツールごとの複製も足さない。
