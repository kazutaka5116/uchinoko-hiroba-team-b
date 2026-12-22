@ignore
Feature: 共通：写真を投稿する

  # 引数: sessionId（飼い主のセッション）、petId、postCaption（省略可）
  # 戻り値: post（レスポンス）、postId
  Scenario:
    Given url baseUrl
    And path '/api/posts'
    And cookie JSESSIONID = sessionId
    And multipart field petId = petId
    # postCaption を省略した場合は空文字を送る（空はひとことなしとして保存される）
    And multipart field caption = karate.get('postCaption', '')
    And multipart file image = { read: 'classpath:karate/files/pet.png', filename: 'pet.png', contentType: 'image/png' }
    When method post
    Then status 201
    * def post = response
    * def postId = response.id
