// バックエンド API のレスポンスの型

export type Species = 'DOG' | 'CAT' | 'OTHER'

export interface Me {
  id: number
  email: string
  displayName: string
}

export interface UserSummary {
  id: number
  displayName: string
}

/** 誕生日。年が不明な場合 year は null。 */
export interface Birthday {
  year: number | null
  month: number
  day: number
}

export interface Pet {
  id: number
  name: string
  species: Species
  bio: string | null
  avatarUrl: string | null
  owner: UserSummary
  /** 未登録、または非公開で自分のペットでない場合は null */
  birthday: Birthday | null
  birthdayPublic: boolean
  memorial: boolean
  followerCount: number
  postCount: number
  followedByMe: boolean
  mine: boolean
}

export interface PetSummary {
  id: number
  name: string
  species: Species
  avatarUrl: string | null
  memorial: boolean
}

export interface Post {
  id: number
  pet: PetSummary
  caption: string | null
  imageUrl: string
  createdAt: string
  likeCount: number
  likedByMe: boolean
  commentCount: number
  mine: boolean
}

export interface Comment {
  id: number
  user: UserSummary
  body: string
  createdAt: string
  mine: boolean
}

/** お誕生日のお知らせ 1 件（GET /api/me/birthdays） */
export interface BirthdayNotice {
  petId: number
  name: string
  avatarUrl: string | null
  /** 「お祝いコメントを書く」ボタンの移り先の投稿。ボタンを出さない子は null */
  celebratePostId: number | null
}

export interface PetInput {
  name: string
  species: Species
  bio: string
  birthYear: number | null
  birthMonth: number | null
  birthDay: number | null
  birthdayPublic: boolean
  memorial: boolean
}
