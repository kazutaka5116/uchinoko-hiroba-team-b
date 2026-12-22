# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

**変更したら `./check.sh` を通す。画面に関わる変更は `cd e2e && npm test` も通す。**

## 概要

「うちの子ひろば」は、飼い主がペットのアカウントを作って写真を投稿し合うペットSNS（ワークショップ用）。
バックエンドは Spring Boot（`backend/`、ポート 8080）、フロントエンドは React + Vite（`frontend/`、ポート 5173）、DB は PostgreSQL 16（compose）。
コード中のコメント・API のエラーメッセージ・UI 文言はすべて日本語で書く。

## コマンド

```bash
# まとめて起動（DB を compose で起動 → 初回のみ npm install → backend と frontend を並行起動）
./dev.sh                         # Ctrl+C で backend/frontend が止まる。DB は動いたまま

# 個別に起動
podman compose up -d             # DB（Linux/CI では docker compose）
(cd backend && ./mvnw spring-boot:run)
(cd frontend && npm run dev)

# ビルド・チェック
(cd backend && ./mvnw compile)   # バックエンドのコンパイル
(cd frontend && npm run typecheck)  # tsc --noEmit
(cd frontend && npm run build)      # 型チェック + vite build

# 整形・検査・API のテストをまとめて実行（E2E は含まない）
./check.sh

# 整形（確認だけなら spotless:check / format:check）
(cd backend && ./mvnw spotless:apply)   # Spotless（palantir-java-format）
(cd frontend && npm run format)         # Prettier（e2e も同じ）

# 検査
(cd backend && ./mvnw checkstyle:check) # Checkstyle（ルールは backend/checkstyle.xml）
(cd frontend && npm run lint)           # ESLint（e2e も同じ）

# テスト
(cd backend && ./mvnw test)      # Karate の API テスト（DB は Testcontainers。Podman か Docker が必要）
(cd api-test && npm install && node check-endpoints.mjs)  # コードのエンドポイントが、すべて docs/openapi.yaml に載っているか
(cd e2e && npm test)             # E2E（Cucumber + Playwright。専用の DB・backend・frontend を起動する）

# データを初期状態に戻す（次回 backend 起動時にサンプルデータが入り直す）
podman compose down -v && rm -rf backend/uploads && podman compose up -d
```

- API のテストは Karate（`backend/src/test/resources/karate/`。機能ごとの feature と、`common/` の共通部品）。Karate では「今日」を 2027-05-10（日本時間）に固定している（`FixedClockConfig`）。単体テストは JUnit（`backend/src/test/java/`。DB つきは `@DataJpaTest` ＋ `TestcontainersConfig`）。どれも `./mvnw test` で動く。E2E は `e2e/`（Cucumber + Playwright、`(cd e2e && npm test)`。遅いので `./check.sh` には含めない）。テストを書くときは `docs/test-strategy.md` の方針（層ごとの役割、モックの範囲、不安定なテストへの対応）に従う。
- コンテナエンジンは `scripts/container.sh` が選ぶ（macOS は Podman、それ以外は Docker。`CONTAINER_ENGINE=podman|docker` で明示可）。
- サンプルアカウント：`hana@example.com` / `taro@example.com` / `yuki@example.com`、パスワードはすべて `password123`（`seed/DataSeeder.java`。DB にユーザーがいないときだけ投入、`app.seed.enabled=false` で無効）。

## アーキテクチャ

### バックエンド（`backend/src/main/java/jp/uchinoko/hiroba/`）

- 機能ごとのパッケージ（`auth` `user` `pet` `follow` `post` `image` `seed` `birthday` `clock` `common`）に Entity / Repository / Service / Controller / DTO を置く。DTO は `PetDtos` `PostDtos` のように record をまとめたクラス。
- **認証**：Spring Security のセッション Cookie 方式（`SameSite=Lax`）。CSRF はワークショップ用に意図的に無効。`/api/auth/register`・`/api/auth/login`（POST）と `/api/images/**`（GET）以外の `/api/**` はすべて要ログイン。コントローラーではログインユーザーを `@AuthenticationPrincipal AuthUser me` で受け取り、`me.getId()` を Service に渡す。
- **権限チェック**：ペットの所有者だけができる操作は `PetService.findOwned(petId, userId)`（内部で `Pet.isOwnedBy`）を使う。投稿の削除なども `post.getPet().isOwnedBy(userId)` で判定する。
- **エラー**：`common/Errors`（`notFound("ペット")` / `forbidden()` / `badRequest(...)`）で `ResponseStatusException` を投げる。`ApiExceptionHandler` が `{"message": "...", "errors": {field: msg}}` 形式に変換し、フロントはこの `message` をそのまま画面に出す。
- **レスポンス組み立て**：Service の `toResponses(list, viewerId)` が、件数（フォロワー数・投稿数・いいね数・コメント数）を `group by` クエリ＋`common/Counts.toMap` でまとめて取得して N+1 を避ける。`mine` `followedByMe` `likedByMe` などの閲覧者依存のフィールドや、非公開誕生日の秘匿（`birthdayVisibleTo`）もここで行う。新しい一覧 API もこのパターンに合わせる。
- **トランザクション**：Service はクラスに `@Transactional(readOnly = true)`、更新系メソッドに `@Transactional`。`open-in-view: false` なので、遅延ロードは Service 内で済ませる。
- **DB スキーマ**：Flyway（`resources/db/migration/`）で管理し、Hibernate は `ddl-auto: validate`。スキーマ変更は既存ファイルを編集せず `V2__...sql` のように新しいマイグレーションを追加する。時刻は `Instant`／`TIMESTAMP WITH TIME ZONE`（JDBC は UTC）。
- **画像**：`ImageStorage` がアップロード画像を `app.upload-dir`（`backend/uploads/`）に UUID のキーで保存し、DB にはキーだけを持つ。キーが `seed-` で始まる画像はクラスパスの `seed-images/` から読む。API レスポンスでは `ImageStorage.url(key)` で `/api/images/{key}` に変換する。JPEG/PNG/GIF/WebP、5MB まで。
- ページングは 0 始まり・1ページ 20 件（`PostService.PAGE_SIZE`）。
- **「今日」**：`clock/ClockConfig` の `Clock` Bean（日本時間）から取る（`docs/adr/0001-switchable-clock.md`）。Entity の作成日時（`Timestamps.now()`）は、まだこの `Clock` を使わない（ADR で未決定）。`test-clock` プロファイル（E2E の `e2e/run.sh` だけが使う）のときは、`PUT /api/test/clock` で日時を固定し、`DELETE` で元に戻せる。E2E はシナリオの前に毎回元に戻す。

### フロントエンド（`frontend/src/`）

- `api.ts`：すべての API 呼び出しを `api` オブジェクトに集約。失敗時は `ApiError`（`status` / `message` / `errors`）を投げる。画像付きは `FormData`。
- `types.ts`：バックエンドの DTO を手で写した型。バックエンドのレスポンスを変えたらここも合わせる。`api.ts` の `PAGE_SIZE` もバックエンドと同じ値にしておく。
- `auth.tsx`：`AuthProvider` / `useAuth`。起動時に `/api/auth/me` でログイン状態を確認する。
- `App.tsx`：ルーティング。ログイン必須の画面は `RequireLogin` の下に置く（未ログインなら `/login` へ）。
- 開発時は Vite が `/api` をバックエンドへプロキシするので、ブラウザからは同一オリジンに見える（転送先は環境変数 `API_URL` で変更可）。

## 要望・設計判断・受け入れテスト

- `docs/stories/`：機能ごとのストーリー（`<機能>.md`）。ユーザーストーリー、受け入れ条件（AC 番号つき）、スライス、決まっていないことを書く。企画担当への質問と答えは `<機能>-qa.md`。答えにないルールは足さず、「提案」に分けて書く。
- `docs/adr/`：あとから理由が分からなくなりそうな設計の判断の記録（`NNNN-短い名前.md`。状況・決定・検討したほかの選択肢・結果・ステータス）。判断を決めたら書き、実装はそれに従う。
- `e2e/features/`：受け入れ条件を日本語の Gherkin で書いた feature。受け入れ条件ごとに `ルール: ACn ...` を置く。まだ実装していないシナリオには `@未実装` とスライスのタグ（`@slice1` など）を付ける。`e2e/cucumber.js` の `tags: 'not @未実装'` で、これらは動かない（コマンドの `--tags` を足しても AND になるので動かない）。スライスを実装したら、そのシナリオから `@未実装` を外す。

## API 仕様書

- API 仕様書は `docs/openapi.yaml`。正はコードで、仕様書はコードから作った読むための資料。
- API を変えたら、仕様書もコードから作り直す。

## CI

- CI は `.github/workflows/ci.yml`。手元と同じ `./check.sh` と E2E を回し、main に入ると AWS にデプロイする。
