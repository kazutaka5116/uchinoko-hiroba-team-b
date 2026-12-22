@image
Feature: 画像 API

  # アップロードした画像の取得は pet-avatar.feature と post.feature で確かめる

  Background:
    * url baseUrl
    * def schema = call read('classpath:karate/common/schemas.js')

  # seed- で始まるキーは、DB のサンプルデータではなく、クラスパスの seed-images/ のファイルを読む
  Scenario: キーが seed- で始まる画像は、ログインなしで SVG として 7 日間キャッシュできる形で返る
    Given path '/api/images/seed-post-pochi-1.svg'
    When method get
    Then status 200
    And match karate.response.header('Content-Type') == 'image/svg+xml'
    And match karate.response.header('Cache-Control') == 'max-age=604800'

  Scenario: 存在しない画像は 404 になる
    Given path '/api/images/nothing-' + uniq() + '.png'
    When method get
    Then status 404
    And match response == schema.appError('画像が見つかりません')

  Scenario: キーに使えない文字（先頭のドット）を含むと 404 になる
    Given path '/api/images/.env'
    When method get
    Then status 404
    And match response == schema.appError('画像が見つかりません')

  # docs/open-questions.md の 2：ログイン不要なのは GET だけ（今の挙動を記録）
  Scenario: ログインしていないと、画像の HEAD リクエストは 401 になる
    Given path '/api/images/seed-post-pochi-1.svg'
    When method head
    Then status 401
