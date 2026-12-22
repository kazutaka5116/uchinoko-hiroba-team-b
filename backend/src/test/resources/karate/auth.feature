@auth
Feature: 認証 API（ユーザー登録・ログイン・ログアウト・ログイン中のユーザー）

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')

  Scenario: 登録するとログイン状態になり、自分の情報を取得できる
    * def email = 'hana-' + uniq() + '@example.com'
    Given path '/api/auth/register'
    And request { email: '#(email)', password: 'password123', displayName: 'はな' }
    When method post
    Then status 201
    * def sessionId = responseCookies.JSESSIONID.value

    Given path '/api/auth/me'
    And cookie JSESSIONID = sessionId
    When method get
    Then status 200
    And match response == { id: '#number', email: '#(email)', displayName: 'はな' }

  Scenario: 登録すると HttpOnly・SameSite=Lax のセッション Cookie が発行される
    * def email = 'cookie-' + uniq() + '@example.com'
    Given path '/api/auth/register'
    And request { email: '#(email)', password: 'password123', displayName: 'くっきー' }
    When method post
    Then status 201
    And match response == schema.me
    And match karate.response.header('Set-Cookie') == '#regex JSESSIONID=[0-9A-F]+; Path=/; HttpOnly; SameSite=Lax'

  Scenario: 表示名は前後の空白を取り除いて保存される
    * def email = 'trim-' + uniq() + '@example.com'
    Given path '/api/auth/register'
    And request { email: '#(email)', password: 'password123', displayName: '  しろう  ' }
    When method post
    Then status 201
    And match response.displayName == 'しろう'

  Scenario: 大文字・小文字だけが違うメールアドレスは、登録済みとして 409 になる
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'じろう' }
    Given path '/api/auth/register'
    And request { email: '#(user.email.toUpperCase())', password: 'password123', displayName: 'じろう2' }
    When method post
    Then status 409
    And match response == schema.appError('このメールアドレスはすでに登録されています')

  Scenario: 登録の入力が不正なら 400 になり、errors に項目ごとの理由が入る
    Given path '/api/auth/register'
    And request { email: 'not-an-email', password: 'short', displayName: 'さぶろう' }
    When method post
    Then status 400
    And match response == schema.appError('入力内容を確認してください', { email: '電子メールアドレスとして正しい形式にしてください', password: '8 から 100 の間のサイズにしてください' })

  Scenario: 登録で壊れた JSON を送ると、Spring Boot 標準のエラーで 400 になる
    Given path '/api/auth/register'
    And header Content-Type = 'application/json'
    And request '{'
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/auth/register')

  Scenario: 正しいメールアドレスとパスワードでログインでき、セッション Cookie が発行される
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'ろぐいん' }
    * configure cookies = null
    Given path '/api/auth/login'
    And request { email: '#(user.email)', password: 'password123' }
    When method post
    Then status 200
    And match response == { id: '#(user.userId)', email: '#(user.email)', displayName: 'ろぐいん' }
    And match karate.response.header('Set-Cookie') == '#regex JSESSIONID=[0-9A-F]+; Path=/; HttpOnly; SameSite=Lax'

    Given path '/api/auth/me'
    And cookie JSESSIONID = responseCookies.JSESSIONID.value
    When method get
    Then status 200
    And match response.id == user.userId

  Scenario: ログインのメールアドレスは大文字・小文字を区別しない
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'おおもじ' }
    Given path '/api/auth/login'
    And request { email: '#(user.email.toUpperCase())', password: 'password123' }
    When method post
    Then status 200
    And match response.id == user.userId

  Scenario: ログイン済みのセッションでログインし直すと、セッション ID が振り直される
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'ふりなおし' }
    Given path '/api/auth/login'
    And cookie JSESSIONID = user.sessionId
    And request { email: '#(user.email)', password: 'password123' }
    When method post
    Then status 200
    And match responseCookies.JSESSIONID.value != user.sessionId

  Scenario Outline: ログインできないときは、理由を区別せず 401 で同じメッセージを返す（<case>）
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'まちがい' }
    * def email = '<case>' == 'パスワードが違う' ? user.email : 'nobody-' + uniq() + '@example.com'
    Given path '/api/auth/login'
    And request { email: '#(email)', password: 'wrong-password' }
    When method post
    Then status 401
    And match response == schema.appError('メールアドレスまたはパスワードが違います')

    Examples:
      | case                     |
      | パスワードが違う         |
      | メールアドレスが未登録   |

  Scenario: ログインのメールアドレスとパスワードが空なら 400 になる
    Given path '/api/auth/login'
    And request { email: '', password: ' ' }
    When method post
    Then status 400
    And match response == schema.appError('入力内容を確認してください', { email: '空白は許可されていません', password: '空白は許可されていません' })

  Scenario: ログインで壊れた JSON を送ると、Spring Boot 標準のエラーで 400 になる
    Given path '/api/auth/login'
    And header Content-Type = 'application/json'
    And request '{"email":'
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/auth/login')

  Scenario: ログアウトすると 204 になり、そのセッションでは 401 になる
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'ばいばい' }
    Given path '/api/auth/logout'
    And cookie JSESSIONID = user.sessionId
    When method post
    Then status 204
    And match response == ''

    Given path '/api/auth/me'
    And cookie JSESSIONID = user.sessionId
    When method get
    Then status 401

  Scenario: ログインしていなくてもログアウトは 204 になる
    Given path '/api/auth/logout'
    When method post
    Then status 204

  # docs/open-questions.md の 1：CSRF の対策が無効なため、POST 以外でもログアウトできる（今の挙動を記録）
  Scenario Outline: <method> でもログアウトでき、そのセッションでは 401 になる
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'めそっど' }
    Given path '/api/auth/logout'
    And cookie JSESSIONID = user.sessionId
    When method <method>
    Then status 204

    Given path '/api/auth/me'
    And cookie JSESSIONID = user.sessionId
    When method get
    Then status 401

    Examples:
      | method |
      | get    |
      | put    |
      | delete |
