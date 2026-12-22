@pet
Feature: ペット API（登録・取得・更新・検索・一覧）

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }

  # ---------------------------------------------------------------- 登録

  Scenario: ペットを登録すると、飼い主が自分で、フォロワー・投稿が 0 件のプロフィールが返る
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'モモ', species: 'CAT', bio: '茶トラの女の子。', birthYear: null, birthMonth: 3, birthDay: 3, birthdayPublic: false, memorial: false }
    When method post
    Then status 201
    And match response ==
      """
      {
        id: '#number', name: 'モモ', species: 'CAT', bio: '茶トラの女の子。', avatarUrl: null,
        owner: { id: '#(owner.userId)', displayName: 'はな' },
        birthday: { year: null, month: 3, day: 3 }, birthdayPublic: false, memorial: false,
        followerCount: 0, postCount: 0, followedByMe: false, mine: true
      }
      """

  Scenario: 名前と自己紹介は前後の空白を取り除き、空白だけの自己紹介は null になる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: '  ポチ  ', species: 'DOG', bio: '  柴犬です  ' }
    When method post
    Then status 201
    And match response.name == 'ポチ'
    And match response.bio == '柴犬です'

    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'タマ', species: 'CAT', bio: '   ' }
    When method post
    Then status 201
    And match response.bio == null

  # docs/open-questions.md の 3：DB の既定値は公開だが、API で省略すると非公開になる（今の挙動を記録）
  Scenario: birthdayPublic と memorial を省略すると、どちらも false になる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'ハチ', species: 'DOG', birthMonth: 8, birthDay: 8 }
    When method post
    Then status 201
    And match response.birthdayPublic == false
    And match response.memorial == false
    And match response.birthday == { year: null, month: 8, day: 8 }

  Scenario: うるう年の 2月29日は誕生日として登録できる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'うるう', species: 'OTHER', birthYear: 2024, birthMonth: 2, birthDay: 29 }
    When method post
    Then status 201
    And match response.birthday == { year: 2024, month: 2, day: 29 }

  Scenario: 年を省略すれば、2月29日を誕生日として登録できる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'うるう2', species: 'OTHER', birthMonth: 2, birthDay: 29 }
    When method post
    Then status 201
    And match response.birthday == { year: null, month: 2, day: 29 }

  # docs/open-questions.md の 4：今日より後の日付も登録できる（今の挙動を記録）
  Scenario: 未来の日付も誕生日として登録できる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'みらい', species: 'DOG', birthYear: 2100, birthMonth: 1, birthDay: 1 }
    When method post
    Then status 201
    And match response.birthday == { year: 2100, month: 1, day: 1 }

  Scenario Outline: 誕生日の月と日がそろっていないと 400 になる（<case>）
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request karate.merge({ name: 'テスト', species: 'CAT' }, <birthday>)
    When method post
    Then status 400
    And match response == schema.appError('誕生日は月と日を指定してください')

    Examples:
      | case     | birthday                           |
      | 月だけ   | { birthMonth: 3 }                  |
      | 日だけ   | { birthDay: 3 }                    |
      | 年だけ   | { birthYear: 2020 }                |
      | 年と月   | { birthYear: 2020, birthMonth: 3 } |

  Scenario Outline: 存在しない日付は 400 になる（<case>）
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request karate.merge({ name: 'テスト', species: 'CAT' }, <birthday>)
    When method post
    Then status 400
    And match response == schema.appError('存在しない日付です')

    Examples:
      | case                     | birthday                                          |
      | 2月30日                  | { birthMonth: 2, birthDay: 30 }                   |
      | 4月31日                  | { birthMonth: 4, birthDay: 31 }                   |
      | うるう年でない年の2月29日 | { birthYear: 2023, birthMonth: 2, birthDay: 29 } |

  Scenario Outline: 入力チェックに引っかかると 400 になり、errors に項目ごとの理由が入る（<field>）
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request karate.merge({ name: 'テスト', species: 'CAT' }, <input>)
    When method post
    Then status 400
    And match response == schema.appError('入力内容を確認してください', { <field>: '<message>' })

    Examples:
      | field      | input                                               | message                               |
      | name       | { name: '   ' }                                     | 空白は許可されていません              |
      | name       | { name: 'あ'.repeat(51) }                           | 0 から 50 の間のサイズにしてください  |
      | bio        | { bio: 'あ'.repeat(501) }                           | 0 から 500 の間のサイズにしてください |
      | species    | { species: null }                                   | null は許可されていません             |
      | birthYear  | { birthYear: 1899, birthMonth: 1, birthDay: 1 }     | 1900 以上の値にしてください           |
      | birthMonth | { birthMonth: 13, birthDay: 1 }                     | 12 以下の値にしてください             |
      | birthDay   | { birthMonth: 1, birthDay: 0 }                      | 1 以上の値にしてください              |

  # docs/open-questions.md の 11：文字数は UTF-16 の単位で数えるので、絵文字は1文字を2文字として数える（今の挙動を記録）
  Scenario: 名前の絵文字は 1 文字を 2 文字として数えるので、絵文字 26 個で 50 文字の上限をこえる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    * def name = '🐶'.repeat(26)
    And request { name: '#(name)', species: 'DOG' }
    When method post
    Then status 400
    And match response.errors.name == '0 から 50 の間のサイズにしてください'

  Scenario: species が DOG・CAT・OTHER 以外だと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'ピーちゃん', species: 'BIRD' }
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets')

  Scenario: ペットの登録で壊れた JSON を送ると、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets'
    And cookie JSESSIONID = owner.sessionId
    And header Content-Type = 'application/json'
    And request '{"name":'
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets')

  # ---------------------------------------------------------------- 取得

  Scenario: プロフィールの mine と followedByMe は、見ている人によって変わる
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def fan = call read('classpath:karate/common/register.feature') { displayName: 'ふぁん' }
    * def stranger = call read('classpath:karate/common/register.feature') { displayName: 'よそのひと' }
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == schema.pet
    And match response contains { mine: true, followedByMe: false, followerCount: 1 }

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response contains { mine: false, followedByMe: true, followerCount: 1 }

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = stranger.sessionId
    When method get
    Then status 200
    And match response contains { mine: false, followedByMe: false, followerCount: 1 }

  Scenario: 誕生日が非公開のペットは、飼い主以外には birthday が null になる
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { birthYear: 2020, birthMonth: 5, birthDay: 10, birthdayPublic: false } }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = other.sessionId
    When method get
    Then status 200
    And match response.birthday == null
    And match response.birthdayPublic == false

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response.birthday == { year: 2020, month: 5, day: 10 }

  Scenario: 誕生日が公開のペットは、飼い主以外にも birthday が見える
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { birthYear: 2020, birthMonth: 5, birthDay: 10, birthdayPublic: true } }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = other.sessionId
    When method get
    Then status 200
    And match response.birthday == { year: 2020, month: 5, day: 10 }

  Scenario: 誕生日が未登録のペットは、飼い主にも birthday が null になる
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { birthdayPublic: true } }
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response.birthday == null

  Scenario: 存在しないペットを取得すると 404 になる
    Given path '/api/pets', missing
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario: パスのペット ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets/abc'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets/abc')

  # ---------------------------------------------------------------- 更新

  Scenario: 更新はすべての項目の上書きで、省略した項目は null か false になり、プロフィール画像は変わらない
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { name: 'ココ', bio: 'トイプードル', birthYear: 2021, birthMonth: 7, birthDay: 22, birthdayPublic: true, memorial: true } }
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = { read: 'classpath:karate/files/pet.png', filename: 'pet.png', contentType: 'image/png' }
    When method post
    Then status 200
    * def avatarUrl = response.avatarUrl

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    And request { name: '  ココア  ', species: 'CAT' }
    When method put
    Then status 200
    And match response ==
      """
      {
        id: '#(pet.petId)', name: 'ココア', species: 'CAT', bio: null, avatarUrl: '#(avatarUrl)',
        owner: { id: '#(owner.userId)', displayName: 'はな' },
        birthday: null, birthdayPublic: false, memorial: false,
        followerCount: 0, postCount: 0, followedByMe: false, mine: true
      }
      """

  Scenario: 他人のペットは更新できず 403 になる
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = other.sessionId
    And request { name: 'のっとり', species: 'DOG' }
    When method put
    Then status 403
    And match response == schema.appError('この操作はできません')

  Scenario: 他人のペットでも、入力が不正なら 403 より先に 400 になる
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = other.sessionId
    And request { name: '', species: 'DOG' }
    When method put
    Then status 400
    And match response == schema.appError('入力内容を確認してください', { name: '空白は許可されていません' })

  Scenario: 存在しないペットを更新すると 404 になる
    Given path '/api/pets', missing
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'だれ', species: 'DOG' }
    When method put
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario: 更新でパスのペット ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets/abc'
    And cookie JSESSIONID = owner.sessionId
    And request { name: 'だれ', species: 'DOG' }
    When method put
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets/abc')

  # ---------------------------------------------------------------- 検索・一覧

  Scenario: 名前の部分一致・大文字小文字を区別せずに探せて、登録が新しい順に並ぶ
    * def key = uniq()
    * def older = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { name: '#("pochi-" + key + "-a")' } }
    * def newer = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { name: '#("POCHI-" + key + "-b")' } }
    * def viewer = call read('classpath:karate/common/register.feature') { displayName: 'さがすひと' }
    Given path '/api/pets'
    And param q = 'Pochi-' + key.toUpperCase()
    And cookie JSESSIONID = viewer.sessionId
    When method get
    Then status 200
    And match each response == schema.pet
    And match response[*].id == [#(newer.petId), #(older.petId)]

  Scenario: 検索語の前後の空白は取り除かれる
    * def key = uniq()
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { name: '#("tama-" + key)' } }
    Given path '/api/pets'
    And param q = '  ' + key + '  '
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == [#(pet.petId)]

  Scenario Outline: 検索語を<case>と、ほかの人のペットも含めて全件を返す
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * def mine = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def theirs = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    * def query = <q>
    Given path '/api/pets'
    # query が null のときは q を送らない（##）
    And params { q: '##(query)' }
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id contains [#(mine.petId), #(theirs.petId)]

    Examples:
      | case             | q     |
      | 省略する         | null  |
      | 空にする         | ''    |
      | 空白だけにする   | '   ' |

  Scenario: 一致するペットがなければ空の配列を返す
    Given path '/api/pets'
    And param q = 'zzz-' + uniq()
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: 自分のペット一覧は、自分のペットだけを登録が古い順に返す
    * def first = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def second = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    Given path '/api/me/pets'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match each response == schema.pet
    And match response[*].id == [#(first.petId), #(second.petId)]
    And match each response contains { mine: true }

  Scenario: ペットがいなければ、自分のペット一覧は空の配列になる
    Given path '/api/me/pets'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == []

  # docs/open-questions.md の 7：並び順が決まっていないので、順番は確かめない（今の挙動を記録）
  Scenario: フォローしているペット一覧は、フォローしているペットだけを返す（並び順は決まっていない）
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * def a = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    * def b = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    * def notFollowed = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    Given path '/api/pets', a.petId, 'follow'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 204
    Given path '/api/pets', b.petId, 'follow'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 204

    Given path '/api/me/following'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match each response == schema.pet
    And match response[*].id contains only [#(a.petId), #(b.petId)]
    And match each response contains { followedByMe: true, mine: false }

  Scenario: 誰もフォローしていなければ、フォローしているペット一覧は空の配列になる
    Given path '/api/me/following'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == []
