@ignore
Feature: 共通：ペットを登録する

  # 引数: sessionId（飼い主のセッション）、petInput（省略可。既定の入力に上書きする項目）
  # 呼び出し側の変数が見えるので、引数名は呼び出し側とぶつからない名前にしている
  # 戻り値: pet（レスポンス）、petId
  Scenario:
    * def input = karate.merge({ name: 'ペット-' + uniq(), species: 'DOG' }, karate.get('petInput', {}))
    Given url baseUrl
    And path '/api/pets'
    And cookie JSESSIONID = sessionId
    And request input
    When method post
    Then status 201
    * def pet = response
    * def petId = response.id
