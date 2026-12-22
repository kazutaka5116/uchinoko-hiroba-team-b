@comment
Feature: コメント API（一覧・コメントする・削除）

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def fan = call read('classpath:karate/common/register.feature') { displayName: 'たろう' }
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def postId = created.postId

  # ---------------------------------------------------------------- コメントする

  Scenario: 他人の投稿にコメントすると 201 になり、コメント数が増える
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    And request { body: '楽しそう！' }
    When method post
    Then status 201
    And match response == schema.comment
    And match response contains { user: { id: '#(fan.userId)', displayName: 'たろう' }, body: '楽しそう！', mine: true }

    Given path '/api/posts', postId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response.commentCount == 1

  Scenario: コメントの本文は前後の空白を取り除いて保存される
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    And request { body: '  かわいい  ' }
    When method post
    Then status 201
    And match response.body == 'かわいい'

  Scenario: コメントの本文は 500 文字まで書ける
    * def body = 'あ'.repeat(500)
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    And request { body: '#(body)' }
    When method post
    Then status 201

  Scenario Outline: コメントの本文が<case>と 400 になり、errors.body に理由が入る
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    # 先頭が { だと JSON として読まれ 'あ'.repeat(501) が計算されないので、括弧で囲んで JS の式にする
    * def input = ({ body: <body> })
    And request input
    When method post
    Then status 400
    And match response == schema.appError('入力内容を確認してください', { body: '<message>' })

    Examples:
      | case               | body              | message                               |
      | 空白だけ           | '   '             | 空白は許可されていません              |
      | ない               | null              | 空白は許可されていません              |
      | 500 文字をこえる   | 'あ'.repeat(501)  | 0 から 500 の間のサイズにしてください |

  Scenario: コメントで壊れた JSON を送ると、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    And header Content-Type = 'application/json'
    And request '{'
    When method post
    Then status 400
    * def expected = schema.springError(400, 'Bad Request', '/api/posts/' + postId + '/comments')
    And match response == expected

  Scenario: 存在しない投稿にコメントすると 404 になる
    Given path '/api/posts', missing, 'comments'
    And cookie JSESSIONID = fan.sessionId
    And request { body: 'こんにちは' }
    When method post
    Then status 404
    And match response == schema.appError('投稿が見つかりません')

  # ---------------------------------------------------------------- 一覧

  Scenario: コメント一覧は古い順にすべて返り、mine は見ている人が書いたかどうかで変わる
    * def comment = function(session, body){ return karate.call('classpath:karate/common/add-comment.feature', { sessionId: session, postId: postId, body: body }).comment }
    * def c1 = comment(fan.sessionId, 'いちばん')
    * def c2 = comment(owner.sessionId, 'にばん')
    * def c3 = comment(fan.sessionId, 'さんばん')

    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match each response == schema.comment
    And match response[*].id == [#(c1.id), #(c2.id), #(c3.id)]
    And match response[*].body == ['いちばん', 'にばん', 'さんばん']
    And match response[*].mine == [true, false, true]

  Scenario: コメントのない投稿のコメント一覧は空の配列になる
    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == []

  Scenario: 存在しない投稿のコメント一覧は 404 になる
    Given path '/api/posts', missing, 'comments'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 404
    And match response == schema.appError('投稿が見つかりません')

  Scenario Outline: <method> でパスの投稿 ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts/abc/comments'
    And cookie JSESSIONID = fan.sessionId
    And request { body: 'こんにちは' }
    When method <method>
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/posts/abc/comments')

    Examples:
      | method |
      | get    |
      | post   |

  # ---------------------------------------------------------------- 削除

  Scenario: 自分のコメントを削除すると 204 になり、一覧から消えてコメント数が減る
    * def added = call read('classpath:karate/common/add-comment.feature') { sessionId: '#(fan.sessionId)', postId: '#(postId)', body: '消すコメント' }
    Given path '/api/posts', postId, 'comments', added.comment.id
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204
    And match response == ''

    Given path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response == []
    Given path '/api/posts', postId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response.commentCount == 0

  Scenario Outline: <who>が書いたコメントは削除できず 403 になる
    * def writer = call read('classpath:karate/common/register.feature') { displayName: 'かいたひと' }
    * def added = call read('classpath:karate/common/add-comment.feature') { sessionId: '#(writer.sessionId)', postId: '#(postId)', body: 'ほかの人のコメント' }
    * def actor = <actor>
    Given path '/api/posts', postId, 'comments', added.comment.id
    And cookie JSESSIONID = actor.sessionId
    When method delete
    Then status 403
    And match response == schema.appError('この操作はできません')

    Examples:
      | who                             | actor |
      | 他人                            | fan   |
      | 投稿したペットの飼い主でも、他人 | owner |

  Scenario: コメントを、別の投稿の ID を指定して削除しようとすると 404 になる
    * def otherPost = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def added = call read('classpath:karate/common/add-comment.feature') { sessionId: '#(fan.sessionId)', postId: '#(postId)', body: 'こっちの投稿へのコメント' }
    Given path '/api/posts', otherPost.postId, 'comments', added.comment.id
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 404
    And match response == schema.appError('コメントが見つかりません')

  Scenario: 存在しないコメントを削除すると 404 になる
    Given path '/api/posts', postId, 'comments', missing
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 404
    And match response == schema.appError('コメントが見つかりません')

  Scenario: 削除でパスのコメント ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts', postId, 'comments', 'abc'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 400
    * def expected = schema.springError(400, 'Bad Request', '/api/posts/' + postId + '/comments/abc')
    And match response == expected
