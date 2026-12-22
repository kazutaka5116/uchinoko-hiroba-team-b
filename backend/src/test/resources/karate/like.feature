@like
Feature: いいね API

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def fan = call read('classpath:karate/common/register.feature') { displayName: 'たろう' }
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def created = call read('classpath:karate/common/create-post.feature') { sessionId: '#(owner.sessionId)', petId: '#(pet.petId)' }
    * def postId = created.postId

  Scenario: いいねすると 204 になり、いいね数が増えて、いいねした人だけ likedByMe が true になる
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    And match response == ''

    Given path '/api/posts', postId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response contains { likeCount: 1, likedByMe: true }

    Given path '/api/posts', postId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response contains { likeCount: 1, likedByMe: false }

  Scenario: すでにいいねしていても 204 になり、いいね数は増えない
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204

    Given path '/api/posts', postId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response.likeCount == 1

  Scenario: 自分のペットの投稿にもいいねできる
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 204

    Given path '/api/posts', postId
    And cookie JSESSIONID = owner.sessionId
    When method get
    Then status 200
    And match response contains { likeCount: 1, likedByMe: true, mine: true }

  Scenario: いいねを取り消すと 204 になり、いいね数が減って likedByMe が false になる
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204

    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204
    And match response == ''

    Given path '/api/posts', postId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response contains { likeCount: 0, likedByMe: false }

  Scenario: いいねしていない投稿のいいねを取り消しても 204 になる
    Given path '/api/posts', postId, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204

  # docs/open-questions.md の 6：いいねは 404 だが、取り消しは存在しない投稿でも 204（今の挙動を記録）
  Scenario: 存在しない投稿のいいねを取り消しても 204 になる
    Given path '/api/posts', missing, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204

  Scenario: 存在しない投稿にいいねすると 404 になる
    Given path '/api/posts', missing, 'like'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 404
    And match response == schema.appError('投稿が見つかりません')

  Scenario Outline: <method> でパスの投稿 ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/posts/abc/like'
    And cookie JSESSIONID = fan.sessionId
    When method <method>
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/posts/abc/like')

    Examples:
      | method |
      | put    |
      | delete |
