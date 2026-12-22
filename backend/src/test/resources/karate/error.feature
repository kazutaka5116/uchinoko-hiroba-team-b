@error
Feature: どの API にも共通する振る舞い（未ログイン・存在しないパス・違うメソッド）

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')

  Scenario Outline: ログインしていないと <method> <path> は本文なしの 401 になる
    Given path '<path>'
    When method <method>
    Then status 401
    And match response == ''

    Examples:
      | method | path                         |
      | get    | /api/auth/me                 |
      | get    | /api/pets                    |
      | post   | /api/pets                    |
      | get    | /api/pets/1                  |
      | put    | /api/pets/1                  |
      | post   | /api/pets/1/avatar           |
      | get    | /api/me/pets                 |
      | get    | /api/me/following            |
      | put    | /api/pets/1/follow           |
      | delete | /api/pets/1/follow           |
      | get    | /api/timeline                |
      | get    | /api/pets/1/posts            |
      | post   | /api/posts                   |
      | get    | /api/posts/1                 |
      | delete | /api/posts/1                 |
      | put    | /api/posts/1/like            |
      | delete | /api/posts/1/like            |
      | get    | /api/posts/1/comments        |
      | post   | /api/posts/1/comments        |
      | delete | /api/posts/1/comments/1      |
      | get    | /api/nope                    |

  Scenario: ログイン中に存在しないパスを呼ぶと、Spring Boot 標準のエラーで 404 になる
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'まいご' }
    Given path '/api/nope'
    And cookie JSESSIONID = user.sessionId
    When method get
    Then status 404
    And match response == schema.springError(404, 'Not Found', '/api/nope')

  Scenario: パスはあるがメソッドが違うと、Spring Boot 標準のエラーで 405 になる
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'ぱっち' }
    Given path '/api/pets/1'
    And cookie JSESSIONID = user.sessionId
    And request {}
    When method patch
    Then status 405
    And match response == schema.springError(405, 'Method Not Allowed', '/api/pets/1')
