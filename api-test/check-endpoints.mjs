// コードにあるエンドポイントが、すべて docs/openapi.yaml に載っているかを確かめる。
// 逆に、仕様書にあってコードにないエンドポイントも報告する。
//
//   node check-endpoints.mjs [バックエンドのソースのディレクトリ] [仕様書]
//
// 読み取るもの
// - @RestController のクラスの @RequestMapping と、メソッドの @GetMapping / @PostMapping / @PutMapping /
//   @DeleteMapping / @PatchMapping / @RequestMapping(method = ...)
// - メソッドの引数の @PathVariable（パス変数の名前が仕様書と同じかも確かめる）
// - SecurityConfig の logoutUrl(...)（コントローラーではなく Spring Security が処理するエンドポイント）
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'yaml';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..');
const srcDir = resolve(process.argv[2] ?? join(root, 'backend/src/main/java'));
const specPath = resolve(process.argv[3] ?? join(root, 'docs/openapi.yaml'));

const HTTP_METHODS = ['get', 'post', 'put', 'delete', 'patch', 'head', 'options'];

function javaFiles(dir) {
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) return javaFiles(p);
    return p.endsWith('.java') ? [p] : [];
  });
}

/** 注釈の括弧の中身を取り出す（入れ子の括弧に対応）。括弧がなければ ''。 */
function annotationArgs(text, start) {
  let i = start;
  while (/\s/.test(text[i])) i++;
  if (text[i] !== '(') return { args: '', end: i };
  let depth = 0;
  for (let j = i; j < text.length; j++) {
    if (text[j] === '(') depth++;
    if (text[j] === ')' && --depth === 0) return { args: text.slice(i + 1, j), end: j + 1 };
  }
  throw new Error('括弧が閉じていません');
}

/** 注釈の引数からパスを取り出す。"/x"、path = "/x"、value = {"/a", "/b"} などに対応。 */
function pathsOf(args) {
  const named = args.match(/\b(?:path|value)\s*=\s*(\{[^}]*\}|"[^"]*")/);
  const target = named ? named[1] : args.replace(/\b\w+\s*=\s*[^,]*(,|$)/g, '');
  const literals = [...target.matchAll(/"([^"]*)"/g)].map((m) => m[1]);
  return literals.length ? literals : [''];
}

function methodsOf(annotation, args) {
  if (annotation !== 'RequestMapping') return [annotation.replace('Mapping', '').toUpperCase()];
  const found = [...args.matchAll(/RequestMethod\.(\w+)/g)].map((m) => m[1]);
  return found.length ? found : ['(すべて)'];
}

function joinPath(base, path) {
  const p = `${base}/${path}`.replace(/\/+/g, '/').replace(/\/$/, '');
  return p || '/';
}

/** コードからエンドポイントを集める。 */
function collectCodeEndpoints() {
  const endpoints = [];
  for (const file of javaFiles(srcDir)) {
    const text = readFileSync(file, 'utf8');
    const rel = relative(root, file);

    // Spring Security が処理するログアウト
    for (const m of text.matchAll(/\.logoutUrl\(\s*"([^"]+)"\s*\)/g)) {
      const line = text.slice(0, m.index).split('\n').length;
      endpoints.push({ method: 'POST', path: m[1], pathVars: [], where: `${rel}:${line}（Spring Security の logout）` });
    }

    if (!/@RestController\b/.test(text)) continue;
    const classMatch = text.match(/\bclass\s+\w+/);
    const header = text.slice(0, classMatch.index);
    let bases = [''];
    const classMapping = header.match(/@RequestMapping\b/);
    if (classMapping) bases = pathsOf(annotationArgs(header, classMapping.index + classMapping[0].length).args);

    const body = text.slice(classMatch.index);
    const offset = classMatch.index;
    const re = /@(GetMapping|PostMapping|PutMapping|DeleteMapping|PatchMapping|RequestMapping)\b/g;
    for (const m of body.matchAll(re)) {
      const { args, end } = annotationArgs(body, m.index + m[0].length);
      // メソッドの宣言（次の '{' まで）から @PathVariable を拾う
      const signature = body.slice(end, body.indexOf('{', end));
      const pathVars = [...signature.matchAll(/@PathVariable(?:\(\s*(?:(?:name|value)\s*=\s*)?"([^"]+)"[^)]*\))?\s+(?:final\s+)?[\w.<>]+\s+(\w+)/g)]
        .map((v) => v[1] ?? v[2]);
      const line = text.slice(0, offset + m.index).split('\n').length;
      for (const base of bases) {
        for (const path of pathsOf(args)) {
          for (const method of methodsOf(m[1], args)) {
            endpoints.push({ method, path: joinPath(base, path), pathVars, where: `${rel}:${line}` });
          }
        }
      }
    }
  }
  return endpoints;
}

/** 仕様書からエンドポイントを集める。 */
function collectSpecEndpoints() {
  const spec = parse(readFileSync(specPath, 'utf8'));
  const resolveRef = (obj) => {
    if (!obj?.$ref) return obj;
    return obj.$ref.replace(/^#\//, '').split('/').reduce((o, k) => o[k], spec);
  };
  const endpoints = [];
  for (const [path, item] of Object.entries(spec.paths ?? {})) {
    for (const method of HTTP_METHODS) {
      const op = item[method];
      if (!op) continue;
      const params = [...(item.parameters ?? []), ...(op.parameters ?? [])].map(resolveRef);
      endpoints.push({
        method: method.toUpperCase(),
        path,
        pathParams: params.filter((p) => p.in === 'path').map((p) => p.name),
        operationId: op.operationId,
      });
    }
  }
  return endpoints;
}

const templateVars = (path) => [...path.matchAll(/\{([^}]+)\}/g)].map((m) => m[1]);
const shape = (path) => path.replace(/\{[^}]+\}/g, '{}');
const key = (e) => `${e.method} ${shape(e.path)}`;

const code = collectCodeEndpoints();
const spec = collectSpecEndpoints();
const specByKey = new Map(spec.map((e) => [key(e), e]));
const codeByKey = new Map(code.map((e) => [key(e), e]));
const problems = [];

console.log(`コード: ${relative(root, srcDir)}（${code.length} 件）`);
console.log(`仕様書: ${relative(root, specPath)}（${spec.length} 件）\n`);

for (const c of code) {
  const s = specByKey.get(key(c));
  if (!s) {
    console.log(`NG  ${c.method.padEnd(6)} ${c.path}  ← 仕様書にない（${c.where}）`);
    problems.push(c);
    continue;
  }
  const issues = [];
  if (s.path !== c.path) issues.push(`パス変数の名前が違う（仕様書 ${s.path}）`);
  const vars = templateVars(c.path);
  const missingVars = vars.filter((v) => !c.pathVars.includes(v));
  if (missingVars.length) issues.push(`コードの @PathVariable が見つからない: ${missingVars.join(', ')}`);
  const declared = [...s.pathParams].sort().join(',');
  if (declared !== templateVars(s.path).sort().join(',')) {
    issues.push(`仕様書のパスと parameters（in: path）が合わない: [${s.pathParams.join(', ')}]`);
  }
  if (issues.length) {
    console.log(`NG  ${c.method.padEnd(6)} ${c.path}  ← ${issues.join(' / ')}（${c.where}）`);
    problems.push(c);
  } else {
    console.log(`OK  ${c.method.padEnd(6)} ${c.path}  (${s.operationId})`);
  }
}

for (const s of spec) {
  if (!codeByKey.has(key(s))) {
    console.log(`NG  ${s.method.padEnd(6)} ${s.path}  ← 仕様書にあるが、コードにない (${s.operationId})`);
    problems.push(s);
  }
}

console.log(`\n${problems.length === 0 ? 'すべて一致しました' : `${problems.length} 件の不一致があります`}`
  + `（コード ${code.length} 件 / 仕様書 ${spec.length} 件）`);
process.exit(problems.length === 0 ? 0 : 1);
