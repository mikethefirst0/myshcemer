import 'dart:ui';

import 'l10n_en.dart';

/// Язык интерфейса: ru или en. Русский текст в коде служит ключом перевода.
String lang = 'ru';

/// sys берёт язык телефона: русский и близкие к нему дают русский, остальные английский.
String resolveLang(String pref) => pref == 'ru' || pref == 'en'
    ? pref
    : const {'ru', 'be', 'kk', 'ky'}.contains(PlatformDispatcher.instance.locale.languageCode)
    ? 'ru'
    : 'en';

/// Метка языка для настроек системы: пустая означает «как в системе».
String langTag(String pref) => pref == 'ru' || pref == 'en' ? pref : '';

/// Выбор языка по метке из системных настроек языка приложения.
String prefOfTag(String tag) => tag.isEmpty
    ? 'sys'
    : tag.toLowerCase().startsWith('ru')
    ? 'ru'
    : 'en';

void setLang(String l) {
  lang = l;
  _cache.clear();
}

/// Метка языка для синтеза речи.
String get speechTag => lang == 'en' ? 'en-US' : 'ru-RU';

final _cyr = RegExp('[А-Яа-яЁё]');
final _slot = RegExp(r'\{(\d)\}');
final _cut = RegExp(r'(, |\. |: | · |; | — |\n)');
final _cache = <String, String>{};

/// Строки, для которых перевода не нашлось. Нужны тестам.
final untranslated = <String>{};

/// Шаблоны со вставками, от самых длинных к коротким: так «{0} мин, {1}» проверяется раньше «{0} мин».
final List<(RegExp, String)> _patterns = () {
  final l = <(int, RegExp, String)>[];
  for (final e in en.entries) {
    final slots = _slot.hasMatch(e.key);
    // Хвост, который код приклеивает к готовой строке: « на сторону», «, держать {0}».
    final tail = e.key.startsWith(' ') || e.key.startsWith(',');
    if (!slots && !tail) continue;
    var src = e.key.splitMapJoin(_slot, onMatch: (_) => '(.+?)', onNonMatch: RegExp.escape);
    var v = e.value;
    if (tail) {
      src = '(.+?)$src';
      v = '{0}${v.replaceAllMapped(_slot, (m) => '{${int.parse(m[1]!) + 1}}')}';
    }
    l.add((e.key.replaceAll(_slot, '').length, RegExp('^$src\$', dotAll: true), v));
  }
  l.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final p in l) (p.$2, p.$3)];
}();

/// Перевод строки интерфейса. В русском режиме и для строк без кириллицы возвращает её как есть.
String tr(String s) {
  if (lang == 'ru' || !_cyr.hasMatch(s)) return s;
  final hit = _cache[s];
  if (hit != null) return hit;
  if (_cache.length > 4000) _cache.clear();
  var r = _find(s, 0);
  if (r == null) {
    // Составная строка: переводим куски между знаками.
    final parts = s.split(_cut);
    if (parts.length > 1) {
      var i = 0;
      r = s.splitMapJoin(_cut, onMatch: (m) => m[0]!, onNonMatch: (_) => _piece(parts[i++]));
    }
  }
  if (r == null || _cyr.hasMatch(r) && en[s] == null) untranslated.add(s);
  return _cache[s] = r ?? s;
}

String _piece(String s) => _cyr.hasMatch(s) ? _find(s, 0) ?? s : s;

String? _find(String s, int depth) {
  final e = en[s];
  if (e != null) return e;
  if (s.isEmpty) return s;
  // То же слово с другой буквы: «Отдых» и «отдых».
  final a = s[0], up = a.toUpperCase(), low = a.toLowerCase();
  final other = en['${a == up ? low : up}${s.substring(1)}'];
  if (other != null && other.isNotEmpty) {
    return '${a == up ? other[0].toUpperCase() : other[0].toLowerCase()}${other.substring(1)}';
  }
  if (depth > 3) return null;
  // Знак, который код приклеил к готовой строке: «Протокол известен.»
  final end = s[s.length - 1];
  if (s.length > 1 && '.:!?…'.contains(end)) {
    final v = _find(s.substring(0, s.length - 1), depth + 1);
    if (v != null) return '$v$end';
  }
  for (final (re, t) in _patterns) {
    final m = re.firstMatch(s);
    if (m == null) continue;
    var ok = true;
    final r = t.replaceAllMapped(_slot, (x) {
      final g = m.group(int.parse(x[1]!) + 1)!;
      if (!_cyr.hasMatch(g)) return g;
      final v = _find(g, depth + 1);
      if (v == null) ok = false;
      return v ?? g;
    });
    if (ok) return r;
  }
  return null;
}

/// Число со словом: «3 подхода», в английском «3 sets».
String plural(int n, String one, String few, String many) {
  if (lang == 'en') {
    final e = enPlural[one];
    if (e != null) return '$n ${n == 1 ? e.$1 : e.$2}';
  }
  final a = n % 100, b = n % 10;
  final w = a > 10 && a < 20 || b == 0 || b > 4 ? many : (b == 1 ? one : few);
  return '$n $w';
}

const _mon = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];
const _monEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Короткая дата: «25 дек», в английском «Dec 25».
String ruDate(DateTime d) {
  final y = d.year == DateTime.now().year ? '' : ' ${d.year}';
  return lang == 'en' ? '${_monEn[d.month - 1]} ${d.day}$y' : '${d.day} ${_mon[d.month - 1]}$y';
}
