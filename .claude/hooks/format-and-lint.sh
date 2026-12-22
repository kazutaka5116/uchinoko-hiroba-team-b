#!/usr/bin/env bash
# PostToolUse（Write / Edit）のフック：編集したファイルを整形し、Linter で検査する。
# - backend の Java：Spotless で整形 → Checkstyle で検査
# - frontend・e2e：Prettier で整形 → ESLint で検査（JS/TS のみ）
# - それ以外のファイルは何もしない
# 違反があれば終了コード 2 で内容を返し、Claude に直させる。
# 同じ違反で MAX_SAME_FAILURES 回続けて返したら、それ以上は返さず、人に報告する。
set -uo pipefail

source "$(dirname "$0")/lib.sh"

input=$(cat)
file=$(echo "$input" | json_get tool_input.file_path)
session=$(echo "$input" | json_get session_id)

[ -n "$file" ] && [ -f "$file" ] || exit 0
case "$file" in
  "$PROJECT_DIR"/*) rel=${file#"$PROJECT_DIR"/} ;;
  *) exit 0 ;; # プロジェクトの外のファイル
esac

# 正規表現の特殊文字をエスケープする（Spotless の spotlessFiles は正規表現で指定する）
regex_escape() {
  printf '%s' "$1" | sed 's/[.[\*^$()+?{|]/\\&/g'
}

output=""
status=0
case "$rel" in
  backend/src/main/java/*.java | backend/src/test/java/*.java)
    src_rel=${rel#backend/src/main/java/}
    src_rel=${src_rel#backend/src/test/java/}
    output=$(cd "$PROJECT_DIR/backend" && ./mvnw -q spotless:apply checkstyle:check \
      -DspotlessFiles="$(regex_escape "$file")" -Dcheckstyle.includes="$src_rel" 2>&1)
    status=$?
    # Maven の案内や JVM の警告は省き、違反の行だけを返す
    output=$(echo "$output" | grep -E '^\[ERROR\]' | grep -vE 'To see the full stack trace|Re-run Maven|For more information|\[Help 1\]|^\[ERROR\] *$|-> \[Help')
    ;;
  frontend/* | e2e/*)
    dir=${rel%%/*}
    pkg_rel=${rel#*/}
    bin="$PROJECT_DIR/$dir/node_modules/.bin"
    [ -x "$bin/prettier" ] || exit 0 # npm install 前
    output=$(cd "$PROJECT_DIR/$dir" && "$bin/prettier" --write --ignore-unknown --log-level warn "$pkg_rel" 2>&1)
    status=$?
    if [ $status -eq 0 ]; then
      case "$pkg_rel" in
        *.ts | *.tsx | *.js | *.mjs | *.cjs)
          output=$(cd "$PROJECT_DIR/$dir" && "$bin/eslint" --max-warnings 0 --no-warn-ignored "$pkg_rel" 2>&1)
          status=$?
          ;;
      esac
    fi
    ;;
  *)
    exit 0
    ;;
esac

key="format-and-lint:$rel"
if [ $status -eq 0 ]; then
  failure_clear "$key"
  exit 0
fi

count=$(failure_count "$key" "$output" "$session")
if [ "$count" -gt "$MAX_SAME_FAILURES" ]; then
  # 人（画面）には systemMessage で、Claude には additionalContext で、直すのをやめて報告するよう伝える
  node -e '
    const [rel, count, output] = process.argv.slice(1)
    console.log(JSON.stringify({
      systemMessage: `${rel} の整形・検査で、同じ違反が ${count} 回続きました。自動で直させるのをやめます。確認してください。\n${output}`,
      hookSpecificOutput: {
        hookEventName: "PostToolUse",
        additionalContext: `${rel} の整形・検査で、同じ違反が ${count} 回続いた。これ以上自分で直そうとせず、違反の内容と試したことを人に報告すること。\n${output}`,
      },
    }))' "$rel" "$count" "$output"
  exit 0
fi

{
  echo "${rel} の整形・検査で違反が見つかりました（同じ違反は ${count} 回目）。直してください。"
  echo "$output"
} >&2
exit 2
