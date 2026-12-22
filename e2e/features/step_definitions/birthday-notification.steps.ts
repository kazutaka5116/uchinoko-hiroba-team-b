import { Before, Then, When } from '@cucumber/cucumber'
import { expect, type Locator, type Page } from '@playwright/test'
import type { HirobaWorld } from '../support/world'

/*
 * お誕生日のお知らせの画面に求めること（docs/stories/birthday-notification.md のスライス 1）
 * - お知らせ全体は、名前が「お誕生日のお知らせ」の領域（例：<section aria-label="お誕生日のお知らせ">）にする。
 *   お知らせがなければ、この領域ごと出さない
 * - 1 匹ずつのお知らせはリストの項目（<li>）にし、その中にペットの名前のリンク（プロフィールへ移る）を置く
 * - お知らせは GET /api/me/birthdays から読み込む
 *
 * スライス 2 で足すこと
 * - お祝いコメントを書きに行ける子のお知らせ（<li>）の中に、名前が「お祝いコメントを書く」のリンクを置く。
 *   見た目はボタンでよいが、投稿の画面（/posts/:id）へ移るものなので、ロールは link にする（例：<Link className="btn">）
 * - 書きに行けない子（投稿が 1 件もない子、メモリアルの子）には、このリンクを出さない
 */
const BIRTHDAYS_API = '/api/me/birthdays'

function notices(world: HirobaWorld): Locator {
  return world.page.getByRole('region', { name: 'お誕生日のお知らせ', exact: true })
}

const CELEBRATE = 'お祝いコメントを書く'

function notice(world: HirobaWorld, petName: string): Locator {
  return notices(world)
    .getByRole('listitem')
    .filter({ has: world.page.getByRole('link', { name: petName, exact: true }) })
}

/**
 * 「出ていない」ことを確かめる前に、お知らせを読み込み終えるまで待つ。
 * 待たないと、読み込む前の何も出ていない画面で確かめてしまい、お知らせが出る場合でも通ってしまう。
 * ページを移るたびに読み込み直すので、いまのページで API の応答を受け取ったかを記録しておく。
 */
const birthdaysLoaded = new WeakMap<Page, boolean>()

Before(function (this: HirobaWorld) {
  const page = this.page
  birthdaysLoaded.set(page, false)
  page.on('framenavigated', (frame) => {
    if (frame === page.mainFrame()) birthdaysLoaded.set(page, false)
  })
  page.on('requestfinished', async (request) => {
    if (new URL(request.url()).pathname !== BIRTHDAYS_API) return
    if ((await request.response())?.ok()) birthdaysLoaded.set(page, true)
  })
})

async function waitForBirthdaysLoaded(world: HirobaWorld) {
  await expect
    .poll(() => birthdaysLoaded.get(world.page), {
      message: `いまのページで、お誕生日のお知らせ（GET ${BIRTHDAYS_API}）を読み込めていない`,
    })
    .toBe(true)
  // 応答を受け取ってから画面に反映されるまでの間を、描画 2 回分だけ待つ
  await world.page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))))
}

Then('お誕生日のお知らせに {string} が出ている', async function (this: HirobaWorld, petName: string) {
  await expect(notice(this, petName)).toBeVisible()
})

Then('お誕生日のお知らせに {string} は出ていない', async function (this: HirobaWorld, petName: string) {
  await waitForBirthdaysLoaded(this)
  await expect(notice(this, petName)).toHaveCount(0)
})

Then('お誕生日のお知らせは出ていない', async function (this: HirobaWorld) {
  await waitForBirthdaysLoaded(this)
  await expect(notices(this)).toHaveCount(0)
})

/** 文言はスライスごとに変わる（「今日は ポチ の誕生日です」→「今日は ポチ（7歳）のお誕生日！おめでとう🎂」）ので、共通する部分だけを見る */
Then('{string} は今日が誕生日だと知らされている', async function (this: HirobaWorld, petName: string) {
  await expect(notice(this, petName)).toHaveText(/今日は.*誕生日/)
})

function celebrateLink(world: HirobaWorld, petName: string): Locator {
  return notice(world, petName).getByRole('link', { name: CELEBRATE, exact: true })
}

When('{string} のお知らせから、お祝いコメントを書きに行く', async function (this: HirobaWorld, petName: string) {
  await celebrateLink(this, petName).click()
})

/** リンクが出ていて、移り先が投稿の画面であること（どの投稿かは、実際に移るシナリオで確かめる） */
Then('{string} のお知らせから、お祝いコメントを書きに行ける', async function (this: HirobaWorld, petName: string) {
  await expect(celebrateLink(this, petName)).toBeVisible()
  await expect(celebrateLink(this, petName)).toHaveAttribute('href', /^\/posts\/\d+$/)
})

/**
 * お知らせを読み込み終え、その子のお知らせが出ていることを確かめてから、リンクがないことを確かめる。
 * お知らせ自体が出ていなくても「リンクがない」は通ってしまうので、お知らせが出ていることも条件にする。
 */
Then('{string} のお知らせから、お祝いコメントを書きに行けない', async function (this: HirobaWorld, petName: string) {
  await waitForBirthdaysLoaded(this)
  await expect(notice(this, petName)).toBeVisible()
  await expect(celebrateLink(this, petName)).toHaveCount(0)
})
