import { Given } from '@cucumber/cucumber'
import { fixClock } from '../support/clock'

/** 日付だけを決める。時刻は、日付の変わり目から離れた日本時間の正午にする */
Given('今日は {string} である', async function (date: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error(`日付は「2027-05-10」の形で書いてください：${date}`)
  await fixClock(`${date}T12:00:00+09:00`)
})

/** 日付の変わり目を試すときに、時刻まで決める */
Given('いまは日本時間で {string} である', async function (dateTime: string) {
  const m = dateTime.match(/^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2})$/)
  if (!m) throw new Error(`日時は「2027-05-10 00:30」の形で書いてください：${dateTime}`)
  await fixClock(`${m[1]}T${m[2]}:00+09:00`)
})
