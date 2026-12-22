@birthday
Feature: お誕生日のお知らせ API（GET /api/me/birthdays）

  # 「今日」は 2027-05-10（日本時間）に固定している（FixedClockConfig）。
  # 受け入れ条件は docs/stories/birthday-notification.md。ここではスライス 1（今日が誕生日の、フォロー中の子）と
  # スライス 2（お祝いコメントの移り先 celebratePostId）を確かめる。
  # fan は、このシナリオで作ったペットだけをフォローするので、ほかのシナリオのデータは混ざらない。

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def fan = call read('classpath:karate/common/register.feature') { displayName: 'たろう' }
    * def createPet =
      """
      function(input) {
        var base = { species: 'DOG', birthYear: 2019, birthdayPublic: true, memorial: false };
        return karate.call('classpath:karate/common/create-pet.feature', { sessionId: owner.sessionId, petInput: karate.merge(base, input) });
      }
      """
    * def createPost =
      """
      function(petId, caption) {
        return karate.call('classpath:karate/common/create-post.feature', { sessionId: owner.sessionId, petId: petId, postCaption: caption });
      }
      """

  Scenario: フォローしている子の誕生日が今日なら、ID・名前・アバターが返る
    * def today = createPet({ name: 'ポチ-' + uniq(), birthMonth: 5, birthDay: 10 })
    Given path '/api/pets', today.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == [{ petId: '#(today.petId)', name: '#(today.pet.name)', avatarUrl: null, celebratePostId: null }]
    And match each response == schema.birthdayNotice

  Scenario: 誕生日が明日の子は返らない
    * def tomorrow = createPet({ name: 'ミケ-' + uniq(), birthMonth: 5, birthDay: 11 })
    Given path '/api/pets', tomorrow.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: 誕生日が非公開の子は、フォローしていても返らない
    * def hidden = createPet({ name: 'ココ-' + uniq(), birthMonth: 5, birthDay: 10, birthdayPublic: false })
    Given path '/api/pets', hidden.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: フォローしていない子は、誕生日が今日でも返らない
    * def notFollowed = createPet({ name: 'レオ-' + uniq(), birthMonth: 5, birthDay: 10 })
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == []

  # 投稿の作成日時は本当の現在時刻なので、固定した「今日」（2027-05-10）より前の投稿になる（当日の投稿はスライス 3）
  Scenario: 当日の投稿がない子は、移り先として最新の投稿の ID が返る
    * def pet = createPet({ name: 'ポチ-' + uniq(), birthMonth: 5, birthDay: 10 })
    * def older = createPost(pet.petId, 'おさんぽ')
    * def latest = createPost(pet.petId, 'あしたはお誕生日')
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == [{ petId: '#(pet.petId)', name: '#(pet.pet.name)', avatarUrl: null, celebratePostId: '#(latest.postId)' }]
    And match each response == schema.birthdayNotice

  Scenario: 投稿が 1 件もない子は、移り先が null で返る
    * def pet = createPet({ name: 'ポチ-' + uniq(), birthMonth: 5, birthDay: 10 })
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == [{ petId: '#(pet.petId)', name: '#(pet.pet.name)', avatarUrl: null, celebratePostId: null }]

  Scenario: メモリアルの子は、投稿があっても移り先が null で返る
    * def pet = createPet({ name: 'ポチ-' + uniq(), birthMonth: 5, birthDay: 10, memorial: true })
    * def post = createPost(pet.petId, 'あしたはお誕生日')
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/me/birthdays'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == [{ petId: '#(pet.petId)', name: '#(pet.pet.name)', avatarUrl: null, celebratePostId: null }]

  Scenario: ログインしていないと 401
    Given path '/api/me/birthdays'
    When method get
    Then status 401
