import 'dart:math' as math;

import '../data/content.dart';
import '../l10n.dart';
import 'models.dart';
import 'pain.dart';
import 'scoring.dart';

/// Одно упражнение в плане с личной дозой.
class PlanItem {
  final Exercise ex;
  int sets, target;
  final double kg;
  final String why;
  final int? ownRest;

  /// Строка своего комплекса, из которой взято упражнение.
  final RoutineItem? src;

  /// Зона, из-за боли в которой доза уменьшена.
  String? eased;
  PlanItem(this.ex, this.sets, this.target, this.why, [this.kg = 0, this.ownRest, this.src]);

  int get rest =>
      ownRest ??
      switch (ex.type) {
        'mob' || 'ctl' => 15,
        'iso' || 'bal' => 25,
        'cardio' => 45,
        _ => ex.level >= 3 ? 75 : 45,
      };

  /// Длительность одного подхода на одну сторону, с.
  int get work => ex.dose.sec
      ? target
      : ex.dose.hold > 0
      ? target * (ex.dose.hold + 3)
      : (target * (ex.type == 'str' ? 3.5 : 3)).round();
  int get sides => ex.dose.two ? 2 : 1;
  int get workSeconds => work * sides * sets;
  int get seconds => workSeconds + rest * sets + (sides == 2 ? 8 * sets : 0) + 15;
  double kcal(double weight) => (ex.met * workSeconds + 1.3 * (seconds - workSeconds)) * weight / 3600;

  String get doseText {
    final t = ex.dose.sec
        ? (target >= 120
              ? '${(target / 60).toStringAsFixed(target % 60 == 0 ? 0 : 1).replaceAll('.', ',')} мин'
              : '$target с')
        : ex.dose.hold > 0
        ? '$target раз по ${ex.dose.hold} с'
        : '$target раз';
    return '$sets × $t${ex.dose.two ? ' на сторону' : ''}${kg > 0 ? ', ${fmt(kg)} кг' : ''}';
  }
}

/// Число без лишних нулей. Дробная часть в русском через запятую, в английском через точку.
String fmt(double v) => v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : lang == 'en'
    ? v.toStringAsFixed(1)
    : v.toStringAsFixed(1).replaceAll('.', ',');

class Phase {
  final int n, from, to;
  final String name, about;
  final double weakShare;
  const Phase(this.n, this.from, this.to, this.name, this.about, this.weakShare);
}

const phases = [
  Phase(1, 1, 2, 'Контроль', 'Учимся точной технике с небольшой нагрузкой.', .7),
  Phase(2, 3, 6, 'Слабые звенья', 'Нагружаем отстающие мышцы и добавляем общие движения.', .5),
  Phase(3, 7, 12, 'Общая сила', 'Основные движения всего тела, слабые звенья поддерживаем.', .25),
];

/// Базовые движения для общей силы: мышцы и подпись.
const _patterns = [
  (['quad'], 'Присед'),
  (['lats', 'rhomb'], 'Тяга'),
  (['hambf', 'gmax'], 'Наклон'),
  (['pec', 'triceps'], 'Жим'),
  (['obliq', 'erector', 'tva', 'multif'], 'Корпус'),
  (['gastroc', 'soleus'], 'Голень'),
  (['midtrap', 'lowtrap', 'postdelt'], 'Верх спины'),
  (['gmed', 'addu'], 'Таз сбоку'),
];

class Planner {
  final Content c;
  final Profile p;
  final Map<String, MuscleState> state;
  final Map<String, Progress> progress;
  final Map<String, String> swaps;
  final List<String> focus, pinned;
  final DateTime now;

  /// Состояние зон по дневнику боли.
  final Map<String, PainState> pain;
  Planner(
    this.c,
    this.p,
    this.state,
    this.progress,
    this.swaps,
    this.focus,
    this.pinned, {
    DateTime? now,
    this.pain = const {},
  }) : now = now ?? DateTime.now();

  /// Зона с болью 3–5, которую нагружает упражнение.
  String? easedBy(Exercise e) => e.caut.where((z) => pain[z] == PainState.reduce).firstOrNull;

  /// Упражнение подходит по инвентарю, ограничениям и боли. Место занятий не учитывается.
  bool fits(Exercise e) {
    if (e.eq != 'none' && !p.equipment.contains(e.eq)) return false;
    if (e.caut.any(p.cautions.contains)) return false;
    if (e.caut.any((z) => pain[z] == PainState.stop)) return false;
    if (e.primary.any((m) => state[m]?.pain ?? false)) return false;
    final b = progress[e.id]?.blocked;
    return b == null || !b.isAfter(now);
  }

  /// Слабые мышцы от самых отстающих, затем выбранные в методике.
  List<String> get weak {
    final l = state.entries.where((e) => !e.value.pain && e.value.score != null && e.value.score! < 60).toList()
      ..sort((a, b) => a.value.score!.compareTo(b.value.score!));
    return {...l.map((e) => e.key), ...focus.where((m) => !(state[m]?.pain ?? false))}.toList();
  }

  bool allowed(Exercise e, {String? ctx}) {
    if (!fits(e)) return false;
    return e.ctx.contains(ctx ?? 'home') || ctx == null && e.ctx.contains('gym');
  }

  Exercise _swapped(Exercise e) {
    var cur = e;
    for (var i = 0; i < 4; i++) {
      final s = swaps[cur.id];
      if (s == null) break;
      final n = c.exercises[s];
      if (n == null || !allowed(n)) break;
      cur = n;
    }
    return cur;
  }

  Exercise? pick(List<String> muscles, int phase, Set<String> used, int rot, {String? ctx}) {
    final maxLevel = phase == 1 ? 1 + (p.level == 2 ? 1 : 0) : math.min(3, p.level + (phase == 3 ? 2 : 1));
    final list = <(Exercise, double)>[];
    for (final e in c.exercises.values) {
      if (used.contains(e.id) || !allowed(e, ctx: ctx)) continue;
      final i = muscles.indexWhere(e.primary.contains);
      final j = i < 0 ? muscles.indexWhere(e.secondary.contains) : -1;
      if (i < 0 && j < 0) continue;
      if (e.type == 'mob' || e.type == 'cardio') continue;
      final ms = state[muscles.first]?.score ?? 50;
      final cap = ms < 35 ? math.min(maxLevel, 2) : maxLevel;
      if (e.level > cap) continue;
      // При боли 3–5 берём только простые варианты.
      if (e.level > 1 && easedBy(e) != null) continue;
      var s = i >= 0 ? 10.0 - i : 3.0;
      if (i >= 0 && e.primary.first == muscles[i]) s += 2;
      if (phase == 1) s += const {'ctl': 2.0, 'iso': 2.0, 'bal': .5}[e.type] ?? 0;
      if (phase > 1) s += const {'str': 2.0, 'bal': .5}[e.type] ?? 0;
      s +=
          (e.level - 1) *
          (phase == 1
              ? -.5
              : ms < 35
              ? .2
              : 1.2);
      list.add((e, s));
    }
    if (list.isEmpty) return null;
    list.sort((a, b) => b.$2.compareTo(a.$2));
    // Чередуем два лучших варианта между тренировками А и Б.
    final top = list.where((x) => x.$2 >= list.first.$2 - 1.6).take(2).toList();
    final e = ctx == null ? _swapped(top[rot % top.length].$1) : top[rot % top.length].$1;
    return used.contains(e.id) ? top.first.$1 : e;
  }

  PlanItem item(Exercise e, String why, {int? sets, int phase = 2}) {
    final pr = progress[e.id];
    final n = sets ?? (phase == 1 ? math.min(2, e.dose.sets) : e.dose.sets);
    final z = easedBy(e);
    if (z == null) return PlanItem(e, n, pr?.target ?? e.dose.lo, why, pr?.kg ?? 0);
    // Боль 3–5: на подход меньше и не выше начальной дозы.
    return PlanItem(e, math.max(1, n - 1), math.min(pr?.target ?? e.dose.lo, e.dose.lo), why, pr?.kg ?? 0)..eased = z;
  }

  /// Готовый набор до или после пробежки: порядок задан, лишнее по времени отбрасывается.
  List<PlanItem> runSet(String kind, int minutes) {
    final out = <PlanItem>[];
    var time = 0;
    for (final id in runSets[kind]!) {
      final e = c.exercises[id];
      if (e == null || !fits(e)) continue;
      final it = item(e, c.mName(e.primary.first), sets: minutes >= 10 ? math.min(2, e.dose.sets) : 1);
      if (out.isNotEmpty && time + it.seconds > minutes * 60 + 45) continue;
      out.add(it);
      time += it.seconds;
    }
    return out;
  }

  /// Тренировка программы. week начинается с 1, index: номер занятия.
  List<PlanItem> session(int week, int index) {
    final ph = phaseOf(week);
    final budget = p.minutes * 60;
    final out = <PlanItem>[];
    final used = <String>{};
    final w = weak;
    var time = 0;
    bool add(Exercise? e, String why, {int? sets}) {
      if (e == null || used.contains(e.id)) return false;
      final it = item(e, why, sets: sets, phase: ph.n);
      while (it.sets > 1 && time + it.seconds > budget + 45) {
        it.sets--;
      }
      if (out.length > 2 && time + it.seconds > budget + 60) return false;
      used.add(e.id);
      out.add(it);
      time += it.seconds;
      return true;
    }

    // Подготовка: одно короткое движение.
    final warm = [
      'march',
      'cat_cow',
      'wall_slide',
      'pelvic_tilt',
      'knee_wall',
      'tx_ext_chair',
    ].map((i) => c.exercises[i]).whereType<Exercise>().where(allowed).toList();
    if (warm.isNotEmpty && p.minutes >= 12) add(warm[index % warm.length], 'Подготовка', sets: 1);

    for (final id in pinned) {
      final e = c.exercises[id];
      if (e != null && allowed(e) && time < budget * .5) add(_swapped(e), 'Добавлено вами');
    }

    final left = math.max(0, budget - time);
    final weakBudget = time + left * (w.isEmpty ? 0 : ph.weakShare);
    // Самые слабые мышцы попадают в каждое второе занятие или чаще.
    final n = w.length;
    final pool = math.min(n, 8);
    for (var i = 0; i < pool && time < weakBudget; i++) {
      final m = w[(i + index * math.max<int>(1, pool ~/ 2)) % pool];
      if (out.any((o) => o.ex.primary.contains(m) && o.why != 'Подготовка')) continue;
      final st = state[m];
      add(
        pick([m], ph.n, used, index ~/ 2),
        st?.score == null ? 'Из методики: ${c.mName(m).toLowerCase()}' : 'Слабое звено: ${c.mName(m).toLowerCase()}',
      );
    }
    // Общие движения: со сдвигом, чтобы за 2 занятия пройти всё тело.
    for (var i = 0; i < _patterns.length && time < budget - 60; i++) {
      final (ms, name) = _patterns[(i + index * 4) % _patterns.length];
      final ok = ms.where((m) => !(state[m]?.pain ?? false)).toList();
      if (ok.isEmpty) continue;
      if (out.any((o) => o.ex.primary.any(ok.contains) && o.why != 'Подготовка')) continue;
      add(pick(ok, ph.n, used, index ~/ 2), 'Общая сила: ${name.toLowerCase()}');
    }
    return out;
  }

  /// Короткая подборка под ситуацию: стол, транспорт, прогулка.
  List<PlanItem> quick(String ctx, int minutes, int seed, {int sets = 1}) {
    if (runSets.containsKey(ctx)) return runSet(ctx, minutes);
    final used = <String>{};
    final out = <PlanItem>[];
    var time = 0;
    final w = weak.toSet();
    final all = c.exercises.values.where((e) => allowed(e, ctx: ctx)).toList();
    double rank(Exercise e) {
      final h = ((e.id.hashCode ^ (seed * 7919)) & 1023) / 1023;
      return (e.primary.any(w.contains) ? 1.2 : 0) + h - (e.eq == 'none' || e.eq == 'chair' || e.eq == 'wall' ? 0 : .8);
    }

    all.sort((a, b) => rank(b).compareTo(rank(a)));
    final regions = <String, int>{};
    for (var round = 1; round <= 3; round++) {
      for (final e in all) {
        if (time >= minutes * 60 - 20) break;
        if (used.contains(e.id)) continue;
        final r = c.muscles[e.primary.first]!.region;
        if ((regions[r] ?? 0) >= round) continue;
        final it = item(e, c.mName(e.primary.first), sets: ctx == 'walk' ? math.min(3, e.dose.sets) : sets);
        if (time + it.seconds > minutes * 60 + 60) continue;
        used.add(e.id);
        regions[r] = (regions[r] ?? 0) + 1;
        out.add(it);
        time += it.seconds;
      }
    }
    return out;
  }
}

/// Наборы для бегуна. До пробежки только движения, без долгих растяжек:
/// растяжка не снижала ни риск травм, ни боль в мышцах после нагрузки.
const runSets = {
  'prerun': ['march', 'hinge', 'squat', 'hip_ext_stand', 'single_stance', 'calf_raise', 'knee_wall', 'toe_walk'],
  'postrun': [
    'short_foot',
    'toe_lift',
    'soleus_seat',
    'calf_stretch',
    'hipflex_stretch',
    'piri_stretch',
    'ham_stretch',
  ],
};

Phase phaseOf(int week) => week <= 2
    ? phases[0]
    : week <= 6
    ? phases[1]
    : phases[2];

/// Шаг изменения дозы: секунды или повторы.
int doseStep(Exercise e) => e.dose.sec ? (e.dose.lo >= 120 ? 30 : 5) : (e.dose.hold > 0 ? 1 : 2);

/// Правило двойной прогрессии. Возвращает сообщение, если что-то изменилось.
String? applyFeedback(
  Exercise e,
  String fb,
  double kg,
  Map<String, Progress> progress,
  Map<String, String> swaps,
  Content c,
  bool Function(Exercise) allowed,
  DateTime now,
) {
  final p = progress.putIfAbsent(e.id, () => Progress(e.dose.lo));
  p.kg = kg;
  final step = doseStep(e);
  switch (fb) {
    case 'easy':
      if (p.target < e.dose.hi) {
        p.target = math.min(e.dose.hi, p.target + step);
        p.ease = 0;
        return null;
      }
      p.ease++;
      if (p.ease < 2) return null;
      p.ease = 0;
      final h = c.exercises[e.harder];
      if (h != null && allowed(h)) {
        swaps[e.id] = h.id;
        if (swaps[h.id] == e.id) swaps.remove(h.id);
        return '«${e.name}» даётся легко дважды подряд. Дальше: «${h.name}».';
      }
      if (e.eq == 'db') return '«${e.name}»: прибавьте 0,5–2 кг.';
      p.target = math.min((e.dose.hi * 1.5).round(), p.target + step);
      return '«${e.name}»: цель выросла.';
    case 'ok':
      p.ease = 0;
      if (p.target < e.dose.hi) p.target = math.min(e.dose.hi, p.target + math.max(1, step ~/ 2));
    case 'hard':
      p.ease = 0;
      p.target = math.max((e.dose.lo * .6).round().clamp(1, 9999), p.target - step);
    case 'pain':
      p.ease = 0;
      final s = c.exercises[e.easier];
      if (s != null && allowed(s)) {
        swaps[e.id] = s.id;
        if (swaps[s.id] == e.id) swaps.remove(s.id);
        p.blocked = now.add(const Duration(days: 14));
        return '«${e.name}» убрано на 2 недели. Вместо него: «${s.name}».';
      }
      p.blocked = now.add(const Duration(days: 14));
      return '«${e.name}» убрано на 2 недели из-за боли.';
  }
  return null;
}
