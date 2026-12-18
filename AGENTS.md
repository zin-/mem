# ルールの索引

本文は `agent-rules/` にある。従うときは、常に読むファイルを毎ターン開く。

## 常に読む

- [安全](agent-rules/safety-guardrails.md)
- [KISS](agent-rules/principal_kiss.md)
- [DRY](agent-rules/principal_dry.md)
- [No Magic Number](agent-rules/principal_no_magic_number.md)
- [ドメインは型](agent-rules/domain_type.md)
- [Entity](agent-rules/entity.md)
- [一塊の表示](agent-rules/display_component.md)
- [meta パッケージ禁止](agent-rules/no_meta.md)
- [Red-Green](agent-rules/workflow_red_green.md)
- [ブランチ](agent-rules/workflow_branch.md)
- [GitHub](agent-rules/workflow_github.md)
- [コミット](agent-rules/workflow_commit.md)
- [merge](agent-rules/workflow_merge.md)
- [レビュー指摘](agent-rules/workflow_review_fix.md)

## 触るファイルに応じて読む

- `lib/**/*.dart`: [Material Design 3](agent-rules/material_design_3.md)、[固定幅禁止](agent-rules/layout_no_fixed_width.md)
- `lib/**/*_service.dart`: [service は Flutter に依存しない](agent-rules/service_no_flutter.md)

## 状況で読む

- 別 Issue のブランチにいるとき: [worktree](agent-rules/workflow_worktree.md)
- レビューのとき: [review](agent-rules/review.md)

## ルールを足すとき

- 本文は `agent-rules/<名前>.md` に一つ。frontmatter は付けない。一つの関心ごと。
- `AGENTS.md` の索引に、いつ読むかを一行足す。
- どの作業でも外すと壊れるものは「常に読む」。特定のパスを触るときだけで足りるものは「触るファイルに応じて読む」に glob を書く。レビューや worktree のように作業の種類で決まるものは「状況で読む」。
- 本文を `AGENTS.md`、`.cursor/rules`、`.grok/rules`、`CLAUDE.md` に置かない。ツールごとの複製も足さない。
