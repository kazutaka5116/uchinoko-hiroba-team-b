import { Given, Then, When } from '@cucumber/cucumber'
import { expect } from '@playwright/test'
import { petIdInDb, queryDb } from '../support/db'
import { BASE_URL, type HirobaWorld } from '../support/world'

/** DB に直接入れる投稿の画像。サンプルデータと同じく、クラスパスの seed-images/ から読まれる */
const SEED_IMAGE_KEY = 'seed-post-pochi-1.svg'

/**
 * 作成日時を決めて投稿を作る。日時は日本時間（例：2027-05-09 18:00）。
 * 投稿の作成日時は Clock ではなく本当の現在時刻で決まる（ADR 0001 で未決定）ので、API では日時を決められない。
 * そのため、画面や API を通さず DB に直接入れる。
 */
Given(
  'ペット {string} が {string} に {string} と投稿している',
  async function (petName: string, dateTime: string, caption: string) {
    const m = dateTime.match(/^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2})$/)
    if (!m) throw new Error(`日時は「2027-05-09 18:00」の形で書いてください：${dateTime}`)
    const petId = await petIdInDb(petName)
    await queryDb('INSERT INTO posts (pet_id, caption, image_key, created_at) VALUES ($1, $2, $3, $4)', [
      petId,
      caption,
      SEED_IMAGE_KEY,
      `${m[1]}T${m[2]}:00+09:00`,
    ])
  },
)

/** 画面や API を通さず、そのペットの投稿を DB からすべて消す（いいね・コメントも一緒に消える） */
Given('ペット {string} の投稿がすべて削除されている', async function (petName: string) {
  const petId = await petIdInDb(petName)
  await queryDb('DELETE FROM posts WHERE pet_id = $1', [petId])
  const rest = await queryDb('SELECT id FROM posts WHERE pet_id = $1', [petId])
  if (rest.length > 0) throw new Error(`ペット ${petName} の投稿が残っています`)
})

/**
 * 投稿の画面（/posts/:id）で、コメントを書いて送信する。
 * 画面に求めること：placeholder が「コメントを書く」の入力欄と「送信」ボタン、送ったコメントが .comments の中に出ること
 */
When('コメント {string} を書く', async function (this: HirobaWorld, body: string) {
  await this.page.getByPlaceholder('コメントを書く', { exact: true }).fill(body)
  await this.page.getByRole('button', { name: '送信', exact: true }).click()
  await expect(this.page.locator('.comments li.comment').filter({ hasText: body })).toBeVisible()
})

/** ひとことで投稿を探し、その投稿の画面（/posts/:id）が開いていることを確かめる */
Then('投稿 {string} の画面が表示されている', async function (this: HirobaWorld, caption: string) {
  const postId = await this.postId(caption)
  await expect(this.page).toHaveURL(`${BASE_URL}/posts/${postId}`)
  await expect(this.postCard(caption)).toBeVisible()
})
