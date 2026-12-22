#!/usr/bin/env bash
# 受け入れテスト（e2e/features/ の feature・ステップ定義・support）が、基準のコミットから変わっていないかを確かめる。
# 変わっていれば終了コード 1。/atdd の手順 5 で、実装をコミットする前に実行する。
#
#   .claude/skills/atdd/scripts/check-tests-unchanged.sh [基準のコミット]
#
# 基準のコミットを省くと HEAD（手順 3 でテストをコミットした直後なら、そのコミット）と比べる。
# 手順 3 のあとにコミットを足した場合は、テストのコミットを渡す。
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

BASE="${1:-HEAD}"
TARGET="e2e/features/"

if ! git rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null; then
  echo "基準のコミットが見つかりません：${BASE}" >&2
  exit 2
fi

failed=0

# 変更・削除（ステージ済みかどうかに関わらず、作業ツリーと基準のコミットを比べる）
if ! git diff --quiet "$BASE" -- "$TARGET"; then
  echo "NG  ${TARGET} が ${BASE} から変わっています：" >&2
  git diff --stat "$BASE" -- "$TARGET" >&2
  failed=1
fi

# git diff には出ない、まだ追跡していない新しいファイル
untracked=$(git ls-files --others --exclude-standard -- "$TARGET")
if [ -n "$untracked" ]; then
  echo "NG  ${TARGET} に新しいファイルがあります：" >&2
  echo "$untracked" | sed 's/^/  /' >&2
  failed=1
fi

if [ "$failed" -ne 0 ]; then
  echo "受け入れテストは変えずに実装してください。テストを変える必要があるなら、変えずに人に報告して止まってください" >&2
  exit 1
fi

echo "OK  ${TARGET} は ${BASE}（$(git rev-parse --short "$BASE")）から変わっていません"
