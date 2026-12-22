#!/usr/bin/env bash
# Stop のフック：作業を終える前に、ファイルに変更があれば ./check.sh を実行する。
# - 作業ツリーに変更がなければ何もしない
# - 前回 check.sh を実行したときから作業ツリーが変わっていなければ、実行し直さずに前回の結果を使う
# - 失敗したら、止めて（decision: block）作業を続けさせる
# - 同じ失敗（NG になった項目が同じ）で MAX_SAME_FAILURES 回続けて止めたら、それ以上は続けさせない。
#   次の1回だけ、直すのをやめて人に報告するよう Claude に伝え、画面にも表示する。その後は止めない
set -uo pipefail

source "$(dirname "$0")/lib.sh"

input=$(cat)
session=$(echo "$input" | json_get session_id)

cd "$PROJECT_DIR"

[ -n "$(git status --porcelain)" ] || exit 0

# 作業ツリーの状態を表す値（HEAD・変更の差分・追跡していないファイルの名前と中身）
fingerprint() {
  {
    git rev-parse HEAD
    git diff HEAD --binary
    git ls-files --others --exclude-standard
    git ls-files --others --exclude-standard | git hash-object --stdin-paths
  } | hash_of
}

fp=$(fingerprint)
log="$STATE_DIR/check.log"

if [ "$fp" = "$(cat "$STATE_DIR/check.fp" 2>/dev/null)" ]; then
  result=$(cat "$STATE_DIR/check.result")
else
  if ./check.sh >"$log" 2>&1; then
    result=PASS
  else
    result=$(grep -E '^  NG  ' "$log")
    [ -n "$result" ] || result="check.sh が途中で終了しました"
  fi
  echo "$fp" >"$STATE_DIR/check.fp"
  echo "$result" >"$STATE_DIR/check.result"
fi

if [ "$result" = PASS ]; then
  failure_clear check
  exit 0
fi

# 失敗した項目ごとに、出力の最後の部分を抜き出す（JVM の警告やログの行は省く）
excerpt() {
  local item
  while IFS= read -r item; do
    item=${item#  NG  }
    echo "--- ${item}"
    awk -v want="$item" '/^==> / { on = (substr($0, 5) == want); next } on' "$log" |
      grep -vE '^(WARNING: |Mockito |OpenJDK |[0-9]{4}-[0-9]{2}-[0-9]{2}T|[0-9:.]+ \[main\] INFO)|^\s*$' |
      tail -n 30
  done <<<"$result"
}

count=$(failure_count check "$result" "$session")
limit=$MAX_SAME_FAILURES

if [ "$count" -le "$limit" ]; then
  json_out decision block reason "./check.sh が失敗しました（同じ失敗で止めるのは ${count} 回目）。直してから作業を終えてください。
失敗した項目：
${result}

出力の抜粋：
$(excerpt)

全体のログ：${log}"
elif [ "$count" -eq $((limit + 1)) ]; then
  json_out decision block \
    systemMessage "./check.sh が同じ失敗で ${limit} 回続けて止めましたが、まだ失敗しています。自動で直させるのをやめます。確認してください。
${result}
ログ：${log}" \
    reason "./check.sh が同じ失敗で ${limit} 回続けて止めたが、まだ失敗している。これ以上自分で直そうとしないこと。
失敗した項目・試したこと・考えられる原因を人に報告して、作業を終えること（次は止めない）。
${result}
ログ：${log}"
fi
exit 0
