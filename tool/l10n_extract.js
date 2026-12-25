// Собирает из lib все строки с кириллицей. Вставки ${...} заменяются на {0}, {1}...
// Запуск: node tool/l10n_extract.js  ->  build/l10n/ui.txt (по строке на шаблон) и build/l10n/plural.txt
const fs = require('fs');
const path = require('path');

const cyr = /[А-Яа-яЁё]/;
const files = [];
(function walk(d) {
  for (const f of fs.readdirSync(d)) {
    const p = path.join(d, f);
    if (fs.statSync(p).isDirectory()) walk(p);
    else if (f.endsWith('.dart') && !f.startsWith('l10n')) files.push(p);
  }
})('lib');

const out = new Map();
const plurals = new Map();

function scan(s, i, end, depthStop) {
  // Идёт по коду до конца или до закрывающей скобки вставки. Возвращает позицию после неё.
  let depth = 0;
  let last = null; // предыдущая строка для склейки соседних
  while (i < end) {
    const c = s[i];
    if (c === '/' && s[i + 1] === '/') {
      while (i < end && s[i] !== '\n') i++;
      continue;
    }
    if (c === '/' && s[i + 1] === '*') {
      i = s.indexOf('*/', i) + 2;
      continue;
    }
    if (c === "'" || c === '"') {
      const raw = s[i - 1] === 'r' && !/[A-Za-z0-9_]/.test(s[i - 2] || ' ');
      const [tpl, n, j] = str(s, i, raw, last ? last.n : 0);
      if (last) {
        last.tpl += tpl;
        last.n = n;
      } else last = { tpl, n };
      i = j;
      // Соседняя строка после пробелов продолжает эту.
      let k = i;
      while (k < end && /\s/.test(s[k])) k++;
      if (s[k] === "'" || s[k] === '"') {
        i = k;
        continue;
      }
      add(last.tpl);
      last = null;
      continue;
    }
    if (c === '{') depth++;
    if (c === '}') {
      if (depth === 0 && depthStop) return i + 1;
      depth--;
    }
    i++;
  }
  return i;
}

function add(tpl) {
  if (cyr.test(tpl)) out.set(tpl, (out.get(tpl) || 0) + 1);
}

function str(s, i, raw, n) {
  const q = s[i];
  const triple = s.substr(i, 3) === q + q + q;
  i += triple ? 3 : 1;
  let tpl = '';
  for (;;) {
    if (triple ? s.substr(i, 3) === q + q + q : s[i] === q) return [tpl, n, i + (triple ? 3 : 1)];
    const c = s[i];
    if (!raw && c === '\\') {
      const e = s[i + 1];
      tpl += e === 'n' ? '\n' : e === 't' ? '\t' : e;
      i += 2;
      continue;
    }
    if (!raw && c === '$') {
      if (s[i + 1] === '{') {
        i = scan(s, i + 2, s.length, true);
      } else {
        i++;
        while (/[A-Za-z0-9_]/.test(s[i])) i++;
      }
      tpl += '{' + n++ + '}';
      continue;
    }
    tpl += c;
    i++;
  }
}

for (const f of files) {
  const s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  scan(s, 0, s.length, false);
  for (const m of s.matchAll(/plural\(\s*[^,]+,\s*'([^']+)',\s*'([^']+)',\s*'([^']+)',?\s*\)/g)) plurals.set(m[1], [m[2], m[3]]);
}

fs.mkdirSync('build/l10n', { recursive: true });
const forms = new Set([...plurals.entries()].flatMap(([a, b]) => [a, ...b]));
const list = [...out.keys()].filter((t) => !forms.has(t));
fs.writeFileSync('build/l10n/ui.json', JSON.stringify(list, null, 0));
fs.writeFileSync('build/l10n/ui.txt', list.map((t, i) => i + '\t' + t.replace(/\n/g, '\\n')).join('\n') + '\n');
fs.writeFileSync('build/l10n/plural.txt', [...plurals.entries()].map(([a, b]) => [a, ...b].join('|')).join('\n') + '\n');
console.log('strings', list.length, 'chars', list.join('').length, 'plurals', plurals.size);
