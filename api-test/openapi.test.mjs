// 実際のアプリのレスポンスが docs/openapi.yaml の型と具体例に合っているかを確かめる API テスト。
//
//   API_BASE=http://localhost:18082 node --test --test-concurrency=1 openapi.test.mjs
//
// - サンプルデータが入ったばかりの DB で動かす（ID や件数が初期状態であることを前提にしている）。
//   run.sh を使うと、使い捨ての DB とバックエンドを起動してから実行する。
// - レスポンスごとに、仕様書のステータス・Content-Type・ヘッダー・スキーマを確かめる。
//   スキーマには「仕様書にないフィールドがあれば NG」にする制約（unevaluatedProperties: false）を足して検証する。
// - 仕様書に例があるものは値まで比べる。日時など毎回変わる値だけ比べない。
// - 最後に、仕様書に書かれたレスポンス（operation とステータスの組）がすべて確かめられたかを見る。
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { parse } from 'yaml';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';

const BASE = process.env.API_BASE ?? 'http://localhost:18082';
const spec = parse(readFileSync(new URL('../docs/openapi.yaml', import.meta.url), 'utf8'));

// ---------------------------------------------------------------- 仕様書の読み込み

const deref = (obj) => {
  while (obj?.$ref) obj = obj.$ref.replace(/^#\//, '').split('/').reduce((o, k) => o[k], spec);
  return obj;
};

const ops = {};
for (const [path, item] of Object.entries(spec.paths)) {
  for (const method of ['get', 'post', 'put', 'delete', 'patch']) {
    if (item[method]) ops[item[method].operationId] = { path, method: method.toUpperCase(), op: item[method], item };
  }
}

const SPEC_ID = 'https://uchinoko.local/openapi.json';
/** $ref を Ajv から引けるように書き換え、プロパティを持つオブジェクトには「ほかのフィールドは不可」を足す。 */
function strictify(node) {
  if (Array.isArray(node)) return node.map(strictify);
  if (node === null || typeof node !== 'object') return node;
  const out = {};
  for (const [k, v] of Object.entries(node)) {
    out[k] = k === '$ref' && typeof v === 'string' && v.startsWith('#/') ? SPEC_ID + v : strictify(v);
  }
  const isObject = out.type === 'object' || (Array.isArray(out.type) && out.type.includes('object'));
  if (isObject && out.properties && out.additionalProperties === undefined) out.unevaluatedProperties = false;
  return out;
}

const ajv = new Ajv2020({ strict: false, allErrors: true });
addFormats(ajv);
ajv.addFormat('int64', { type: 'number', validate: Number.isInteger });
ajv.addSchema({ $id: SPEC_ID, components: { schemas: strictify(spec.components.schemas) } });
const validators = new Map();
const validatorFor = (schema) => {
  if (!validators.has(schema)) validators.set(schema, ajv.compile(strictify(schema)));
  return validators.get(schema);
};

// ---------------------------------------------------------------- HTTP

/** API を呼ぶ。as にセッション Cookie を渡すと、そのユーザーとして呼ぶ。 */
async function call(method, path, { as, json, form, headers = {} } = {}) {
  const h = { 'Accept-Language': 'ja', ...headers };
  if (as) h.Cookie = as;
  let body;
  if (json !== undefined) {
    h['Content-Type'] = 'application/json';
    body = typeof json === 'string' ? json : JSON.stringify(json);
  }
  if (form) body = form;
  const res = await fetch(BASE + path, { method, headers: h, body, redirect: 'manual' });
  const raw = Buffer.from(await res.arrayBuffer());
  const contentType = (res.headers.get('content-type') ?? '').split(';')[0].trim();
  const data = contentType === 'application/json' ? JSON.parse(raw.toString('utf8')) : raw;
  return { status: res.status, headers: res.headers, contentType, raw, body: data, method, path };
}

const sessionOf = (res) => res.headers.getSetCookie().map((c) => c.split(';')[0]).find((c) => c.startsWith('JSESSIONID='));

/** multipart/form-data を作る。値が Buffer ならファイルとして入れる（type と filename を付ける）。 */
function multipart(fields) {
  const form = new FormData();
  for (const [name, value] of Object.entries(fields)) {
    if (value && typeof value === 'object' && 'data' in value) {
      form.append(name, new Blob([value.data], { type: value.type }), value.filename ?? 'file');
    } else {
      form.append(name, String(value));
    }
  }
  return form;
}

const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64');
const png = { data: PNG, type: 'image/png', filename: 'a.png' };
const bigPng = { data: Buffer.alloc(5 * 1024 * 1024 + 100_000), type: 'image/png', filename: 'big.png' };
const UPLOADED_PNG_URL = /^\/api\/images\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.png$/;

// ---------------------------------------------------------------- 仕様書との突き合わせ

const covered = new Set();

/** 具体例と実際の値を比べ、違う箇所の一覧を返す。 */
function diff(actual, expected, { ignore = [], patterns = {}, arrays = 'exact' }, path = '$') {
  const wildcard = path.replace(/\[\d+\]/g, '[*]');
  if (ignore.includes(path) || ignore.includes(wildcard)) return [];
  const pattern = patterns[path] ?? patterns[wildcard];
  if (pattern) return pattern.test(String(actual)) ? [] : [`${path}: ${JSON.stringify(actual)} が ${pattern} に合わない`];

  if (Array.isArray(expected)) {
    if (!Array.isArray(actual)) return [`${path}: 配列ではない（${JSON.stringify(actual)}）`];
    const mode = path === '$' ? arrays : 'exact';
    if (mode === 'exact' && actual.length !== expected.length) {
      return [`${path}: 件数が違う（実際 ${actual.length} 件 / 例 ${expected.length} 件）`];
    }
    if (mode === 'subset') {
      return expected.flatMap((e, i) => (actual.some((a) => diff(a, e, { ignore, patterns }, `${path}[${i}]`).length === 0)
        ? [] : [`${path}[${i}]: 例の要素 ${JSON.stringify(e)} が実際の配列にない`]));
    }
    if (actual.length < expected.length) return [`${path}: 件数が足りない（実際 ${actual.length} 件 / 例 ${expected.length} 件）`];
    return expected.flatMap((e, i) => diff(actual[i], e, { ignore, patterns }, `${path}[${i}]`));
  }
  if (expected !== null && typeof expected === 'object') {
    if (actual === null || typeof actual !== 'object' || Array.isArray(actual)) {
      return [`${path}: オブジェクトではない（${JSON.stringify(actual)}）`];
    }
    const keys = new Set([...Object.keys(expected), ...Object.keys(actual)]);
    return [...keys].flatMap((k) => {
      if (!(k in actual)) return [`${path}.${k}: 実際のレスポンスにない`];
      if (!(k in expected)) return [`${path}.${k}: 例にない（実際 ${JSON.stringify(actual[k])}）`];
      return diff(actual[k], expected[k], { ignore, patterns }, `${path}.${k}`);
    });
  }
  return Object.is(actual, expected) ? [] : [`${path}: 実際 ${JSON.stringify(actual)} / 例 ${JSON.stringify(expected)}`];
}

function pickExample(media, name) {
  if (typeof name === 'string') {
    const ex = deref(media.examples?.[name]);
    assert.ok(ex, `例 ${name} が仕様書にない`);
    return ex.value;
  }
  if (media.example !== undefined) return media.example;
  const all = Object.values(media.examples ?? {});
  assert.equal(all.length, 1, '比べる例を名前で指定してください');
  return deref(all[0]).value;
}

/**
 * レスポンスが仕様書に合っているかを確かめる。
 * example: true なら仕様書の例（example か、ただ1つの examples）と比べる。文字列なら、その名前の例と比べる。
 * ignore: 比べないパス（例 '$.createdAt'、'$[*].createdAt'）。型は比べる。
 * patterns: 正規表現で比べるパス。
 * arrays: 一番外側の配列の比べ方。exact（件数も同じ）/ prefix（先頭が例と同じ）/ subset（例の要素がどこかにある）。
 */
function verify(operationId, res, { example, ignore = [], patterns = {}, arrays = 'exact' } = {}) {
  const entry = ops[operationId];
  assert.ok(entry, `operationId ${operationId} が仕様書にない`);
  const label = `${entry.method} ${entry.path} → ${res.status}`;
  const r = deref(entry.op.responses[String(res.status)]);
  assert.ok(r, `${label}: このステータスは仕様書にない。本文: ${res.raw.toString('utf8').slice(0, 300)}`);
  covered.add(`${operationId} ${res.status}`);

  for (const [name, header] of Object.entries(r.headers ?? {})) {
    if (name.toLowerCase() === 'set-cookie') {
      const cookie = res.headers.getSetCookie().join('\n');
      assert.match(cookie, /JSESSIONID=[0-9A-F]+; Path=\/; HttpOnly; SameSite=Lax/, `${label}: Set-Cookie が説明と違う`);
    } else {
      assert.equal(res.headers.get(name), String(header.example), `${label}: ヘッダー ${name} が例と違う`);
    }
  }

  if (!r.content) {
    assert.equal(res.raw.length, 0, `${label}: 仕様書では本文なしだが、本文がある: ${res.raw.toString('utf8').slice(0, 200)}`);
    return res.body;
  }
  const media = r.content[res.contentType];
  assert.ok(media, `${label}: Content-Type ${res.contentType || '(なし)'} は仕様書にない（${Object.keys(r.content).join(', ')}）`);
  if (res.contentType !== 'application/json') return res.body;

  const validate = validatorFor(media.schema);
  assert.ok(validate(res.body), `${label}: スキーマに合わない\n${ajv.errorsText(validate.errors, { separator: '\n' })}\n本文: ${JSON.stringify(res.body)}`);

  if (example !== undefined) {
    const differences = diff(res.body, pickExample(media, example), { ignore, patterns, arrays });
    assert.deepEqual(differences, [], `${label}: 例と違う\n${differences.join('\n')}`);
  }
  return res.body;
}

const invalidPathId = (path) => ({ example: true, ignore: ['$.timestamp'], patterns: { '$.path': new RegExp(`^${path}$`) } });
const springError = { ignore: [] };

async function login(email) {
  const res = await call('POST', '/api/auth/login', { json: { email, password: 'password123' } });
  verify('login', res);
  return sessionOf(res);
}

// ---------------------------------------------------------------- テスト

let taro; let hana; let yuki;

test('前提：サンプルデータが入ったばかりの DB である', async () => {
  taro = await login('taro@example.com');
  hana = await login('hana@example.com');
  yuki = await login('yuki@example.com');
  const pets = (await call('GET', '/api/pets', { as: taro })).body;
  const posts = (await call('GET', '/api/timeline', { as: taro })).body;
  assert.deepEqual(pets.map((p) => p.id), [5, 4, 3, 2, 1], '初期状態の DB で実行してください（run.sh を使うと、使い捨ての DB で実行します）');
  assert.equal(posts.length, 8, '初期状態の DB で実行してください');
});

test('ログインが必要な API は、未ログインだと本文なしの 401 を返す', async () => {
  for (const [id, { path, method, op }] of Object.entries(ops)) {
    if (Array.isArray(op.security) && op.security.length === 0) continue;
    const url = path.replace(/\{[^}]+\}/g, '1');
    const res = await call(method, url, method === 'POST' || method === 'PUT' ? { json: {} } : {});
    assert.equal(res.status, 401, `${method} ${url}`);
    verify(id, res);
  }
});

test('認証：ログイン', async () => {
  const ok = await call('POST', '/api/auth/login', { json: ops.login.op.requestBody.content['application/json'].example });
  verify('login', ok, { example: true });

  verify('login', await call('POST', '/api/auth/login', { json: { email: 'TARO@Example.com', password: 'password123' } }));

  for (const json of [{ email: 'taro@example.com', password: 'wrong-password' }, { email: 'nobody@example.com', password: 'password123' }]) {
    verify('login', await call('POST', '/api/auth/login', { json }), { example: true });
  }

  const blank = await call('POST', '/api/auth/login', { json: { email: '', password: ' ' } });
  assert.equal(blank.status, 400);
  verify('login', blank);
  assert.deepEqual(Object.keys(blank.body.errors).sort(), ['email', 'password']);

  const broken = await call('POST', '/api/auth/login', { json: '{"email":' });
  assert.equal(broken.status, 400);
  verify('login', broken);
  assert.equal(broken.body.message, undefined);
});

test('認証：ログイン中のユーザー', async () => {
  verify('getMe', await call('GET', '/api/auth/me', { as: taro }), { example: true });
});

test('認証：ユーザー登録', async () => {
  const req = ops.register.op.requestBody.content['application/json'].example;
  const created = await call('POST', '/api/auth/register', { json: req });
  verify('register', created, { example: true });
  const me = await call('GET', '/api/auth/me', { as: sessionOf(created) });
  assert.equal(me.body.email, req.email, '登録後はそのままログインしている');

  const dup = await call('POST', '/api/auth/register', { json: { ...req, email: req.email.toUpperCase() } });
  verify('register', dup, { example: true });

  const invalid = await call('POST', '/api/auth/register', { json: { email: 'not-an-email', password: 'short', displayName: 'さぶろう' } });
  verify('register', invalid, { example: true });

  const trimmed = await call('POST', '/api/auth/register', { json: { email: 'shiro@example.com', password: 'password123', displayName: '  しろう  ' } });
  assert.equal(verify('register', trimmed).displayName, 'しろう', '表示名は前後の空白を取り除く');

  const broken = await call('POST', '/api/auth/register', { json: '{' });
  verify('register', broken, springError);
  assert.equal(broken.status, 400);
});

test('認証：ログアウト', async () => {
  const session = await login('yuki@example.com');
  verify('logout', await call('POST', '/api/auth/logout', { as: session }));
  assert.equal((await call('GET', '/api/auth/me', { as: session })).status, 401, 'ログアウト後は 401');

  verify('logout', await call('POST', '/api/auth/logout'));

  // 仕様書の説明にあるとおり、POST 以外でもログアウトできる
  const other = await login('yuki@example.com');
  const viaGet = await call('GET', '/api/auth/logout', { as: other });
  assert.equal(viaGet.status, 204);
  assert.equal((await call('GET', '/api/auth/me', { as: other })).status, 401);
});

test('ペット：探す', async () => {
  verify('searchPets', await call('GET', `/api/pets?q=${encodeURIComponent('ポ')}`, { as: taro }), { example: true });

  const all = verify('searchPets', await call('GET', '/api/pets', { as: taro }));
  assert.deepEqual(all.map((p) => p.name), ['ぴょん', 'レオ', 'ココ', 'ミケ', 'ポチ'], '登録が新しい順');
  assert.deepEqual(verify('searchPets', await call('GET', '/api/pets?q=', { as: taro })).map((p) => p.id), all.map((p) => p.id), 'q が空なら全件');
  assert.deepEqual(verify('searchPets', await call('GET', '/api/pets?q=zzz', { as: taro })), [], '0件なら空の配列');
});

test('ペット：プロフィール', async () => {
  verify('getPet', await call('GET', '/api/pets/1', { as: taro }), { example: 'followed' });
  verify('getPet', await call('GET', '/api/pets/abc', { as: taro }), invalidPathId('/api/pets/abc'));
  verify('getPet', await call('GET', '/api/pets/999', { as: taro }), { example: true });
});

test('ペット：自分のペット一覧・フォローしているペット一覧', async () => {
  verify('listMyPets', await call('GET', '/api/me/pets', { as: taro }), { example: true });
  const following = verify('listFollowingPets', await call('GET', '/api/me/following', { as: taro }), { example: true, arrays: 'subset' });
  assert.deepEqual(following.map((p) => p.id).sort(), [1, 2, 5]);
});

test('投稿：取得', async () => {
  verify('getPost', await call('GET', '/api/posts/1', { as: taro }), { example: true, ignore: ['$.createdAt'] });
  verify('getPost', await call('GET', '/api/posts/abc', { as: taro }), invalidPathId('/api/posts/abc'));
  verify('getPost', await call('GET', '/api/posts/999', { as: taro }), { example: true });
});

test('投稿：タイムライン', async () => {
  const first = verify('getTimeline', await call('GET', '/api/timeline', { as: taro }), { example: true, arrays: 'prefix', ignore: ['$[*].createdAt'] });
  assert.equal(first.length, 8, 'フォローしている3匹と自分の1匹の投稿');
  const times = first.map((p) => Date.parse(p.createdAt));
  assert.deepEqual(times, [...times].sort((a, b) => b - a), '新しい順');

  const negative = verify('getTimeline', await call('GET', '/api/timeline?page=-1', { as: taro }));
  assert.deepEqual(negative.map((p) => p.id), first.map((p) => p.id), '負の page は 0 として扱う');
  assert.deepEqual(verify('getTimeline', await call('GET', '/api/timeline?page=1', { as: taro })), []);
  verify('getTimeline', await call('GET', '/api/timeline?page=abc', { as: taro }), springError);

  const noPets = await call('POST', '/api/auth/register', { json: { email: 'empty@example.com', password: 'password123', displayName: 'からっぽ' } });
  assert.deepEqual(verify('getTimeline', await call('GET', '/api/timeline', { as: sessionOf(noPets) })), [], 'ペットもフォローもなければ空');
});

test('投稿：ペットの投稿一覧', async () => {
  verify('listPetPosts', await call('GET', '/api/pets/1/posts', { as: taro }), { example: true, ignore: ['$[*].createdAt'] });
  verify('listPetPosts', await call('GET', '/api/pets/abc/posts', { as: taro }), invalidPathId('/api/pets/abc/posts'));
  verify('listPetPosts', await call('GET', '/api/pets/999/posts', { as: taro }), { example: true });
});

test('コメント：一覧', async () => {
  verify('listComments', await call('GET', '/api/posts/1/comments', { as: taro }), { example: true, ignore: ['$[*].createdAt'] });
  verify('listComments', await call('GET', '/api/posts/abc/comments', { as: taro }), invalidPathId('/api/posts/abc/comments'));
  verify('listComments', await call('GET', '/api/posts/999/comments', { as: taro }), { example: true });
});

test('ペット：登録', async () => {
  const req = ops.createPet.op.requestBody.content['application/json'].example;
  verify('createPet', await call('POST', '/api/pets', { as: taro, json: req }), { example: true });

  // 誕生日が非公開のペットは、飼い主以外には birthday が null になる
  assert.equal(verify('getPet', await call('GET', '/api/pets/6', { as: hana })).birthday, null);
  assert.deepEqual(verify('getPet', await call('GET', '/api/pets/6', { as: taro })).birthday, { year: null, month: 3, day: 3 });

  const base = { name: 'テスト', species: 'CAT' };
  verify('createPet', await call('POST', '/api/pets', { as: taro, json: { ...base, name: '   ' } }), { example: 'validation' });
  for (const birthday of [{ birthMonth: 3 }, { birthDay: 3 }, { birthYear: 2020 }]) {
    verify('createPet', await call('POST', '/api/pets', { as: taro, json: { ...base, ...birthday } }), { example: 'birthdayIncomplete' });
  }
  for (const birthday of [{ birthMonth: 2, birthDay: 30 }, { birthYear: 2023, birthMonth: 2, birthDay: 29 }]) {
    verify('createPet', await call('POST', '/api/pets', { as: taro, json: { ...base, ...birthday } }), { example: 'birthdayInvalid' });
  }
  verify('createPet', await call('POST', '/api/pets', { as: taro, json: { ...base, species: 'BIRD' } }), { example: 'speciesInvalid', ignore: ['$.timestamp'] });
  const broken = await call('POST', '/api/pets', { as: taro, json: '{"name":' });
  verify('createPet', broken, springError);
  assert.equal(broken.status, 400);
});

test('ペット：更新', async () => {
  const req = ops.updatePet.op.requestBody.content['application/json'].example;
  verify('updatePet', await call('PUT', '/api/pets/3', { as: taro, json: req }), { example: true });

  // 一部だけの更新はできない：省略した項目は null / false になる
  const minimal = verify('updatePet', await call('PUT', '/api/pets/6', { as: taro, json: { name: '  モモ  ', species: 'CAT', bio: '   ' } }));
  assert.equal(minimal.name, 'モモ');
  assert.equal(minimal.bio, null, '空白だけの bio は null');
  assert.equal(minimal.birthday, null);
  assert.equal(minimal.birthdayPublic, false, '省略すると false');
  const leap = verify('updatePet', await call('PUT', '/api/pets/6', { as: taro, json: { name: 'モモ', species: 'CAT', birthYear: 2024, birthMonth: 2, birthDay: 29 } }));
  assert.deepEqual(leap.birthday, { year: 2024, month: 2, day: 29 }, 'うるう年の2月29日は登録できる');

  // 元に戻す（このあとのテストの例がサンプルデータのままの bio を前提にしているため）
  verify('updatePet', await call('PUT', '/api/pets/3', { as: taro, json: { ...req, bio: 'トイプードル。おふろはちょっと苦手。' } }));

  verify('updatePet', await call('PUT', '/api/pets/1', { as: taro, json: req }), { example: true });
  verify('updatePet', await call('PUT', '/api/pets/999', { as: taro, json: req }), { example: true });
  verify('updatePet', await call('PUT', '/api/pets/abc', { as: taro, json: req }),
    { example: 'speciesInvalid', ignore: ['$.timestamp'], patterns: { '$.path': /^\/api\/pets\/abc$/ } });
  verify('updatePet', await call('PUT', '/api/pets/3', { as: taro, json: { ...req, name: '' } }), { example: 'validation' });
});

test('フォロー', async () => {
  const followers = async (id) => (await call('GET', `/api/pets/${id}`, { as: taro })).body;
  verify('followPet', await call('PUT', '/api/pets/2/follow', { as: taro }));
  assert.equal((await followers(2)).followerCount, 1, 'すでにフォローしていれば何もしない');

  verify('followPet', await call('PUT', '/api/pets/4/follow', { as: taro }));
  assert.equal((await followers(4)).followedByMe, true);
  verify('unfollowPet', await call('DELETE', '/api/pets/4/follow', { as: taro }));
  assert.equal((await followers(4)).followedByMe, false);
  verify('unfollowPet', await call('DELETE', '/api/pets/4/follow', { as: taro }));
  verify('unfollowPet', await call('DELETE', '/api/pets/999/follow', { as: taro }));
  verify('unfollowPet', await call('DELETE', '/api/pets/abc/follow', { as: taro }), invalidPathId('/api/pets/abc/follow'));

  verify('followPet', await call('PUT', '/api/pets/3/follow', { as: taro }), { example: true });
  verify('followPet', await call('PUT', '/api/pets/999/follow', { as: taro }), { example: true });
  const bad = await call('PUT', '/api/pets/abc/follow', { as: taro });
  verify('followPet', bad, springError);
  assert.equal(bad.body.message, undefined);
});

test('投稿：写真を投稿する', async () => {
  const props = ops.createPost.op.requestBody.content['multipart/form-data'].schema.properties;
  const created = await call('POST', '/api/posts', {
    as: taro, form: multipart({ petId: props.petId.examples[0], caption: props.caption.examples[0], image: png }),
  });
  verify('createPost', created, { example: true, ignore: ['$.createdAt'], patterns: { '$.imageUrl': UPLOADED_PNG_URL } });
  assert.equal((await call('GET', '/api/timeline', { as: taro })).body[0].id, created.body.id, 'タイムラインの先頭に出る');

  const blank = verify('createPost', await call('POST', '/api/posts', { as: taro, form: multipart({ petId: 3, caption: '   ', image: png }) }));
  assert.equal(blank.caption, null, '空白だけのひとことは null');
  const trimmed = verify('createPost', await call('POST', '/api/posts', { as: taro, form: multipart({ petId: 3, caption: '  よろしく  ', image: png }) }));
  assert.equal(trimmed.caption, 'よろしく');

  const long = 'あ'.repeat(1001);
  const text = { data: Buffer.from('hello'), type: 'text/plain', filename: 'a.txt' };
  const post = (fields) => call('POST', '/api/posts', { as: taro, form: multipart(fields) });
  verify('createPost', await post({ petId: 3, caption: long, image: png }), { example: 'captionTooLong' });
  verify('createPost', await post({ petId: 3 }), { example: 'noImage' });
  verify('createPost', await post({ petId: 3, image: { ...png, data: Buffer.alloc(0) } }), { example: 'noImage' });
  verify('createPost', await post({ petId: 3, image: text }), { example: 'wrongType' });
  for (const fields of [{ image: png }, { petId: 'abc', image: png }]) {
    const res = await post(fields);
    verify('createPost', res, springError);
    assert.equal(res.status, 400);
    assert.equal(res.body.message, undefined);
  }
  verify('createPost', await post({ petId: 1, image: png }), { example: true });
  verify('createPost', await post({ petId: 999, image: png }), { example: true });
  verify('createPost', await post({ petId: 3, image: bigPng }), { example: true });

  // 説明にあるチェックの順番
  assert.equal((await post({ petId: 1, image: bigPng })).status, 413, 'サイズ超過は、他人のペットより先');
  assert.equal((await post({ petId: 1, caption: long })).status, 403, '他人のペットは、ひとことの長さより先');
  assert.equal((await post({ petId: 3, caption: long })).body.message, 'ひとことは1000文字までです', 'ひとことの長さは、画像の有無より先');

  // 後片付け（ココの postCount がサンプルデータのままであることを、このあとのテストの例が前提にしている）
  for (const id of [created.body.id, blank.id, trimmed.id]) {
    verify('deletePost', await call('DELETE', `/api/posts/${id}`, { as: taro }));
  }
});

test('投稿：削除', async () => {
  const mine = verify('createPost', await call('POST', '/api/posts', { as: taro, form: multipart({ petId: 3, image: png }) }));
  verify('deletePost', await call('DELETE', '/api/posts/1', { as: taro }), { example: true });
  verify('deletePost', await call('DELETE', '/api/posts/999', { as: taro }), { example: true });
  verify('deletePost', await call('DELETE', '/api/posts/abc', { as: taro }), invalidPathId('/api/posts/abc'));
  verify('deletePost', await call('DELETE', `/api/posts/${mine.id}`, { as: taro }));
  assert.equal((await call('GET', `/api/posts/${mine.id}`, { as: taro })).status, 404);
});

test('いいね', async () => {
  const post = async (id) => (await call('GET', `/api/posts/${id}`, { as: taro })).body;
  verify('likePost', await call('PUT', '/api/posts/1/like', { as: taro }));
  assert.equal((await post(1)).likeCount, 2, 'すでにいいねしていれば何もしない');

  verify('likePost', await call('PUT', '/api/posts/5/like', { as: taro }));
  assert.deepEqual([(await post(5)).likeCount, (await post(5)).likedByMe], [3, true], '自分のペットの投稿にもいいねできる');
  verify('unlikePost', await call('DELETE', '/api/posts/5/like', { as: taro }));
  assert.deepEqual([(await post(5)).likeCount, (await post(5)).likedByMe], [2, false]);
  verify('unlikePost', await call('DELETE', '/api/posts/5/like', { as: taro }));
  verify('unlikePost', await call('DELETE', '/api/posts/999/like', { as: taro }));
  verify('unlikePost', await call('DELETE', '/api/posts/abc/like', { as: taro }), invalidPathId('/api/posts/abc/like'));

  verify('likePost', await call('PUT', '/api/posts/999/like', { as: taro }), { example: true });
  verify('likePost', await call('PUT', '/api/posts/abc/like', { as: taro }), invalidPathId('/api/posts/abc/like'));
});

test('コメント：書く・削除する', async () => {
  const req = ops.addComment.op.requestBody.content['application/json'].example;
  const created = await call('POST', '/api/posts/5/comments', { as: taro, json: req });
  verify('addComment', created, { example: true, ignore: ['$.createdAt'] });

  const trimmed = verify('addComment', await call('POST', '/api/posts/5/comments', { as: taro, json: { body: '  かわいい  ' } }));
  assert.equal(trimmed.body, 'かわいい');
  verify('addComment', await call('POST', '/api/posts/5/comments', { as: taro, json: { body: '   ' } }), { example: true });
  const long = verify('addComment', await call('POST', '/api/posts/5/comments', { as: taro, json: { body: 'あ'.repeat(501) } }));
  assert.equal(long.errors.body, '0 から 500 の間のサイズにしてください');
  const broken = await call('POST', '/api/posts/5/comments', { as: taro, json: '{' });
  verify('addComment', broken, springError);
  assert.equal(broken.status, 400);
  verify('addComment', await call('POST', '/api/posts/999/comments', { as: taro, json: req }), { example: true });

  verify('deleteComment', await call('DELETE', '/api/posts/1/comments/2', { as: taro }), { example: true });
  verify('deleteComment', await call('DELETE', '/api/posts/1/comments/1', { as: hana }), { example: true }); // 投稿の飼い主でも不可
  verify('deleteComment', await call('DELETE', '/api/posts/2/comments/1', { as: taro }), { example: true });
  verify('deleteComment', await call('DELETE', '/api/posts/1/comments/9999', { as: taro }), { example: true });
  verify('deleteComment', await call('DELETE', '/api/posts/1/comments/abc', { as: taro }), invalidPathId('/api/posts/1/comments/abc'));
  verify('deleteComment', await call('DELETE', `/api/posts/5/comments/${created.body.id}`, { as: taro }));
  assert.ok(!(await call('GET', '/api/posts/5/comments', { as: taro })).body.some((c) => c.id === created.body.id));
});

// ココのアバターが変わり、投稿の例と合わなくなるので、投稿のテストより後に置く
test('ペット：プロフィール画像', async () => {
  const updated = await call('POST', '/api/pets/3/avatar', { as: taro, form: multipart({ image: png }) });
  verify('updatePetAvatar', updated, { example: true, patterns: { '$.avatarUrl': UPLOADED_PNG_URL } });
  const image = await call('GET', updated.body.avatarUrl);
  verify('getImage', image);
  assert.equal(image.contentType, 'image/png');
  assert.deepEqual(image.raw, PNG, 'アップロードした画像がそのまま返る');

  const text = { data: Buffer.from('hello'), type: 'text/plain', filename: 'a.txt' };
  verify('updatePetAvatar', await call('POST', '/api/pets/3/avatar', { as: taro, form: multipart({ image: text }) }), { example: 'wrongType' });
  verify('updatePetAvatar', await call('POST', '/api/pets/3/avatar', { as: taro, form: multipart({ image: { ...png, data: Buffer.alloc(0) } }) }), { example: 'empty' });
  const missing = await call('POST', '/api/pets/3/avatar', { as: taro, form: multipart({ other: 'x' }) });
  verify('updatePetAvatar', missing, springError);
  assert.equal(missing.status, 400);
  assert.equal(missing.body.message, undefined);
  verify('updatePetAvatar', await call('POST', '/api/pets/abc/avatar', { as: taro, form: multipart({ image: png }) }), springError);
  verify('updatePetAvatar', await call('POST', '/api/pets/1/avatar', { as: taro, form: multipart({ image: png }) }), { example: true });
  verify('updatePetAvatar', await call('POST', '/api/pets/999/avatar', { as: taro, form: multipart({ image: png }) }), { example: true });
  verify('updatePetAvatar', await call('POST', '/api/pets/3/avatar', { as: taro, form: multipart({ image: bigPng }) }), { example: true });
});

test('画像', async () => {
  const seed = await call('GET', '/api/images/seed-post-pochi-1.svg');
  verify('getImage', seed);
  assert.equal(seed.contentType, 'image/svg+xml');
  verify('getImage', await call('GET', '/api/images/nothing.png'), { example: true });
  verify('getImage', await call('GET', '/api/images/.env'), { example: true });
});

test('仕様書に書かれたレスポンスが、すべて確かめられた', () => {
  const documented = Object.entries(ops).flatMap(([id, { op }]) => Object.keys(op.responses).map((s) => `${id} ${s}`));
  const notCovered = documented.filter((k) => !covered.has(k));
  console.log(`仕様書のレスポンス ${documented.length} 件中 ${documented.length - notCovered.length} 件を確かめた`);
  assert.deepEqual(notCovered, []);
});
