import { BASE_URL } from './world'

/**
 * バックエンドの「今日」と現在時刻を切り替える（docs/adr/0001-switchable-clock.md）。
 * 時計の API はバックエンドを test-clock プロファイルで起動したときだけ使える（e2e/run.sh で指定している）。
 * 時計はバックエンド全体で 1 つなので、シナリオの前に毎回 resetClock() で元に戻す。
 */
const CLOCK_URL = `${BASE_URL}/api/test/clock`

async function callClockApi(method: 'PUT' | 'DELETE', body?: unknown) {
  const res = await fetch(CLOCK_URL, {
    method,
    headers: body ? { 'Content-Type': 'application/json' } : undefined,
    body: body ? JSON.stringify(body) : undefined,
  })
  if (res.status === 404) {
    throw new Error('時計の API がありません。バックエンドを test-clock プロファイルで起動してください（e2e/run.sh）')
  }
  if (!res.ok) throw new Error(`時計を切り替えられませんでした（${res.status}）${await res.text()}`)
}

/** 日時を固定する。now は時差つきの ISO 8601（例：2027-05-10T12:00:00+09:00）。元に戻すまで時刻は進まない */
export async function fixClock(now: string) {
  await callClockApi('PUT', { now })
}

/** 固定をやめ、本当の現在時刻に戻す */
export async function resetClock() {
  await callClockApi('DELETE')
}
