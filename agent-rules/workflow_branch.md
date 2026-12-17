# タスク開始時のブランチ

Issue に着手するときは、実装の前に最新の `main` からローカルブランチを切る。`main` 上では実装しない。

## 前提

- 作業ツリーはクリーン。未コミットの変更があるときはブランチを切らず、状態を報告する
- 別の Issue のブランチにいるときは `workflow_worktree` の作業中の確認に従い、作業中と確認できたとき、または Issue のリンクと worktree の使用を一緒に頼まれたときは、このディレクトリのブランチを切り替えない
- `main` に切り替えて `git pull` し、`origin/main` の最新にしてから切る。fast-forward でないときは切らず、状態を報告する
- `main` が別の worktree で checkout されているときは切り替えない。`git fetch origin main` し、`origin/main` から `--no-track` で切る
- 作成はローカルのみ。`git push` はしない
- 新しいブランチは upstream を持たない。`origin/main` を追跡させない。同名のリモートブランチは、あとで push するときに作る

## 名前

`{種別}/{issue番号}-{内容}`

- 種別は変更の性質: `feat` / `fix` / `refactor` / `ci`
- 内容は短い kebab-case

```bash
git checkout main
git pull
git checkout -b feat/683-hours-after-last-act
```

`main` が別の worktree にあるとき:

```bash
git fetch origin main
git checkout --no-track -b feat/683-hours-after-last-act origin/main
```

## Example(具体例)

**❌ `origin/main` を追跡して切る:**

```bash
git checkout -b feat/683-hours-after-last-act origin/main
```

upstream が `origin/main` になり、同名のリモートブランチを作る追跡にならない。すでに付いているときは `git branch --unset-upstream` で外す。

**✅ `--no-track` で切り、upstream を持たせない:**

```bash
git fetch origin main
git checkout --no-track -b feat/683-hours-after-last-act origin/main
```

## Relations(関連)

- `safety-guardrails`（push などの外部書き込みはしない）
- `workflow_worktree`（別の Issue のブランチにいるときは、そちらの作業中の確認に従う）
