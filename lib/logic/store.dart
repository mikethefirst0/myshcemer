import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/content.dart';
import 'models.dart';
import 'planner.dart';
import 'scoring.dart';

class Store extends ChangeNotifier {
  static const _key = 'opora_v1';
  static late Store I;
  final Content c;
  Store(this.c);

  Profile profile = Profile();
  bool onboarded = false;
  bool saveFailed = false;
  String theme = 'system';
  DateTime? start;
  List<TestResult> tests = [];
  List<Workout> workouts = [];
  Map<String, Progress> progress = {};
  Map<String, String> swaps = {};
  List<String> focus = [], pinned = [];
  SharedPreferences? _sp;

  Map<String, TestResult>? _latest;
  Map<String, MuscleState>? _state;

  Future<void> load() async {
    try {
      _sp = await SharedPreferences.getInstance();
      final s = _sp!.getString(_key);
      if (s != null) _read(jsonDecode(s));
    } catch (_) {
      saveFailed = true;
    }
  }

  Map<String, dynamic> toJson() => {
    'v': 1,
    'profile': profile.toJson(),
    'onboarded': onboarded,
    'theme': theme,
    'start': start?.toIso8601String(),
    'tests': [for (final t in tests) t.toJson()],
    'workouts': [for (final w in workouts) w.toJson()],
    'progress': {for (final e in progress.entries) e.key: e.value.toJson()},
    'swaps': swaps,
    'focus': focus,
    'pinned': pinned,
  };

  void _read(Map<String, dynamic> j) {
    profile = Profile.fromJson(j['profile']);
    onboarded = j['onboarded'] ?? false;
    theme = j['theme'] ?? 'system';
    start = j['start'] == null ? null : DateTime.parse(j['start']);
    tests = [
      for (final t in j['tests'] as List)
        if (c.tests.containsKey(t['t'])) TestResult.fromJson(t),
    ];
    workouts = [for (final w in j['workouts'] as List) Workout.fromJson(w)];
    progress = {
      for (final e in (j['progress'] as Map<String, dynamic>).entries)
        if (c.exercises.containsKey(e.key)) e.key: Progress.fromJson(e.value),
    };
    swaps = (j['swaps'] as Map).cast<String, String>();
    focus = [...(j['focus'] as List).cast<String>().where(c.muscles.containsKey)];
    pinned = [...(j['pinned'] as List).cast<String>().where(c.exercises.containsKey)];
  }

  /// Полная замена данных из копии. Бросает исключение, если файл чужой.
  void importJson(String s) {
    final j = jsonDecode(s);
    if (j is! Map<String, dynamic> || j['v'] != 1 || j['profile'] == null) throw const FormatException();
    final backup = toJson();
    try {
      _read(j);
    } catch (_) {
      _read(backup);
      rethrow;
    }
    changed();
  }

  void reset() {
    profile = Profile();
    onboarded = false;
    start = null;
    tests = [];
    workouts = [];
    progress = {};
    swaps = {};
    focus = [];
    pinned = [];
    changed();
  }

  void changed() {
    _latest = null;
    _state = null;
    notifyListeners();
    _save();
  }

  Future<void> _save() async {
    try {
      final ok = await _sp?.setString(_key, jsonEncode(toJson())) ?? false;
      if (saveFailed == ok) {
        saveFailed = !ok;
        notifyListeners();
      }
    } catch (_) {
      saveFailed = true;
    }
  }

  Map<String, TestResult> get latest {
    if (_latest != null) return _latest!;
    final m = <String, TestResult>{};
    for (final t in tests) {
      final o = m[t.test];
      if (o == null || !t.date.isBefore(o.date)) m[t.test] = t;
    }
    return _latest = m;
  }

  Map<String, MuscleState> get state =>
      _state ??= {for (final m in c.muscles.keys) m: muscleState(m, c, latest, profile)};

  Planner get planner => Planner(c, profile, state, progress, swaps, focus, pinned);

  int get week => start == null ? 1 : DateTime.now().difference(start!).inDays ~/ 7 + 1;

  /// После 12 недель идут поддерживающие недели третьей фазы.
  int get cycleWeek => week;
  int get programCount => workouts.where((w) => w.kind == 'program').length;
  List<PlanItem> get todaySession => planner.session(week, programCount);

  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime get monday {
    final t = day(DateTime.now());
    return DateTime(t.year, t.month, t.day - (t.weekday - 1));
  }

  List<Workout> get thisWeek => workouts.where((w) => !w.date.isBefore(monday)).toList();
  int get weekProgramDone => thisWeek.where((w) => w.kind == 'program').length;
  bool get doneToday => workouts.any((w) => w.kind == 'program' && day(w.date) == day(DateTime.now()));

  DateTime? get lastScreening {
    final q = c.tests.values.where((t) => t.quick).map((t) => t.id).toSet();
    final d = tests.where((t) => q.contains(t.test)).map((t) => t.date).toList()..sort();
    return d.isEmpty ? null : d.last;
  }

  bool get retestDue => lastScreening != null && DateTime.now().difference(lastScreening!).inDays >= 28;

  void addTest(TestResult r) {
    tests.add(r);
    changed();
  }

  List<String> addWorkout(Workout w) {
    if (w.kind == 'program') start ??= day(w.date);
    workouts.add(w);
    final notes = <String>[];
    final pl = planner;
    for (final i in w.items) {
      final e = c.exercises[i.id];
      if (e == null) continue;
      final n = applyFeedback(e, i.feedback, i.kg, progress, swaps, c, pl.allowed, w.date);
      if (n != null) notes.add(n);
    }
    changed();
    return notes;
  }

  void deleteWorkout(Workout w) {
    workouts.remove(w);
    changed();
  }

  void togglePin(String id) {
    if (!pinned.remove(id)) pinned.add(id);
    changed();
  }

  void toggleFocus(List<String> ms) {
    if (ms.every(focus.contains)) {
      focus.removeWhere(ms.contains);
    } else {
      focus = {...focus, ...ms}.toList();
    }
    changed();
  }

  /// Текстовый отчёт для врача или тренера.
  String report() {
    final b = StringBuffer('Мышцемер: домашние тесты мышц\n')
      ..writeln('${profile.male ? 'Мужчина' : 'Женщина'}, ${profile.age} лет, ${fmt(profile.weight)} кг')
      ..writeln('Это скрининг силы и выносливости, а не диагноз.\n');
    final l = latest.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    for (final r in l) {
      final t = c.tests[r.test]!;
      String v(double? x) => x == null
          ? 'нет'
          : t.metric == 'scale'
          ? '${x.round()} из 3'
          : '${fmt(x)} ${t.unit}';
      final res = t.sides == 2 ? 'лево ${v(r.l)}, право ${v(r.r)}' : v(r.l);
      b.writeln(
        '${ruDate(r.date)} ${t.name} (${c.mName(t.muscles.first).toLowerCase()}): $res'
        '${r.pain ? ', БОЛЬ' : ''}${isAsymmetric(t, r) ? ', разница сторон' : ''}',
      );
    }
    final painful = workouts.expand((w) => w.items.where((i) => i.feedback == 'pain').map((i) => (w.date, i.id)));
    if (painful.isNotEmpty) {
      b.writeln('\nБоль во время упражнений:');
      for (final (d, id) in painful.toList().reversed.take(20)) {
        b.writeln('${ruDate(d)} ${c.exercises[id]?.name ?? id}');
      }
    }
    b.writeln(
      '\nТренировок всего: ${workouts.length}, за последние 28 дней: '
      '${workouts.where((w) => DateTime.now().difference(w.date).inDays < 28).length}',
    );
    return b.toString();
  }
}

const _mon = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];
String ruDate(DateTime d) => '${d.day} ${_mon[d.month - 1]}${d.year == DateTime.now().year ? '' : ' ${d.year}'}';

String plural(int n, String one, String few, String many) {
  final a = n % 100, b = n % 10;
  final w = a > 10 && a < 20 || b == 0 || b > 4 ? many : (b == 1 ? one : few);
  return '$n $w';
}
