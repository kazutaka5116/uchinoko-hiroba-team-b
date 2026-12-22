import { Given, Then, type DataTable } from '@cucumber/cucumber'
import { expect } from '@playwright/test'
import { step } from '../support/step'
import { BASE_URL, type HirobaWorld } from '../support/world'

interface PetResponse {
  name: string
  species: string
  bio: string | null
  birthday: { year: number | null; month: number; day: number } | null
  birthdayPublic: boolean
  memorial: boolean
}

/** 「2019年5月10日」「5月10日」（年なし）「なし」（未登録）を、API の誕生日の項目にする */
function parseBirthday(text: string) {
  if (text === 'なし') return { birthYear: null, birthMonth: null, birthDay: null }
  const m = text.match(/^(?:(\d+)年)?(\d+)月(\d+)日$/)
  if (!m) throw new Error(`誕生日は「2019年5月10日」「5月10日」「なし」のどれかで書いてください：${text}`)
  return { birthYear: m[1] ? Number(m[1]) : null, birthMonth: Number(m[2]), birthDay: Number(m[3]) }
}

function yesNo(text: string): boolean {
  if (text === 'する') return true
  if (text === 'しない') return false
  throw new Error(`「する」か「しない」で書いてください：${text}`)
}

/** 画面を通さず API でプロフィールを変える。表に書いていない項目は今のまま（飼い主としてログインしている必要がある） */
Given(
  'ペット {string} のプロフィールを次のように変えている:',
  async function (this: HirobaWorld, name: string, table: DataTable) {
    const id = await this.petId(name)
    const pet = (await (await this.context.request.get(`${BASE_URL}/api/pets/${id}`)).json()) as PetResponse
    const input = {
      name: pet.name,
      species: pet.species,
      bio: pet.bio,
      birthYear: pet.birthday?.year ?? null,
      birthMonth: pet.birthday?.month ?? null,
      birthDay: pet.birthday?.day ?? null,
      birthdayPublic: pet.birthdayPublic,
      memorial: pet.memorial,
    }
    for (const [key, value] of Object.entries(table.rowsHash())) {
      if (key === '誕生日') Object.assign(input, parseBirthday(value))
      else if (key === '誕生日を公開') input.birthdayPublic = yesNo(value)
      else if (key === 'メモリアル') input.memorial = yesNo(value)
      else throw new Error(`変えられない項目です：${key}`)
    }
    const res = await this.context.request.put(`${BASE_URL}/api/pets/${id}`, { data: input })
    if (!res.ok()) throw new Error(`プロフィールを変えられませんでした：${name}（${res.status()}）${await res.text()}`)
  },
)

step<[string]>(
  ['ペット {string} のプロフィールを開く', 'ペット {string} のプロフィールを開いている'],
  async function (name) {
    await this.open(`/pets/${await this.petId(name)}`)
    await expect(this.page.getByText('読み込み中…')).toHaveCount(0)
  },
)

Then('誕生日に {string} と表示されている', async function (this: HirobaWorld, text: string) {
  const line = this.page.locator('.profile-info p').filter({ hasText: '誕生日：' })
  await expect(line).toHaveText(`誕生日：${text}`)
})

Then('名前の横に {string} と表示されている', async function (this: HirobaWorld, text: string) {
  await expect(this.page.getByRole('heading', { level: 1 })).toContainText(text)
})

Then('名前の横に {string} と表示されていない', async function (this: HirobaWorld, text: string) {
  const heading = this.page.getByRole('heading', { level: 1 })
  await expect(heading).toBeVisible()
  await expect(heading).not.toContainText(text)
})
