# Claude Code のフックで共通に使う関数。各フックのスクリプトから source する
#
# 状態（同じ失敗の回数、check.sh の結果）は .git/claude-hooks/ に置く。
# 作業ツリーの外なので、git status や check.sh の対象にならない。

PROJECT_DIR=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
STATE_DIR="$(git -C "$PROJECT_DIR" rev-parse --absolute-git-dir)/claude-hooks"
mkdir -p "$STATE_DIR"

# 同じ失敗で、これより多く続けて止められたら、それ以上は止めずに人に報告する
MAX_SAME_FAILURES=2

# 標準入力の JSON から値を取り出す。例：echo "$input" | json_get tool_input.file_path
json_get() {
  node -e '
    let s = ""
    process.stdin.on("data", (d) => (s += d)).on("end", () => {
      let v = JSON.parse(s)
      for (const k of process.argv[1].split(".")) v = v?.[k]
      process.stdout.write(v == null ? "" : String(v))
    })' "$1"
}

# キーと値の組から JSON を作って出力する。例：json_out decision block reason "理由"
json_out() {
  node -e '
    const a = process.argv.slice(1), o = {}
    for (let i = 0; i < a.length; i += 2) o[a[i]] = a[i + 1]
    console.log(JSON.stringify(o))' "$@"
}

hash_of() {
  git hash-object --stdin
}

# 失敗を記録し、同じ失敗が何回続いたかを出力する
#   failure_count キー 失敗の内容 セッションID
# 直前の失敗と内容が同じなら回数を1増やし、違えば1から数え直す。セッションが変わっても数え直す
failure_count() {
  local file="$STATE_DIR/fail-$(printf '%s' "$1" | hash_of)" sig prev_session="" prev_sig="" count=0
  sig=$(printf '%s' "$2" | hash_of)
  [ -f "$file" ] && read -r prev_session prev_sig count <"$file"
  if [ "$prev_session" = "$3" ] && [ "$prev_sig" = "$sig" ]; then
    count=$((count + 1))
  else
    count=1
  fi
  echo "$3 $sig $count" >"$file"
  echo "$count"
}

# 失敗の記録を消す（通ったとき）
failure_clear() {
  rm -f "$STATE_DIR/fail-$(printf '%s' "$1" | hash_of)"
}
