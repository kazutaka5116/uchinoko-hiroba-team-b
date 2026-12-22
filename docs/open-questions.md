# 確認したいこと（コードの意図と違うかもしれない挙動）

`docs/openapi.yaml` を実際のアプリと突き合わせたときに見つけた挙動のうち、コードの意図と違うかもしれないものです。
コードは直していません。仕様書には「いまの挙動」をそのまま書いています。

- 「確認方法」が **Karate** のものは、`backend/src/test/resources/karate/` のシナリオで今の挙動を記録しています（`cd backend && ./mvnw test` で実行）。**コード** のものは、コードを読んで判断しただけで、動かしてはいません。
- 優先度の目安は、高：利用者に見える不具合やセキュリティに関わる／中：仕様として決めておきたい／低：気になる程度、です。

## 1. ログアウトが GET でもできる（中）

- **挙動**：`GET /api/auth/logout` でもログアウトでき、204 が返る（PUT・DELETE も同じ）。
- **原因**：`SecurityConfig` で CSRF の対策を無効にしているため、Spring Security の決まりにより、ログアウトの URL がすべてのメソッドを受け付ける。
- **気になる点**：Cookie は `SameSite=Lax` なので、ほかのサイトのリンクを踏むと（トップレベルの GET の画面遷移）Cookie が送られ、知らないうちにログアウトさせられる。画面は POST しか使っていない。
- **確認したいこと**：POST だけにするつもりか（例：`logoutRequestMatcher` で POST に限る）。
- **確認方法**：Karate（`auth.feature`）

## 2. 画像の HEAD リクエストが 401 になる（低）

- **挙動**：`GET /api/images/{key}` はログイン不要だが、`HEAD /api/images/{key}` はログインしていないと 401 になる。
- **原因**：`SecurityConfig` の `permitAll` が `HttpMethod.GET` だけになっている。
- **確認したいこと**：HEAD も許可するつもりだったか。ブラウザの `<img>` は GET なので、画面への影響はない。
- **確認方法**：Karate（`image.feature`）

## 3. `birthdayPublic` を省略すると「非公開」になる（中）

- **挙動**：ペットの登録・更新で `birthdayPublic` を省略すると `false`（非公開）になる。
- **気になる点**：DB の既定値（`V1__create_tables.sql` の `birthday_public ... DEFAULT TRUE`）とサンプルデータは「公開」になっていて、API の既定値と逆になっている。`PetRequest` の `boolean birthdayPublic` が、省略時に Java の既定値 `false` になるため。
- **確認したいこと**：省略時は公開・非公開のどちらにするつもりか。
- **確認方法**：Karate（`pet.feature`）

## 4. 未来の日付を誕生日にできる（低）

- **挙動**：`birthYear` の上限は 9999 で、今日より後の日付（例：2100年1月1日）も誕生日として登録できる。
- **確認したいこと**：未来の日付は弾くつもりだったか。
- **確認方法**：Karate（`pet.feature`）。コードでは、`PetDtos.PetRequest` が `@Max(9999)` で、`PetService.validateBirthday` は今日の日付と比べていない

## 5. 画像の「ある・なし」のエラーの形が、API によって違う（中）

- **挙動**：
  - `POST /api/posts` で画像を送らない → `{"message": "画像を選んでください", "errors": {}}`（アプリのエラー）
  - `POST /api/pets/{id}/avatar` で画像を送らない → `{"timestamp", "status", "error", "path"}`（Spring Boot 標準のエラー。`message` がない）
- **原因**：投稿は `@RequestParam(value = "image", required = false)`、プロフィール画像は `@RequestParam("image")`（必須）になっている。
- **気になる点**：フロントはエラーの `message` をそのまま画面に出す前提なので、プロフィール画像の場合は出す文言がない。同じように、壊れた JSON・`species` の不正な値・存在しないパス（404）・違うメソッド（405）も `message` のない形で返る。
- **確認したいこと**：アプリで扱っていないエラーも `ErrorResponse` の形にそろえるつもりか。
- **確認方法**：Karate（`pet-avatar.feature`、`post.feature`、`pet.feature`、`error.feature`）

## 6. フォロー解除・いいねの取り消しは、存在しない相手でも 204（低）

- **挙動**：`PUT /api/pets/999/follow`・`PUT /api/posts/999/like` は 404 になるが、`DELETE /api/pets/999/follow`・`DELETE /api/posts/999/like` は 204 になる。
- **確認したいこと**：何回呼んでも結果が同じになるように、わざとそうしているのか。仕様書には、いまの挙動のまま書いた。
- **確認方法**：Karate（`follow.feature`、`like.feature`）

## 7. フォローしているペット一覧の並び順が決まっていない（低）

- **挙動**：`GET /api/me/following` は `findAllById` で取り出していて、並び順の指定がない（DB 次第）。ほかの一覧には並び順がある（ペットを探す：新しい順／自分のペット：古い順）。
- **確認したいこと**：フォローした順や名前の順にするつもりだったか。
- **確認方法**：コード（`PetService.listFollowing`）。Karate（`pet.feature`）では並び順を確かめず、中身だけを確かめている

## 8. 同時に2回送ると 500 になる（低）

- **挙動**：フォロー・いいね・ユーザー登録は「すでにあるか」を確かめてから保存するので、同じリクエストをほぼ同時に2回送ると、DB の一意制約に引っかかり 500 になる。
- **確認したいこと**：ボタンの二度押しなどで起こりうる。409 にする、または無視するつもりか。仕様書の「エラーの形式」には書いてある。
- **確認方法**：コード（`FollowService.follow`、`PostService.like`、`AuthController.register`）

## 9. 画像の形式を、送られてきた Content-Type だけで判定している（中）

- **挙動**：ファイルの中身は見ず、multipart の Content-Type が `image/jpeg` などであれば保存する。中身が画像でなくても、`image/png` と名乗れば保存され、画像として配信される。
- **補足**：レスポンスには Spring Security の `X-Content-Type-Options: nosniff` が付くので、ブラウザが中身から形式を推測して HTML として表示することはない。
- **確認したいこと**：ワークショップ用として、このままでよいか。
- **確認方法**：Karate（`pet-avatar.feature`）

## 10. 画像を差し替えても、投稿を削除しても、古い画像ファイルが残る（低）

- **挙動**：プロフィール画像を差し替えたときの前の画像と、削除した投稿の画像は、`uploads/` に残り、URL を知っていればログインなしで取得できる。
- **確認したいこと**：削除した投稿の画像が見え続けてよいか。仕様書には、いまの挙動のまま書いた。
- **確認方法**：Karate（`pet-avatar.feature`、`post.feature`）

## 11. 文字数の数え方（低）

- **挙動**：
  - 投稿のひとことの 1000 文字のチェックは、前後の空白を取り除く前に行う。そのため、本文が 1000 文字ちょうどでも、前後に空白があると弾かれる。
  - 文字数は Java の `String.length()`（UTF-16 の単位）で数えるので、絵文字などは1文字を2文字として数える。名前・自己紹介・コメントの `@Size` も同じ。DB（`VARCHAR`）は文字単位で数えるので、DB の上限より手前で弾かれる。
- **確認したいこと**：見た目の文字数で数えるつもりだったか。
- **確認方法**：Karate（`post.feature`、`pet.feature`）
