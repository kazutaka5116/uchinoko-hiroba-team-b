@post
Feature: 投稿 API（投稿・取得・削除・タイムライン・ペットの投稿一覧）

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)', petInput: { name: 'ポチ', species: 'DOG' } }
    * def png = { read: 'classpath:karate/files/pet.png', filename: 'pet.png', contentType: 'image/png' }
    # 5MB をこえる画像は Karate の HTTP クライアントでは 413 を受け取れないので、JDK の HttpClient で送る
    * def postLargeImage = read('classpath:karate/common/post-large-image.js')

  # ---------------------------------------------------------------- 投稿する

  Scenario: 自分のペットとして写真を投稿すると 201 になり、いいね・コメントが 0 件の投稿が返る
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = 'はじめてのドッグラン！'
    And multipart file image = png
    When method post
    Then status 201
    And match response == schema.post
    And match response contains
      """
      {
        pet: { id: '#(pet.petId)', name: 'ポチ', species: 'DOG', avatarUrl: null, memorial: false },
        caption: 'はじめてのドッグラン！', likeCount: 0, likedByMe: false, commentCount: 0, mine: true
      }
      """
    And match response.imageUrl == schema.uploadedPngUrl

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response.postCount == 1

  Scenario Outline: ひとことは前後の空白を取り除き、<case>は null になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    * def fields = <caption> == null ? {} : { caption: <caption> }
    And multipart fields fields
    And multipart file image = png
    When method post
    Then status 201
    And match response.caption == <expected>

    Examples:
      | case               | caption        | expected   |
      | 前後に空白がある   | '  よろしく  ' | 'よろしく' |
      | 空白だけ           | '   '          | null       |
      | 空                 | ''             | null       |
      | 省略               | null           | null       |

  Scenario: ひとことは 1000 文字まで投稿でき、1001 文字は 400 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = 'あ'.repeat(1000)
    And multipart file image = png
    When method post
    Then status 201

    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = 'あ'.repeat(1001)
    And multipart file image = png
    When method post
    Then status 400
    And match response == schema.appError('ひとことは1000文字までです')

  # docs/open-questions.md の 11：長さのチェックは空白を取り除く前で、UTF-16 の単位で数える（今の挙動を記録）
  Scenario: ひとことの長さは前後の空白を取り除く前に数えるので、1000 文字＋空白は 400 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = ' ' + 'あ'.repeat(1000) + ' '
    And multipart file image = png
    When method post
    Then status 400
    And match response == schema.appError('ひとことは1000文字までです')

  # docs/open-questions.md の 11（今の挙動を記録）
  Scenario: ひとことの絵文字は 1 文字を 2 文字として数えるので、絵文字 501 個は 400 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = '🐶'.repeat(500)
    And multipart file image = png
    When method post
    Then status 201

    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = '🐶'.repeat(501)
    And multipart file image = png
    When method post
    Then status 400
    And match response == schema.appError('ひとことは1000文字までです')

  Scenario Outline: 画像が<case>と 400 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    * def files = (<file> == null ? {} : { image: <file> })
    And multipart files files
    When method post
    Then status 400
    And match response == schema.appError('<message>')

    Examples:
      | case                 | file                                                                   | message                                  |
      | ない                 | null                                                                   | 画像を選んでください                     |
      | 空のファイル         | { value: '', filename: 'empty.png', contentType: 'image/png' }         | 画像を選んでください                     |
      | JPEG・PNG・GIF・WebP 以外 | { value: 'hello', filename: 'a.txt', contentType: 'text/plain' }  | JPEG・PNG・GIF・WebP の画像を選んでください |

  Scenario Outline: petId が<case>と、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    * def fields = <petId> == null ? {} : { petId: <petId> }
    And multipart fields fields
    And multipart file image = png
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/posts')

    Examples:
      | case       | petId |
      | ない       | null  |
      | 数字でない | 'abc' |

  Scenario: 他人のペットとしては投稿できず 403 になる
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/posts'
    And cookie JSESSIONID = other.sessionId
    And multipart field petId = pet.petId
    And multipart file image = png
    When method post
    Then status 403
    And match response == schema.appError('この操作はできません')

  Scenario: 存在しないペットとして投稿すると 404 になる
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = missing
    And multipart file image = png
    When method post
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario: 5MB をこえる画像は 413 になる
    * def result = postLargeImage({ path: '/api/posts', sessionId: owner.sessionId, fields: { petId: pet.petId } })
    * match result.status == 413
    * match result.response == schema.appError('画像のサイズは5MBまでです')

  Scenario: エラーは「サイズ → ペット → ひとこと → 画像」の順に調べ、最初に引っかかったものを返す
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * def long = 'あ'.repeat(1001)
    # 他人のペット＋5MB 超 → 413
    * def result = postLargeImage({ path: '/api/posts', sessionId: other.sessionId, fields: { petId: pet.petId } })
    * match result.status == 413
    # 他人のペット＋ひとことが長すぎる＋画像なし → 403
    Given path '/api/posts'
    And cookie JSESSIONID = other.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = long
    When method post
    Then status 403
    # 存在しないペット＋ひとことが長すぎる → 404
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = missing
    And multipart field caption = long
    When method post
    Then status 404
    # ひとことが長すぎる＋画像なし → ひとことのエラー
    Given path '/api/posts'
    And cookie JSESSIONID = owner.sessionId
    And multipart field petId = pet.petId
    And multipart field caption = long
    When method post
    Then status 400
    And match response.message == 'ひとことは1000文字までです'

  # ---------------------------------------------------------------- 取得

  Scenario: 投稿を取得でき、mine は見ている人が飼い主かどうかで変わる
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)', postCaption: 'おさんぽ' }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/posts', created.postId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == created.post

    Given path '/api/posts', created.postId
    And cookie JSESSIONID = other.sessionId
    When method get
    Then status 200
    And match response == karate.merge(created.post, { mine: false })

  Scenario: 存在しない投稿を取得すると 404 になる
    Given path '/api/posts', missing
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 404
    And match response == schema.appError('投稿が見つかりません')

  Scenario: パスの投稿 ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts/abc'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/posts/abc')

  # ---------------------------------------------------------------- 削除

  Scenario: 自分のペットの投稿を削除すると 204 になり、投稿もコメントも見られなくなり、投稿数が減る
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    Given path '/api/posts', created.postId, 'comments'
    And cookie JSESSIONID = owner.sessionId
    And request { body: '消える前のコメント' }
    When method post
    Then status 201
    Given path '/api/posts', created.postId, 'like'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 204

    Given path '/api/posts', created.postId
    And cookie JSESSIONID = owner.sessionId
    When method delete
    Then status 204
    And match response == ''

    Given path '/api/posts', created.postId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 404
    Given path '/api/posts', created.postId, 'comments'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 404
    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response.postCount == 0

  # docs/open-questions.md の 10：投稿を削除しても画像のファイルは残る（今の挙動を記録）
  Scenario: 投稿を削除しても、投稿の画像はログインなしで取得できるまま残る
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    Given path '/api/posts', created.postId
    And cookie JSESSIONID = owner.sessionId
    When method delete
    Then status 204

    * configure cookies = null
    Given path created.post.imageUrl
    When method get
    Then status 200

  Scenario: 他人のペットの投稿は削除できず 403 になる
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/posts', created.postId
    And cookie JSESSIONID = other.sessionId
    When method delete
    Then status 403
    And match response == schema.appError('この操作はできません')

  Scenario: 存在しない投稿を削除すると 404 になる
    Given path '/api/posts', missing
    And cookie JSESSIONID = owner.sessionId
    When method delete
    Then status 404
    And match response == schema.appError('投稿が見つかりません')

  Scenario: 削除でパスの投稿 ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts/abc'
    And cookie JSESSIONID = owner.sessionId
    When method delete
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/posts/abc')

  # ---------------------------------------------------------------- タイムライン

  Scenario: タイムラインには、自分のペットとフォローしているペットの投稿だけが新しい順に並ぶ
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * def followed = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    * def notFollowed = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(other.sessionId)' }
    Given path '/api/pets', followed.petId, 'follow'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 204
    * def p1 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def p2 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(other.sessionId)', petId: '#(followed.petId)' }
    * def p3 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(other.sessionId)', petId: '#(notFollowed.petId)' }
    * def p4 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }

    Given path '/api/timeline'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match each response == schema.post
    And match response[*].id == [#(p4.postId), #(p2.postId), #(p1.postId)]
    And match response[*].mine == [true, false, true]

  Scenario: 自分のペットもフォローしているペットもなければ、タイムラインは空の配列になる
    * def lonely = call read('classpath:karate/common/register.feature') { displayName: 'ひとり' }
    Given path '/api/timeline'
    And cookie JSESSIONID = lonely.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: タイムラインとペットの投稿一覧は 20 件ずつ返り、page は 0 から始まり、負の page は 0 として扱う
    * def created = karate.repeat(21, function(i){ return karate.call('classpath:karate/common/create-post.feature', { sessionId: owner.sessionId, petId: pet.petId }) })
    * def ids = karate.map(created, function(x){ return x.postId })
    * def newestFirst = karate.sort(ids, function(x){ return -x })
    * def page0 = karate.filter(newestFirst, function(x, i){ return i < 20 })
    * def page1 = karate.filter(newestFirst, function(x, i){ return i >= 20 })

    Given path '/api/timeline'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == page0

    Given path '/api/timeline'
    And param page = 1
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == page1

    Given path '/api/timeline'
    And param page = -1
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == page0

    Given path '/api/timeline'
    And param page = 2
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == []

    Given path '/api/pets', pet.petId, 'posts'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == page0

    Given path '/api/pets', pet.petId, 'posts'
    And param page = 1
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response[*].id == page1

  Scenario: タイムラインの page が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/timeline'
    And param page = 'abc'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/timeline')

  # ---------------------------------------------------------------- ペットの投稿一覧

  Scenario: ペットの投稿一覧は、そのペットの投稿だけを新しい順に返し、フォローしていなくても見られる
    * def another = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def p1 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(another.petId)' }
    * def p2 = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def stranger = call read('classpath:karate/common/register.feature') { displayName: 'よそのひと' }

    Given path '/api/pets', pet.petId, 'posts'
    And cookie JSESSIONID = stranger.sessionId
    When method get
    Then status 200
    And match each response == schema.post
    And match response[*].id == [#(p2.postId), #(p1.postId)]
    And match each response contains { mine: false }

  Scenario: 投稿のないペットの投稿一覧は空の配列になる
    Given path '/api/pets', pet.petId, 'posts'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: 存在しないペットの投稿一覧は 404 になる
    Given path '/api/pets', missing, 'posts'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario: ペットの投稿一覧でパスのペット ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets/abc/posts'
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets/abc/posts')
