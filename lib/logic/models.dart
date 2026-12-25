class Profile {
  bool male;
  int birthYear, level, days, minutes;
  double weight;
  Set<String> equipment, cautions;
  Profile({
    this.male = true,
    this.birthYear = 1990,
    this.level = 0,
    this.days = 3,
    this.minutes = 25,
    this.weight = 75,
    Set<String>? equipment,
    Set<String>? cautions,
  }) : equipment = equipment ?? {'none', 'chair', 'wall'},
       cautions = cautions ?? {};
  int get age => DateTime.now().year - birthYear;

  Map<String, dynamic> toJson() => {
    'male': male,
    'birthYear': birthYear,
    'level': level,
    'days': days,
    'minutes': minutes,
    'weight': weight,
    'equipment': equipment.toList(),
    'cautions': cautions.toList(),
  };
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    male: j['male'] ?? true,
    birthYear: j['birthYear'] ?? 1990,
    level: j['level'] ?? 0,
    days: j['days'] ?? 3,
    minutes: j['minutes'] ?? 25,
    weight: (j['weight'] as num?)?.toDouble() ?? 75,
    equipment: {...?(j['equipment'] as List?)?.cast<String>()},
    cautions: {...?(j['cautions'] as List?)?.cast<String>()},
  );
}

/// Напоминания о перерывах от сидения. Время в минутах от полуночи.
class Breaks {
  bool on;
  int every, from, to;
  Set<int> days;
  Breaks({this.on = false, this.every = 45, this.from = 9 * 60, this.to = 18 * 60, Set<int>? days})
    : days = days ?? {1, 2, 3, 4, 5};

  /// Первое через интервал после начала дня: человек только что сел.
  List<int> get slots => [for (var t = from + every; t <= to; t += every) t];
  Map<String, dynamic> toJson() => {'on': on, 'e': every, 'f': from, 't': to, 'd': days.toList()};
  factory Breaks.fromJson(Map<String, dynamic>? j) => j == null
      ? Breaks()
      : Breaks(
          on: j['on'] ?? false,
          every: j['e'] ?? 45,
          from: j['f'] ?? 540,
          to: j['t'] ?? 1080,
          days: {...?(j['d'] as List?)?.cast<int>()},
        );
}

class TestResult {
  final String test;
  final DateTime date;
  final double? l, r;
  final bool pain;
  TestResult(this.test, this.date, this.l, this.r, this.pain);
  Map<String, dynamic> toJson() => {'t': test, 'd': date.toIso8601String(), 'l': l, 'r': r, 'p': pain};
  factory TestResult.fromJson(Map<String, dynamic> j) => TestResult(
    j['t'],
    DateTime.parse(j['d']),
    (j['l'] as num?)?.toDouble(),
    (j['r'] as num?)?.toDouble(),
    j['p'] ?? false,
  );
}

/// Отметка боли в зоне, 0–10. На зону одна запись в день.
class PainNote {
  final DateTime date;
  final String zone;
  final int level;
  PainNote(this.date, this.zone, this.level);
  Map<String, dynamic> toJson() => {'d': date.toIso8601String(), 'z': zone, 'l': level};
  factory PainNote.fromJson(Map<String, dynamic> j) => PainNote(DateTime.parse(j['d']), j['z'], j['l']);
}

const feedbackNames = {'easy': 'легко', 'ok': 'нормально', 'hard': 'тяжело', 'pain': 'было больно'};

/// Отзыв: easy, ok, hard, pain.
class DoneExercise {
  final String id, feedback;
  final int sets, target;
  final double kg;
  DoneExercise(this.id, this.sets, this.target, this.feedback, [this.kg = 0]);
  Map<String, dynamic> toJson() => {'id': id, 's': sets, 't': target, 'f': feedback, if (kg > 0) 'kg': kg};
  factory DoneExercise.fromJson(Map<String, dynamic> j) =>
      DoneExercise(j['id'], j['s'], j['t'], j['f'], (j['kg'] as num?)?.toDouble() ?? 0);
}

class Workout {
  final DateTime date;
  final String title;

  /// program, own, quick, walk, single
  final String kind;
  final int seconds;
  final double kcal;
  final List<DoneExercise> items;

  /// Дистанция ходьбы или бега, км. Ноль означает, что её не указали.
  final double km;
  Workout(this.date, this.title, this.kind, this.seconds, this.kcal, this.items, {this.km = 0});
  Map<String, dynamic> toJson() => {
    'd': date.toIso8601String(),
    'n': title,
    'k': kind,
    's': seconds,
    'c': kcal,
    'i': [for (final i in items) i.toJson()],
    if (km > 0) 'km': km,
  };
  factory Workout.fromJson(Map<String, dynamic> j) => Workout(
    DateTime.parse(j['d']),
    j['n'],
    j['k'],
    j['s'],
    (j['c'] as num).toDouble(),
    [for (final i in j['i'] as List) DoneExercise.fromJson(i)],
    km: (j['km'] as num?)?.toDouble() ?? 0,
  );
}

/// Упражнение внутри своего комплекса.
class RoutineItem {
  String ex;
  int sets, target, rest;
  double kg;
  RoutineItem(this.ex, this.sets, this.target, this.rest, [this.kg = 0]);
  RoutineItem copy() => RoutineItem(ex, sets, target, rest, kg);
  Map<String, dynamic> toJson() => {'id': ex, 's': sets, 't': target, 'r': rest, if (kg > 0) 'kg': kg};
  factory RoutineItem.fromJson(Map<String, dynamic> j) =>
      RoutineItem(j['id'], j['s'], j['t'], j['r'] ?? 45, (j['kg'] as num?)?.toDouble() ?? 0);
}

/// Комплекс, который собрал пользователь. days: 1 понедельник, 7 воскресенье.
class Routine {
  final String id;
  String name;
  Set<int> days;

  /// Менять повторы и секунды по отзывам.
  bool auto;

  /// Время напоминания в минутах от полуночи. null: не напоминать.
  int? time;
  List<RoutineItem> items;
  Routine(this.id, this.name, this.items, {Set<int>? days, this.auto = true, this.time}) : days = days ?? {};
  Map<String, dynamic> toJson() => {
    'id': id,
    'n': name,
    'd': days.toList(),
    'a': auto,
    if (time != null) 't': time,
    'i': [for (final i in items) i.toJson()],
  };
  factory Routine.fromJson(Map<String, dynamic> j) => Routine(
    j['id'],
    j['n'],
    [for (final i in j['i'] as List) RoutineItem.fromJson(i)],
    days: {...?(j['d'] as List?)?.cast<int>()},
    auto: j['a'] ?? true,
    time: j['t'],
  );
}

/// Личная прогрессия по одному упражнению.
class Progress {
  int target, ease;
  double kg;
  DateTime? blocked;
  Progress(this.target, {this.ease = 0, this.kg = 0, this.blocked});
  Map<String, dynamic> toJson() => {'t': target, 'e': ease, 'kg': kg, 'b': blocked?.toIso8601String()};
  factory Progress.fromJson(Map<String, dynamic> j) => Progress(
    j['t'],
    ease: j['e'] ?? 0,
    kg: (j['kg'] as num?)?.toDouble() ?? 0,
    blocked: j['b'] == null ? null : DateTime.parse(j['b']),
  );
}
