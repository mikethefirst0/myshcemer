// Перевод содержимого. Два режима:
//   node tool/l10n_content.js dump   -> build/l10n/<раздел>.txt: «#id» и ниже все русские строки записи по порядку
//   node tool/l10n_content.js build  -> assets/data/content_en.json из tool/en/<раздел>.txt с тем же порядком строк
const fs = require('fs');
const cyr = /[А-Яа-яЁё]/;
const sections = ['muscles', 'tests', 'exercises', 'library', 'refs', 'articles'];
const j = JSON.parse(fs.readFileSync('assets/data/content.json', 'utf8'));

// Все строки с кириллицей внутри записи, в порядке обхода.
function walk(v, f) {
  if (typeof v === 'string') return cyr.test(v) ? f(v) : v;
  if (Array.isArray(v)) return v.map((x) => walk(x, f));
  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, k === 'id' ? x : walk(x, f)]));
  return v;
}

if (process.argv[2] === 'dump') {
  fs.mkdirSync('build/l10n', { recursive: true });
  for (const s of sections) {
    const lines = [];
    for (const m of j[s]) {
      lines.push('#' + m.id);
      walk(m, (t) => (lines.push(t.replace(/\n/g, '\\n')), t));
    }
    fs.writeFileSync(`build/l10n/${s}.txt`, lines.join('\n') + '\n');
    console.log(s, j[s].length, lines.length, lines.join('').length);
  }
} else {
  const out = {};
  let bad = 0;
  for (const s of sections) {
    const en = {};
    let id = null;
    const dir = fs.readdirSync('tool/en').filter((f) => f.startsWith(s) && f.endsWith('.txt')).sort();
    for (const f of dir) {
      for (const l of fs.readFileSync('tool/en/' + f, 'utf8').replace(/\r\n/g, '\n').split('\n')) {
        if (l.startsWith('#')) en[(id = l.slice(1).trim())] = [];
        else if (l.trim() && id) en[id].push(l.replace(/\\n/g, '\n'));
      }
    }
    out[s] = {};
    for (const m of j[s]) {
      const t = en[m.id];
      let n = 0;
      walk(m, () => n++);
      if (!t || t.length !== n) {
        if (n) {
          bad++;
          console.error('MISMATCH', s, m.id, 'ru', n, 'en', t ? t.length : 'none');
        }
        continue;
      }
      let k = 0;
      const tr = walk(m, () => t[k++]);
      const diff = {};
      for (const key of Object.keys(m)) if (JSON.stringify(m[key]) !== JSON.stringify(tr[key])) diff[key] = tr[key];
      const left = JSON.stringify(diff).match(/[А-Яа-яЁё]+/);
      if (left) {
        bad++;
        console.error('CYRILLIC', s, m.id, left[0]);
      }
      out[s][m.id] = diff;
    }
    for (const id of Object.keys(en)) if (!j[s].some((m) => m.id === id)) console.error('EXTRA', s, id);
  }
  fs.writeFileSync('assets/data/content_en.json', JSON.stringify(out));
  console.log('content_en.json', fs.statSync('assets/data/content_en.json').size, 'bad', bad);
  process.exit(bad ? 1 : 0);
}
