# ルールの索引

本文は `agent-rules/` にある。毎ターン、各行の条件を見る。その条件が今の依頼と作業対象に当たるときだけ、そのファイルの本文を読む。当たらない本文は読まない。

- [安全](agent-rules/safety-guardrails.md): 常に
- [KISS](agent-rules/principal_kiss.md): コード、ルール、ドキュメントを書くか直すとき、またはレビューするとき
- [DRY](agent-rules/principal_dry.md): コードを書くか直すとき、またはレビューするとき
- [No Magic Number](agent-rules/principal_no_magic_number.md): 数値や固定値を書くか直すとき、またはレビューするとき
- [ドメインは型](agent-rules/domain_type.md): ドメインの値や型を書くか直すとき
- [Entity](agent-rules/entity.md): Entity を書くか直すとき
- [一塊の表示](agent-rules/display_component.md): 一塊の表示を書くか直すとき
- [meta パッケージ禁止](agent-rules/no_meta.md): package:meta やテスト用の公開に触れるとき
- [Red-Green](agent-rules/workflow_red_green.md): 機能追加かバグ修正で実装するとき
- [ブランチ](agent-rules/workflow_branch.md): Issue に着手してブランチを切るとき
- [GitHub](agent-rules/workflow_github.md): Issue、PR、Actions、リポジトリを参照するとき
- [コミット](agent-rules/workflow_commit.md): コミットを作るか、コミットの分け方を決めるとき
- [merge](agent-rules/workflow_merge.md): ブランチへ別ブランチを取り込むとき
- [レビュー指摘](agent-rules/workflow_review_fix.md): レビュー指摘を直すとき
- [Material Design 3](agent-rules/material_design_3.md): `lib/**/*.dart` の画面を書くか直すとき
- [固定幅禁止](agent-rules/layout_no_fixed_width.md): `lib/**/*.dart` のレイアウト幅を書くか直すとき
- [service は Flutter に依存しない](agent-rules/service_no_flutter.md): `lib/**/*_service.dart` を書くか直すとき
- [worktree](agent-rules/workflow_worktree.md): 別 Issue のブランチにいるとき、または worktree を使うとき
- [review](agent-rules/review.md): レビューするとき

## ルールを足すとき

- 本文は `agent-rules/<名前>.md` に一つ。frontmatter は付けない。一つの関心ごと。
- 索引に、名前とリンクと、いつ読むかを一行足す。
- 本文を `AGENTS.md`、`.cursor/rules`、`.grok/rules`、`CLAUDE.md` に置かない。ツールごとの複製も足さない。
