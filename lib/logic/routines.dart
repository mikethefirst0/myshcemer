import 'dart:math' as math;

import '../data/content.dart';
import 'models.dart';
import 'planner.dart';

/// Готовая цель, из которой собирается черновик комплекса.
class Goal {
  final String id, name, about;
  final List<List<String>> groups;
  final String? ctx;
  const Goal(this.id, this.name, this.about, this.groups, {this.ctx});
}

const goals = [
  Goal('weak', 'Мои слабые мышцы', 'По результатам ваших тестов', []),
  Goal('full', 'Всё тело', 'Основные движения для крупных мышц', [
    ['quad'],
    ['lats', 'rhomb'],
    ['hambf', 'gmax'],
    ['pec', 'triceps'],
    ['obliq', 'tva', 'multif'],
    ['gastroc', 'soleus'],
    ['midtrap', 'lowtrap', 'postdelt'],
    ['gmed', 'addu'],
  ]),
  Goal('posture', 'Осанка и шея', 'Верх спины, лопатки, глубокие мышцы шеи', [
    ['midtrap', 'rhomb'],
    ['dnf', 'scm'],
    ['lowtrap', 'serratus'],
    ['erector', 'multif'],
    ['infra', 'postdelt'],
    ['neckext'],
  ]),
  Goal('core', 'Корпус', 'Живот, бока и поясница', [
    ['tva'],
    ['obliq', 'ql'],
    ['multif', 'erector'],
    ['rectus'],
    ['gmax'],
    ['pelvic', 'diaph'],
  ]),
  Goal('knees', 'Колени и бёдра', 'Бедро и ягодицы, которые держат колено', [
    ['quad', 'vmo'],
    ['gmed', 'gmin'],
    ['hambf', 'hammed'],
    ['gmax'],
    ['soleus'],
    ['addu'],
  ]),
  Goal('run', 'Ноги для бега', 'Голень, стопа, ягодицы и корпус', [
    ['soleus', 'gastroc'],
    ['gmed'],
    ['hambf', 'gmax'],
    ['quad'],
    ['footcore', 'tibpost'],
    ['obliq', 'ql'],
    ['iliopsoas'],
    ['tibant'],
  ]),
  Goal('feet', 'Стопы и голень', 'Свод стопы, икры, стабильность голеностопа', [
    ['footcore', 'toeflex'],
    ['gastroc', 'soleus'],
    ['tibpost'],
    ['peron'],
    ['tibant'],
  ]),
  Goal('shoulder', 'Плечи', 'Вращательная манжета, лопатка, дельты', [
    ['infra', 'supra'],
    ['lowtrap', 'midtrap'],
    ['serratus'],
    ['subscap'],
    ['middelt', 'antdelt'],
    ['rhomb', 'lats'],
  ]),
  Goal('arms', 'Руки и кисти', 'Плечо, предплечье и хват', [
    ['biceps', 'brachialis'],
    ['triceps'],
    ['wristext'],
    ['wristflex', 'handint'],
    ['supin', 'pronat'],
  ]),
  Goal('desk', 'За столом', 'Сидя и рядом со стулом', [], ctx: 'desk'),
  Goal('bus', 'В транспорте', 'Незаметно, сидя или стоя', [], ctx: 'bus'),
];

const _warmIds = ['march', 'cat_cow', 'wall_slide', 'pelvic_tilt', 'knee_wall', 'tx_ext_chair'];

RoutineItem routineItem(PlanItem i) => RoutineItem(i.ex.id, i.sets, i.target, i.rest, i.kg);

extension RoutinePlanner on Planner {
  /// Почему упражнение сейчас нельзя делать. null, если можно.
  String? stopped(Exercise e) {
    final b = progress[e.id]?.blocked;
    if (b != null && b.isAfter(now)) return 'была боль, пауза до ${b.day}.${b.month.toString().padLeft(2, '0')}';
    if (e.primary.any((m) => state[m]?.pain ?? false)) return 'боль в тесте этой мышцы';
    return null;
  }

  Exercise? warmUp(int seed) {
    final l = _warmIds.map((i) => c.exercises[i]).whereType<Exercise>().where(allowed).toList();
    return l.isEmpty ? null : l[seed % l.length];
  }

  /// Черновик комплекса под цель и время.
  List<PlanItem> build(Goal g, int minutes, {int seed = 0}) {
    if (g.ctx != null) return quick(g.ctx!, minutes, seed);
    var groups = g.groups;
    if (g.id == 'weak') {
      final w = weak;
      groups = w.isEmpty
          ? goals[1].groups
          : [
              for (final m in w.take(10)) [m],
            ];
    }
    final budget = minutes * 60;
    final out = <PlanItem>[];
    final used = <String>{};
    var time = 0;
    void add(Exercise? e, String why, int? sets) {
      if (e == null || used.contains(e.id)) return;
      final it = item(e, why, sets: sets);
      while (it.sets > 1 && time + it.seconds > budget + 30) {
        it.sets--;
      }
      if (out.isNotEmpty && time + it.seconds > budget + 45) return;
      used.add(e.id);
      out.add(it);
      time += it.seconds;
    }

    if (minutes >= 10) add(warmUp(seed), 'Подготовка', 1);
    final sets = minutes <= 5
        ? 1
        : minutes <= 10
        ? 2
        : null;
    // Второй и третий круг добавляют другие упражнения на те же мышцы, пока есть время.
    for (var round = 0; round < 3; round++) {
      for (var i = 0; i < groups.length && time < budget - 60; i++) {
        final ms = groups[i].where((m) => !(state[m]?.pain ?? false)).toList();
        if (ms.isEmpty) continue;
        final e = pick(ms, p.level == 0 ? 1 : 2, used, seed);
        add(e, e == null ? '' : c.mName(ms.firstWhere(e.primary.contains, orElse: () => ms.first)), sets);
      }
    }
    return arrange(out);
  }

  List<PlanItem> plan(Routine r) => [
    for (final i in r.items) PlanItem(c.exercises[i.ex]!, i.sets, i.target, '', i.kg, i.rest, i),
  ];
}

const _large = {'quad', 'gmax', 'hambf', 'hammed', 'lats', 'pec', 'erector', 'rhomb', 'vmo'};

int _order(Exercise e) => switch (e.type) {
  'mob' || 'cardio' => 0,
  'bal' => 1,
  'str' => e.primary.any(_large.contains) ? 2 : 3,
  'ctl' => 4,
  _ => 5,
};

/// Порядок: подготовка, равновесие на свежие силы, крупные мышцы, мелкие, контроль, удержания.
List<PlanItem> arrange(List<PlanItem> l) {
  final idx = {for (final (i, x) in l.indexed) x: i};
  int o(PlanItem i) => _warmIds.contains(i.ex.id) ? 0 : _order(i.ex);
  return [...l]..sort((a, b) => o(a) != o(b) ? o(a) - o(b) : idx[a]! - idx[b]!);
}

int secondsOf(Iterable<PlanItem> l) => l.fold(0, (a, i) => a + i.seconds);

/// Подсказка в редакторе. fix: готовое исправление, если оно однозначное.
class Hint {
  final String text;
  final String? action;
  final void Function()? fix;
  const Hint(this.text, [this.action, this.fix]);
}

List<Hint> routineHints(Planner p, Routine r) {
  final items = p.plan(r);
  if (items.isEmpty) return const [];
  final out = <Hint>[];
  final caut = items.where((i) => i.ex.caut.any(p.p.cautions.contains)).toList();
  if (caut.isNotEmpty) {
    out.add(
      Hint('«${caut.first.ex.name}» нагружает зону, которую вы отметили как беречь. Согласуйте с врачом или замените.'),
    );
  }
  final str = items.where((i) => i.ex.type == 'str').toList();
  final sec = secondsOf(items);
  final f = items.first.ex;
  final w = p.warmUp(r.items.length);
  if (sec >= 900 && str.isNotEmpty && _order(f) != 0 && !_warmIds.contains(f.id) && w != null) {
    out.add(
      Hint('Нет разминки. Начните с лёгкого движения.', 'Добавить', () {
        r.items.insert(0, routineItem(p.item(w, '', sets: 1)));
      }),
    );
  }
  final one = str.where((i) => i.sets == 1).toList();
  if (one.length >= 2) {
    out.add(
      Hint(
        'Для роста силы ACSM (2026) советует 2–3 подхода, а здесь в ${one.length} упражнениях по одному.',
        'Сделать 2',
        () {
          for (final i in one) {
            i.src!.sets = 2;
          }
        },
      ),
    );
  }
  bool has(List<String> ms) => items.any((i) => i.ex.type != 'mob' && i.ex.primary.any(ms.contains));
  if (has(['pec', 'antdelt']) && !has(['lats', 'rhomb', 'midtrap', 'lowtrap', 'postdelt'])) {
    out.add(const Hint('Есть жим, но нет тяги. Добавьте упражнение на верх спины.'));
  }
  if (sec > 3600) out.add(const Hint('Вышло больше часа. Два коротких комплекса выполнять проще.'));
  if (str.isNotEmpty && r.days.any((d) => r.days.contains(d % 7 + 1))) {
    out.add(const Hint('Дни стоят подряд. После силовой тем же мышцам обычно дают день отдыха.'));
  }
  return out.take(2).toList();
}

/// Доза внутри комплекса меняется по отзыву, как и в программе.
String? feedbackItem(Exercise e, RoutineItem i, String fb) {
  final step = doseStep(e);
  final was = i.target;
  switch (fb) {
    case 'easy':
      i.target = math.max(was, math.min((e.dose.hi * 1.5).round(), was + step));
    case 'ok':
      if (was < e.dose.hi) i.target = math.min(e.dose.hi, was + math.max(1, step ~/ 2));
    case 'hard':
      i.target = math.min(was, math.max((e.dose.lo * .6).round().clamp(1, 9999), was - step));
  }
  if (i.target == was) {
    return fb == 'easy' ? '«${e.name}» уже на верхней границе. Замените на вариант сложнее или добавьте подход.' : null;
  }
  final u = e.dose.sec ? 'с' : 'раз';
  return '«${e.name}»: в следующий раз ${i.target} $u вместо $was.';
}

const weekDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
String daysText(Set<int> d) =>
    d.length == 7 ? 'Каждый день' : [for (final i in d.toList()..sort()) weekDays[i - 1]].join(', ');

String routineText(Planner p, Routine r) {
  final l = p.plan(r);
  return [
    '${r.name}, около ${math.max(1, (secondsOf(l) / 60).round())} мин',
    if (r.days.isNotEmpty) daysText(r.days),
    '',
    for (final (n, i) in l.indexed) '${n + 1}. ${i.ex.name}: ${i.doseText}, отдых ${i.rest} с',
  ].join('\n');
}
