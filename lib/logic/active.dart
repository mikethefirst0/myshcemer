import 'dart:math' as math;

import '../data/content.dart';
import 'models.dart';
import 'planner.dart';

/// Строка прерванной тренировки. Упражнение хранится по id, чтобы пережить смену языка.
class ActiveItem {
  final String id, why;
  final int sets, target;
  final double kg;
  final int? rest;

  /// Номер строки своего комплекса, из которой взято упражнение.
  final int? row;
  const ActiveItem(this.id, this.sets, this.target, this.why, this.kg, this.rest, this.row);

  Map<String, dynamic> toJson() => {
    'id': id,
    's': sets,
    't': target,
    if (why.isNotEmpty) 'w': why,
    if (kg > 0) 'kg': kg,
    if (rest != null) 'r': rest,
    if (row != null) 'n': row,
  };
  factory ActiveItem.fromJson(Map<String, dynamic> j) =>
      ActiveItem(j['id'], j['s'], j['t'], j['w'] ?? '', (j['kg'] as num?)?.toDouble() ?? 0, j['r'], j['n']);
}

/// Незаконченная тренировка: по ней плеер продолжает занятие после закрытия приложения.
class ActiveWorkout {
  /// Сколько времени после последней отметки занятие ещё можно продолжить, а не только записать.
  static const window = Duration(hours: 6);

  /// Начало занятия. Отличает одно занятие от другого.
  final DateTime started;

  /// Последняя отметка.
  final DateTime at;
  final String title, kind;
  final String? routine;
  final List<ActiveItem> items;

  /// Где остановились: упражнение, подход, сторона. rate: подходы сделаны, ждём отзыв.
  final int index, set, side;
  final bool rate;
  final double kg;

  /// Сделанное и номера строк items, к которым оно относится.
  final List<DoneExercise> done;
  final List<int> rows;

  /// Прошло на экране тренировки, с. Время, пока приложение было закрыто, не входит.
  final int elapsed;

  /// Расчётная длительность и расход сделанного.
  final int seconds;
  final double kcal;

  ActiveWorkout({
    required this.started,
    required this.at,
    required this.title,
    required this.kind,
    required this.items,
    this.routine,
    this.index = 0,
    this.set = 1,
    this.side = 0,
    this.rate = false,
    this.kg = 0,
    this.done = const [],
    this.rows = const [],
    this.elapsed = 0,
    this.seconds = 0,
    this.kcal = 0,
  });

  static List<ActiveItem> itemsOf(List<PlanItem> plan, Routine? r) => [
    for (final i in plan) ActiveItem(i.ex.id, i.sets, i.target, i.why, i.kg, i.ownRest, _row(r, i.src)),
  ];

  static int? _row(Routine? r, RoutineItem? src) {
    final n = r == null || src == null ? -1 : r.items.indexWhere((x) => identical(x, src));
    return n < 0 ? null : n;
  }

  /// Нечего терять: ни одного сделанного упражнения или подхода.
  bool get blank => done.isEmpty && set == 1 && side == 0 && !rate;

  /// Часы перевели назад: отметка «из будущего» не даёт продолжать занятие бесконечно.
  bool resumable(DateTime now) {
    final d = now.difference(at);
    return !d.isNegative && d < window;
  }

  /// План с прежними дозами. Комплекс могли изменить: строка ищется по номеру, затем по упражнению.
  List<PlanItem> plan(Content c, Routine? r) => [
    for (final i in items) PlanItem(c.exercises[i.id]!, i.sets, i.target, i.why, i.kg, i.rest, _source(r, i)),
  ];

  static RoutineItem? _source(Routine? r, ActiveItem i) {
    final n = i.row;
    if (r == null || n == null) return null;
    if (n < r.items.length && r.items[n].ex == i.id) return r.items[n];
    return r.items.where((x) => x.ex == i.id).firstOrNull;
  }

  /// Строки комплекса в порядке done.
  List<RoutineItem?> own(Routine? r) => [for (final n in rows) _source(r, items[n])];

  /// Запись в историю.
  Workout workout(DateTime date, String title) {
    // Реальное время, но без забытого на паузе телефона.
    final secs = math.max(30, math.min(elapsed, (seconds * 1.6).round()));
    // Меньше половины программы не считаем полной тренировкой.
    final short = (kind == 'program' || kind == 'own') && done.length * 2 < items.length;
    return Workout(date, title, short ? 'quick' : kind, secs, kcal, done);
  }

  Map<String, dynamic> toJson() => {
    'b': started.toIso8601String(),
    'd': at.toIso8601String(),
    'n': title,
    'k': kind,
    if (routine != null) 'r': routine,
    'i': [for (final i in items) i.toJson()],
    'x': index,
    'set': set,
    'side': side,
    'rate': rate,
    'kg': kg,
    'done': [for (final d in done) d.toJson()],
    'rows': rows,
    'e': elapsed,
    's': seconds,
    'c': kcal,
  };

  /// Бросает исключение, если черновик повреждён или его упражнений больше нет в базе.
  factory ActiveWorkout.fromJson(Map<String, dynamic> j, Content c) {
    final a = ActiveWorkout(
      started: DateTime.parse(j['b']),
      at: DateTime.parse(j['d']),
      title: j['n'],
      kind: j['k'],
      routine: j['r'],
      items: [for (final i in j['i'] as List) ActiveItem.fromJson(i)],
      index: j['x'],
      set: j['set'],
      side: j['side'],
      rate: j['rate'],
      kg: (j['kg'] as num).toDouble(),
      done: [for (final d in j['done'] as List) DoneExercise.fromJson(d)],
      rows: [...(j['rows'] as List).cast<int>()],
      elapsed: j['e'],
      seconds: j['s'],
      kcal: (j['c'] as num).toDouble(),
    );
    final n = a.items.length;
    if (a.items.any((i) => !c.exercises.containsKey(i.id) || (i.row ?? 0) < 0) ||
        a.index < 0 ||
        a.index >= n ||
        a.set < 1 ||
        a.set > a.items[a.index].sets ||
        a.side < 0 ||
        a.side >= (c.exercises[a.items[a.index].id]!.dose.two ? 2 : 1) ||
        a.rows.length != a.done.length ||
        a.rows.any((r) => r < 0 || r >= n)) {
      throw const FormatException('broken active workout');
    }
    return a;
  }
}
