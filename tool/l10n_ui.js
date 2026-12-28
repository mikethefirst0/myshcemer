// Словарь интерфейса. tool/en/ui.tsv: «русский шаблон <TAB> английский», \n записан как \\n.
//   node tool/l10n_ui.js merge a.txt b.txt  -> добавляет в ui.tsv строки вида «номер <TAB> английский» по build/l10n/ui.json
//   node tool/l10n_ui.js                    -> lib/l10n_en.dart (LF); печатает строки, которых в словаре нет; код 1, если они есть
const fs = require('fs');
const { execFileSync } = require('child_process');
const tsv = 'tool/en/ui.tsv';
const esc = (s) => s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n');
const unesc = (s) => s.replace(/\\(n|\\)/g, (_, c) => (c === 'n' ? '\n' : '\\'));
const slots = (s) => [...new Set(s.match(/\{\d\}/g) || [])].sort().join('');

const map = new Map();
if (fs.existsSync(tsv)) {
  for (const l of fs.readFileSync(tsv, 'utf8').replace(/\r\n/g, '\n').split('\n')) {
    const i = l.indexOf('\t');
    if (i > 0) map.set(unesc(l.slice(0, i)), unesc(l.slice(i + 1)));
  }
}
const save = () => fs.writeFileSync(tsv, [...map].map(([a, b]) => esc(a) + '\t' + esc(b)).join('\n') + '\n');

if (process.argv[2] === 'merge') {
  const ru = JSON.parse(fs.readFileSync('build/l10n/ui.json', 'utf8'));
  let n = 0;
  for (const f of process.argv.slice(3)) {
    for (const l of fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n').split('\n')) {
      const i = l.indexOf('\t');
      if (i < 0) continue;
      const k = ru[+l.slice(0, i)];
      const v = unesc(l.slice(i + 1));
      if (k === undefined) throw new Error('no index ' + l);
      if (slots(k) !== slots(v)) throw new Error('slots differ: ' + k + ' => ' + v);
      map.set(k, v);
      n++;
    }
  }
  save();
  console.log('merged', n, 'total', map.size);
} else {
  execFileSync('node', ['tool/l10n_extract.js']);
  const ru = JSON.parse(fs.readFileSync('build/l10n/ui.json', 'utf8'));
  const missing = ru.filter((k) => !map.has(k));
  // Формы числа: «русская форма для одного | английское единственное | множественное».
  const plural = fs.readFileSync('tool/en/plural.txt', 'utf8').replace(/\r\n/g, '\n').split('\n').filter(Boolean).map((l) => l.split('|'));
  const need = fs.readFileSync('build/l10n/plural.txt', 'utf8').replace(/\r\n/g, '\n').split('\n').filter(Boolean).map((l) => l.split('|')[0]);
  for (const p of need) if (!plural.some((x) => x[0] === p)) missing.push('plural: ' + p);
  const q = (s) => "'" + s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$').replace(/\n/g, '\\n') + "'";
  const used = new Set(ru);
  const rows = [...map].filter(([k]) => used.has(k) || k.startsWith('+'));
  const out =
    '// Создано tool/l10n_ui.js из tool/en/ui.tsv. Руками не править.\n' +
    '// dart format off\n' +
    'const en = <String, String>{\n' +
    rows.map(([k, v]) => `  ${q(used.has(k) ? k : k.slice(1))}: ${q(v)},\n`).join('') +
    '};\n\n' +
    'const enPlural = <String, (String, String)>{\n' +
    plural.map(([a, b, c]) => `  ${q(a)}: (${q(b)}, ${q(c)}),\n`).join('') +
    '};\n';
  fs.writeFileSync('lib/l10n_en.dart', out);
  console.log('entries', rows.length, 'unused', map.size - rows.length, 'missing', missing.length);
  for (const m of missing) console.log('  ' + esc(m));
  if (missing.length) process.exitCode = 1;
}
