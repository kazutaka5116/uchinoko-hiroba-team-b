@follow
Feature: フォロー API

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def fan = call read('classpath:karate/common/register.feature') { displayName: 'たろう' }
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }

  Scenario: フォローすると 204 になり、フォロワー数が増えて followedByMe が true になる
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    And match response == ''

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response contains { followerCount: 1, followedByMe: true }

  Scenario: すでにフォローしていても 204 になり、フォロワー数は増えない
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response.followerCount == 1

  Scenario: フォローをやめると 204 になり、フォロワー数が減って followedByMe が false になる
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 204

    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204
    And match response == ''

    Given path '/api/pets', pet.petId
    And cookie JSESSIONID = fan.sessionId
    When method get
    Then status 200
    And match response contains { followerCount: 0, followedByMe: false }

  Scenario: フォローしていないペットのフォローをやめても 204 になる
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204

  # docs/open-questions.md の 6：フォローは 404 だが、フォロー解除は存在しないペットでも 204（今の挙動を記録）
  Scenario: 存在しないペットのフォローをやめても 204 になる
    Given path '/api/pets', missing, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method delete
    Then status 204

  Scenario: 自分のペットはフォローできず 400 になる
    Given path '/api/pets', pet.petId, 'follow'
    And cookie JSESSIONID = owner.sessionId
    When method put
    Then status 400
    And match response == schema.appError('自分のペットはフォローできません')

  Scenario: 存在しないペットをフォローすると 404 になる
    Given path '/api/pets', missing, 'follow'
    And cookie JSESSIONID = fan.sessionId
    When method put
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario Outline: <method> でパスのペット ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets/abc/follow'
    And cookie JSESSIONID = fan.sessionId
    When method <method>
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets/abc/follow')

    Examples:
      | method |
      | put    |
      | delete |
