import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { api } from '../api'
import type { BirthdayNotice } from '../types'

/**
 * タイムラインの上に出す、お誕生日のお知らせ（docs/stories/birthday-notification.md）。
 * いまは今日が誕生日の、フォロー中の子だけ（スライス 1）。お知らせがなければ何も出さない。
 * 移り先の投稿がある子には「お祝いコメントを書く」ボタンを出す（スライス 2）。投稿の画面へ移るので、見た目はボタンのリンクにする。
 */
export function BirthdayNotices() {
  const [notices, setNotices] = useState<BirthdayNotice[]>([])

  useEffect(() => {
    // 読み込めなくてもタイムラインは使えるので、エラーは出さずにお知らせを出さないだけにする
    api
      .birthdays()
      .then(setNotices)
      .catch(() => setNotices([]))
  }, [])

  if (notices.length === 0) return null

  return (
    <section className="card birthday-notices" aria-label="お誕生日のお知らせ">
      <ul>
        {notices.map((notice) => (
          <li key={notice.petId}>
            {notice.avatarUrl && <img className="avatar" src={notice.avatarUrl} alt="" width={32} height={32} />}
            <span>
              今日は <Link to={`/pets/${notice.petId}`}>{notice.name}</Link> の誕生日です
            </span>
            {notice.celebratePostId !== null && (
              <Link to={`/posts/${notice.celebratePostId}`} className="btn push-right">
                お祝いコメントを書く
              </Link>
            )}
          </li>
        ))}
      </ul>
    </section>
  )
}
