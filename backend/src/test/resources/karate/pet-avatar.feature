@pet @avatar
Feature: ペットのプロフィール画像 API

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')
    * def missing = 999999999
    * def owner = call read('classpath:karate/common/register.feature') { displayName: 'はな' }
    * def pet = call read('classpath:karate/common/create-pet.feature') { sessionId: '#(owner.sessionId)' }
    * def png = { read: 'classpath:karate/files/pet.png', filename: 'pet.png', contentType: 'image/png' }
    * def postLargeImage = read('classpath:karate/common/post-large-image.js')

  Scenario: PNG を送ると avatarUrl が新しい画像の URL になり、その URL からログインなしで同じ画像を取得できる
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = png
    When method post
    Then status 200
    And match response == schema.pet
    And match response.avatarUrl == schema.uploadedPngUrl
    * def avatarUrl = response.avatarUrl

    * configure cookies = null
    Given path avatarUrl
    When method get
    Then status 200
    And match karate.response.header('Content-Type') == 'image/png'
    And match karate.response.header('Cache-Control') == 'max-age=604800'
    And match responseBytes == read('classpath:karate/files/pet.png')

  Scenario Outline: <type> の画像は拡張子 <ext> で保存され、Content-Type <served> で配信される
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = { read: 'classpath:karate/files/pet.png', filename: 'pet', contentType: '<type>' }
    When method post
    Then status 200
    And match response.avatarUrl == '#regex /api/images/[0-9a-f-]{36}\\.<ext>'

    Given path response.avatarUrl
    When method get
    Then status 200
    And match karate.response.header('Content-Type') == '<served>'

    Examples:
      | type       | ext  | served     |
      | image/jpeg | jpg  | image/jpeg |
      | image/png  | png  | image/png  |
      | image/gif  | gif  | image/gif  |
      | image/webp | webp | image/webp |

  # docs/open-questions.md の 10：前の画像のファイルは削除されない（今の挙動を記録）
  Scenario: プロフィール画像を差し替えても、前の画像は取得できるまま残る
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = png
    When method post
    Then status 200
    * def oldUrl = response.avatarUrl

    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = png
    When method post
    Then status 200
    And match response.avatarUrl != oldUrl

    Given path oldUrl
    When method get
    Then status 200

  # docs/open-questions.md の 9：形式は送られてきた Content-Type だけで判定する（今の挙動を記録）
  Scenario: 中身が画像でなくても image/png と名乗れば保存され、image/png・nosniff 付きで配信される
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = { value: 'これは画像ではありません', filename: 'fake.png', contentType: 'image/png' }
    When method post
    Then status 200
    And match response.avatarUrl == schema.uploadedPngUrl

    Given path response.avatarUrl
    When method get
    Then status 200
    And match karate.response.header('Content-Type') == 'image/png'
    And match karate.response.header('X-Content-Type-Options') == 'nosniff'
    * def sent = new java.lang.String('これは画像ではありません').getBytes('UTF-8')
    And match responseBytes == sent

  Scenario Outline: JPEG・PNG・GIF・WebP 以外の形式（<type>）は 400 になる
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = { value: '<svg xmlns="http://www.w3.org/2000/svg"/>', filename: 'a', contentType: '<type>' }
    When method post
    Then status 400
    And match response == schema.appError('JPEG・PNG・GIF・WebP の画像を選んでください')

    Examples:
      | type          |
      | text/plain    |
      | image/svg+xml |
      | image/bmp     |

  Scenario: 空のファイルを送ると 400 になる
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = { value: '', filename: 'empty.png', contentType: 'image/png' }
    When method post
    Then status 400
    And match response == schema.appError('画像を選んでください')

  # docs/open-questions.md の 5：投稿と違い、message のない Spring Boot 標準のエラーになる（今の挙動を記録）
  Scenario: image を送らないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart field other = 'x'
    When method post
    Then status 400
    * def expected = schema.springError(400, 'Bad Request', '/api/pets/' + pet.petId + '/avatar')
    And match response == expected

  Scenario: 他人のペットのプロフィール画像は設定できず 403 になる
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    Given path '/api/pets', pet.petId, 'avatar'
    And cookie JSESSIONID = other.sessionId
    And multipart file image = png
    When method post
    Then status 403
    And match response == schema.appError('この操作はできません')

  Scenario: 存在しないペットのプロフィール画像を設定すると 404 になる
    Given path '/api/pets', missing, 'avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = png
    When method post
    Then status 404
    And match response == schema.appError('ペットが見つかりません')

  Scenario: パスのペット ID が数字でないと、Spring Boot 標準のエラーで 400 になる
    Given path '/api/pets/abc/avatar'
    And cookie JSESSIONID = owner.sessionId
    And multipart file image = png
    When method post
    Then status 400
    And match response == schema.springError(400, 'Bad Request', '/api/pets/abc/avatar')

  Scenario: 5MB をこえる画像は 413 になる
    # 5MB をこえる画像は Karate の HTTP クライアントでは 413 を受け取れないので、JDK の HttpClient で送る（post-large-image.js）
    * def result = postLargeImage({ path: '/api/pets/' + pet.petId + '/avatar', sessionId: owner.sessionId })
    * match result.status == 413
    * match result.response == schema.appError('画像のサイズは5MBまでです')

  Scenario: 他人のペットでも、5MB をこえる画像なら 403 より先に 413 になる
    * def other = call read('classpath:karate/common/register.feature') { displayName: 'たにん' }
    * def result = postLargeImage({ path: '/api/pets/' + pet.petId + '/avatar', sessionId: other.sessionId })
    * match result.status == 413
