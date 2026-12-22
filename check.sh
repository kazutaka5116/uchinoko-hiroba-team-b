#!/usr/bin/env bash
# 整形・検査・API のテストをまとめて実行する。E2E は遅いので含めない（e2e で npm test）。
# 途中で失敗しても最後まで実行し、最後に結果をまとめて表示する。1つでも失敗したら終了コード 1。
#
# 整形のずれは、次のコマンドで直せる
#   (cd backend && ./mvnw spotless:apply)
#   (cd frontend && npm run format)
#   (cd e2e && npm run format)
set -uo pipefail

cd "$(dirname "$0")"

# OpenAPI の検査に使う Redocly CLI のバージョン。毎回同じ結果になるように固定する
REDOCLY_VERSION=2.98.0

source scripts/container.sh

for dir in frontend e2e api-test; do
  if [ ! -d "$dir/node_modules" ]; then
    echo "==> ${dir} の依存パッケージをインストールします"
    (cd "$dir" && npm install) || exit 1
  fi
done

results=()
failed=0

# run "項目名" ディレクトリ コマンド...：ディレクトリに移動してコマンドを実行し、結果を記録する
run() {
  local name=$1 dir=$2
  shift 2
  echo
  echo "==> ${name}"
  if (cd "$dir" && "$@"); then
    results+=("OK  ${name}")
  else
    results+=("NG  ${name}")
    failed=1
  fi
}

# API のテストは Testcontainers で DB を起動するので、コンテナの実行環境が動いているかを先に確かめる
api_test() {
  if ! "$ENGINE" info >/dev/null 2>&1; then
    echo "${ENGINE} が起動していません。起動してから、もう一度実行してください" >&2
    return 1
  fi
  ./mvnw -q test
}

run "バックエンド：整形（Spotless）" backend ./mvnw -q spotless:check
run "バックエンド：検査（Checkstyle）" backend ./mvnw -q checkstyle:check
run "フロントエンド：整形（Prettier）" frontend npm run -s format:check
run "フロントエンド：検査（ESLint）" frontend npm run -s lint
run "フロントエンド：型チェック" frontend npm run -s typecheck
run "E2E：整形（Prettier）" e2e npm run -s format:check
run "E2E：検査（ESLint）" e2e npm run -s lint
run "E2E：型チェック" e2e npm run -s typecheck
run "API 仕様書：エンドポイントの抜け" api-test node check-endpoints.mjs
run "API 仕様書：検査（Redocly）" . npx --yes "@redocly/cli@${REDOCLY_VERSION}" lint docs/openapi.yaml
run "API のテスト（Karate）" backend api_test

echo
echo "==> 結果"
printf '  %s\n' "${results[@]}"
if [ "$failed" -ne 0 ]; then
  echo "失敗した項目があります"
  exit 1
fi
echo "すべて通りました"
