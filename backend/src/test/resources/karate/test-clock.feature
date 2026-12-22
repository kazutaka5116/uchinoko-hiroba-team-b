@test-clock
Feature: テスト用の時計の API（PUT・DELETE /api/test/clock）

  # 時計を切り替える API は test-clock プロファイルのときだけ作られる（docs/adr/0001-switchable-clock.md）。
  # KarateApiTest はこのプロファイルを使わないので、本番と同じく API がないことを確かめる。
  # プロファイルを有効にしたときの動きは、E2E（e2e/run.sh）の「今日は "..." である」で確かめている。

  Background:
    * url baseUrl
    * def user = call read('classpath:karate/common/register.feature') { displayName: 'はな' }

  Scenario: test-clock プロファイルでなければ、ログインしていても時計を切り替えられない（404）
    Given path '/api/test/clock'
    And cookie JSESSIONID = user.sessionId
    And request { now: '2027-05-10T12:00:00+09:00' }
    When method put
    Then status 404

    Given path '/api/test/clock'
    And cookie JSESSIONID = user.sessionId
    When method delete
    Then status 404

  Scenario: test-clock プロファイルでなければ、ログインしていないと 401 になる（ほかの API と同じ扱い）
    Given path '/api/test/clock'
    And request { now: '2027-05-10T12:00:00+09:00' }
    When method put
    Then status 401
