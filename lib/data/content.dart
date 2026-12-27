import 'dart:convert';

import 'package:flutter/services.dart';

import '../anim/figure.dart';

List<String> _ls(dynamic v) => v == null ? const [] : (v as List).cast<String>();
List<double>? _ld(dynamic v) => v == null ? null : [for (final n in v as List) (n as num).toDouble()];

const regionNames = {
  'neck': 'Шея',
  'scap': 'Лопатка и трапеция',
  'shoulder': 'Плечо и грудь',
  'arm': 'Рука и кисть',
  'trunk': 'Корпус',
  'hip': 'Таз и бедро',
  'thigh': 'Бедро',
  'shin': 'Голень и стопа',
};
const cautionNames = {
  'neck': 'Шея',
  'shoulder': 'Плечо',
  'wrist': 'Запястье',
  'back': 'Поясница',
  'hip': 'Тазобедренный',
  'groin': 'Пах',
  'knee': 'Колено',
  'ankle': 'Голеностоп',
  'heel': 'Пятка и ахилл',
  'bp': 'Высокое давление',
  'preg': 'Беременность',
};
const equipmentNames = {
  'none': 'Без инвентаря',
  'chair': 'Стул',
  'wall': 'Стена',
  'band': 'Лента',
  'db': 'Гантели',
  'step': 'Ступенька',
  'ball': 'Мяч или валик',
  'bar': 'Турник',
};
const contextNames = {'home': 'Дома', 'desk': 'За столом', 'bus': 'В транспорте', 'walk': 'На ходу', 'gym': 'В зале'};
const typeNames = {
  'str': 'Сила',
  'iso': 'Удержание',
  'ctl': 'Контроль',
  'mob': 'Подвижность',
  'bal': 'Баланс',
  'cardio': 'Выносливость',
};
const levelNames = {1: 'Просто', 2: 'Средне', 3: 'Сложно'};

class Muscle {
  final String id, name, latin, region, fn, weak;
  final List<String> zones;
  Muscle(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      latin = j['lat'],
      region = j['region'],
      fn = j['fn'],
      weak = j['weak'],
      zones = _ls(j['zones']);
}

class MuscleTest {
  final String id, name, metric, conf, anim, src;
  final List<String> muscles, steps, errors;
  final int sides;
  final double minutes;
  final bool quick;
  final String? note, norm;
  final List<double>? m, f;
  MuscleTest(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      metric = j['metric'],
      conf = j['conf'],
      anim = j['anim'],
      src = j['src'],
      muscles = _ls(j['muscles']),
      steps = _ls(j['steps']),
      errors = _ls(j['errors']),
      sides = j['sides'],
      minutes = (j['min'] as num).toDouble(),
      quick = j['quick'],
      note = j['note'],
      norm = j['norm'],
      m = _ld(j['m']),
      f = _ld(j['f']);
  String get unit => switch (metric) {
    'sec' => 'с',
    'cm' => 'см',
    'rep' => 'раз',
    _ => '',
  };
}

class Dose {
  final int sets, lo, hi, hold;
  final bool sec, two;
  Dose(Map<String, dynamic> j)
    : sets = j['sets'],
      lo = j['lo'],
      hi = j['hi'],
      hold = j['hold'],
      sec = j['sec'],
      two = j['two'];
}

class Exercise {
  final String id, name, eq, type, anim, easier, harder;
  final List<String> primary, secondary, ctx, caut, steps, errors;
  final int level;
  final Dose dose;
  final double met;
  final String? note;
  Exercise(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      eq = j['eq'],
      type = j['type'],
      anim = j['anim'],
      easier = j['easier'],
      harder = j['harder'],
      primary = _ls(j['p']),
      secondary = _ls(j['s']),
      ctx = _ls(j['ctx']),
      caut = _ls(j['caut']),
      steps = _ls(j['steps']),
      errors = _ls(j['errors']),
      level = j['lvl'],
      dose = Dose(j['dose']),
      met = (j['met'] as num).toDouble(),
      note = j['note'];
}

class LibItem {
  final String id, name, target, eq;
  final List<String> steps;
  LibItem(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      target = targetNames[j['target']] ?? j['target'],
      eq = libEq[j['eq']] ?? j['eq'],
      steps = _ls(j['steps']);
  static const targetNames = {
    'abductors': 'Отводящие бедра',
    'abs': 'Пресс',
    'biceps': 'Бицепс',
    'calves': 'Икры',
    'cardiovascular system': 'Выносливость',
    'delts': 'Дельтовидные',
    'forearms': 'Предплечья',
    'glutes': 'Ягодицы',
    'hamstrings': 'Задняя поверхность бедра',
    'lats': 'Широчайшие',
    'levator scapulae': 'Поднимающая лопатку',
    'pectorals': 'Грудь',
    'quads': 'Квадрицепс',
    'serratus anterior': 'Передняя зубчатая',
    'spine': 'Разгибатели спины',
    'traps': 'Трапеция',
    'triceps': 'Трицепс',
    'upper back': 'Верх спины',
  };
  static const libEq = {
    'band': 'Лента',
    'resistance band': 'Лента',
    'body weight': 'Без инвентаря',
    'dumbbell': 'Гантели',
    'kettlebell': 'Гиря',
    'rope': 'Скакалка',
    'stability ball': 'Фитбол',
  };
}

class Ref {
  final String id, group, title, year, url, note;
  Ref(Map<String, dynamic> j)
    : id = j['id'],
      group = j['group'],
      title = j['title'],
      year = j['year'],
      url = j['url'],
      note = j['note'];
}

class Article {
  final String id, kind, title, sub;
  final List<List<String>> blocks;
  final List<String> refs, focus;
  Article(Map<String, dynamic> j)
    : id = j['id'],
      kind = j['kind'],
      title = j['title'],
      sub = j['sub'],
      blocks = [for (final b in j['b'] as List) _ls(b)],
      refs = _ls(j['refs']),
      focus = _ls(j['focus']);
}

class Content {
  final Map<String, Muscle> muscles;
  final Map<String, MuscleTest> tests;
  final Map<String, Exercise> exercises;
  final Map<String, FigureSpec> figs;
  final Map<String, Ref> refs;
  final List<LibItem> library;
  final List<Article> articles;
  final Map<String, List<(String, List<String>)>> body;

  Content._(Map<String, dynamic> j)
    : muscles = {for (final m in j['muscles']) m['id'] as String: Muscle(m)},
      tests = {for (final m in j['tests']) m['id'] as String: MuscleTest(m)},
      exercises = {for (final m in j['exercises']) m['id'] as String: Exercise(m)},
      figs = {for (final e in (j['figs'] as Map<String, dynamic>).entries) e.key: FigureSpec.fromJson(e.key, e.value)},
      refs = {for (final m in j['refs']) m['id'] as String: Ref(m)},
      library = [for (final m in j['library']) LibItem(m)],
      articles = [for (final m in j['articles']) Article(m)],
      body = {
        for (final e in (j['body'] as Map<String, dynamic>).entries)
          e.key: [for (final p in e.value as List) (p[0] as String, (p[1] as List).cast<String>())],
      };

  factory Content.parse(String s) => Content._(jsonDecode(s));
  static late Content I;

  /// Английские тексты лежат отдельно и накладываются на записи по идентификатору.
  /// При сбое неудачная загрузка убирается из кэша ресурсов, чтобы повтор перечитал файлы.
  static Future<void> load([String lang = 'ru', AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    try {
      final j = jsonDecode(await b.loadString('assets/data/content.json')) as Map<String, dynamic>;
      if (lang == 'en') overlay(j, jsonDecode(await b.loadString('assets/data/content_en.json')));
      I = Content._(j);
    } catch (_) {
      b.evict('assets/data/content.json');
      b.evict('assets/data/content_en.json');
      rethrow;
    }
  }

  static void overlay(Map<String, dynamic> j, Map<String, dynamic> en) {
    for (final e in en.entries) {
      final t = e.value as Map<String, dynamic>;
      for (final m in j[e.key] as List) {
        final x = t[m['id']];
        if (x != null) (m as Map<String, dynamic>).addAll(x as Map<String, dynamic>);
      }
    }
  }

  List<MuscleTest> testsFor(String m) => [
    ...tests.values.where((t) => t.muscles.first == m),
    ...tests.values.where((t) => t.muscles.skip(1).contains(m)),
  ];
  List<Exercise> exercisesFor(String m) => [
    ...exercises.values.where((e) => e.primary.contains(m)),
    ...exercises.values.where((e) => e.secondary.contains(m)),
  ];
  String mName(String id) => muscles[id]!.name;
}
