#!/usr/bin/env bash
# docs/openapi.yaml のチェックをまとめて実行する。
#   1. コードのエンドポイントが、すべて仕様書に載っているか（check-endpoints.mjs）
#   2. 実際のレスポンスが、仕様書の型と例に合っているか（openapi.test.mjs）
#
# 普段使う DB（5432）とバックエンド（8080）には触らない。
# 使い捨ての DB をポート 15432 に、バックエンドをポート 18082 に起動し、終わったら片付ける。
# 毎回サンプルデータが入ったばかりの状態からテストする。
set -euo pipefail
cd "$(dirname "$0")"
ROOT=$(cd .. && pwd)
# shellcheck source=../scripts/container.sh
source "$ROOT/scripts/container.sh"
require_engine

PORT=${PORT:-18082}
DB_PORT=${DB_PORT:-15432}
DB_CONTAINER=hiroba-apitest-db
WORK=$(mktemp -d)
BACKEND_PID=

cleanup() {
  if [ -n "$BACKEND_PID" ]; then kill "$BACKEND_PID" 2>/dev/null || true; wait "$BACKEND_PID" 2>/dev/null || true; fi
  "$ENGINE" rm -f "$DB_CONTAINER" >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

[ -d node_modules ] || npm install --silent

echo "== コードのエンドポイントと仕様書の突き合わせ"
node check-endpoints.mjs

echo
echo "== 使い捨ての DB を起動（ポート ${DB_PORT}）"
"$ENGINE" rm -f "$DB_CONTAINER" >/dev/null 2>&1 || true
"$ENGINE" run -d --name "$DB_CONTAINER" -p "$DB_PORT:5432" \
  -e POSTGRES_DB=hiroba -e POSTGRES_USER=hiroba -e POSTGRES_PASSWORD=hiroba \
  docker.io/library/postgres:16 >/dev/null
until "$ENGINE" exec "$DB_CONTAINER" pg_isready -U hiroba -d hiroba >/dev/null 2>&1; do sleep 1; done

echo "== バックエンドをビルドして起動（ポート ${PORT}）"
(cd "$ROOT/backend" && ./mvnw -q -DskipTests package)
JAR=$(ls "$ROOT"/backend/target/hiroba-*.jar | grep -v original | head -1)
java -jar "$JAR" \
  --server.port="$PORT" \
  --spring.datasource.url="jdbc:postgresql://localhost:$DB_PORT/hiroba" \
  --app.upload-dir="$WORK/uploads" \
  > "$WORK/backend.log" 2>&1 &
BACKEND_PID=$!

# サンプルデータは1つのトランザクションで入るので、ログインできれば投入が終わっている
for _ in $(seq 1 60); do
  if curl -fs -o /dev/null -X POST "http://localhost:$PORT/api/auth/login" \
       -H 'Content-Type: application/json' -d '{"email":"taro@example.com","password":"password123"}'; then
    break
  fi
  if ! kill -0 "$BACKEND_PID" 2>/dev/null; then cat "$WORK/backend.log"; exit 1; fi
  sleep 1
done

echo
echo "== API テスト"
API_BASE="http://localhost:$PORT" node --test --test-concurrency=1 openapi.test.mjs
