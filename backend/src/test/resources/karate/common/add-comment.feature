@ignore
Feature: 共通：投稿にコメントする

  # 引数: sessionId、postId、body
  # 戻り値: comment（レスポンス）
  Scenario:
    Given url baseUrl
    And path '/api/posts', postId, 'comments'
    And cookie JSESSIONID = sessionId
    And request { body: '#(body)' }
    When method post
    Then status 201
    * def comment = response
