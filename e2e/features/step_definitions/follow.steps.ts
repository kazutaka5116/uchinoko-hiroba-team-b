import { Given } from '@cucumber/cucumber'
import { BASE_URL, type HirobaWorld } from '../support/world'

/** 画面を通さず API でフォローをやめる（ログインしている必要がある） */
Given('ペット {string} のフォローを外している', async function (this: HirobaWorld, name: string) {
  const id = await this.petId(name)
  const res = await this.context.request.delete(`${BASE_URL}/api/pets/${id}/follow`)
  if (!res.ok()) throw new Error(`フォローを外せませんでした：${name}（${res.status()}）${await res.text()}`)
})
