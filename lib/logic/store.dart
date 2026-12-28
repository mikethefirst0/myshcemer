import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/content.dart';
import '../host.dart';
import '../l10n.dart';
import 'active.dart';
import 'active_reminder.dart';
import 'backup.dart';
import 'models.dart';
import 'pain.dart';
import 'planner.dart';
import 'routines.dart';
import 'scoring.dart';

export '../l10n.dart' show plural, ruDate, tr;

/// Pending state of a language switch.
const langLoadingText = 'Загружаем язык…';

/// Failure of loading the content for the chosen language.
const langLoadErrorText = 'Не удалось загрузить язык. Проверьте подключение к интернету.';

/// Pending state of an app name change.
const nameLoadingText = 'Меняем название…';

/// Failure of changing the launcher label for the chosen app name.
const nameErrorText = 'Не удалось сменить название. Подпись под иконкой осталась прежней.';

/// Default time of the daily workout reminder, minutes from midnight (18:00).
const defaultPlanTime = 18 * 60;

/// Default time of the re-check reminder, minutes from midnight (10:00).
const defaultRetestTime = 10 * 60;

class Store extends ChangeNotifier {
  static const _key = 'opora_v1';
  static const _unreadableKey = 'opora_v1_unreadable';
  static late Store I;
  Content c;

  /// Loads the content for a language; replaceable in tests.
  final Future<void> Function(String lang)? contentLoader;

  /// Writes the encoded state to storage; replaceable in tests.
  final Future<bool> Function(String value)? saveWriter;
  Store(this.c, {this.contentLoader, this.saveWriter});

  /// Сообщает о записанной или удалённой тренировке: так она попадает в Health Connect.
  static void Function(Workout w, bool added)? onWorkout;

  Profile profile = Profile();
  bool onboarded = false;
  bool saveFailed = false;

  /// Ответ о красных флагах: тесты и тренировки недоступны, пока не разрешит врач.
  bool redFlags = false;
  String theme = 'system', palette = 'petrol', name = 'sys';
  bool black = false;

  /// Тренировка: голос, сигналы таймера и переходы без нажатий.
  bool voice = false, beeps = true, chain = true;
  Breaks breaks = Breaks();

  /// Напоминать о повторной проверке через четыре недели и каждый день после срока.
  bool retest = false;

  /// Время напоминания о повторной проверке, минуты от полуночи. По умолчанию 10:00.
  int retestTime = defaultRetestTime;

  /// Напоминать о тренировке дня в [planTime].
  bool planRemind = false;

  /// Время напоминания о тренировке дня, минуты от полуночи. По умолчанию 18:00.
  int planTime = defaultPlanTime;

  /// Цвет обоев, живёт до перезапуска.
  Color? wall;
  DateTime? start;
  List<TestResult> tests = [];
  List<Workout> workouts = [];
  Map<String, Progress> progress = {};
  Map<String, String> swaps = {};
  List<String> focus = [], pinned = [];
  List<Routine> routines = [];
  List<PainNote> pains = [];

  /// Незаконченная тренировка. Хранится вместе с данными, но в копию не попадает.
  ActiveWorkout? active;

  /// Когда сохранили файл копии и когда отложили напоминание о нём. Относятся к этому телефону: в копию не попадают.
  DateTime? copied, copyLater;

  /// Данные до последнего восстановления из копии. Живут только до перезапуска приложения.
  Map<String, dynamic>? _beforeImport;

  /// Данные до последнего «Удалить все данные» и прежняя отмена импорта.
  /// Живут до следующего изменения и перезапуска приложения.
  Map<String, dynamic>? _beforeReset, _resetImport;
  bool _resetting = false;

  /// Записывать тренировки в Health Connect.
  bool health = false;

  /// Последняя запись или удаление в Health Connect не удались. Живёт до успешного ответа, выключения или перезапуска.
  bool healthFailed = false;

  /// Notification permission is off while reminders are configured. Transient: not saved to disk.
  bool notifyBlocked = false;

  /// Язык: sys, ru, en.
  String langPref = 'sys';

  /// Выбор языка уже передан в системные настройки языка приложения (Android 13 и новее).
  bool langSync = false;

  /// Language content is being loaded right now. Transient: not saved to disk.
  bool langBusy = false;

  /// Language preference whose content failed to load; shown with a retry action. Transient.
  String? langFailed;

  /// App name is being applied to the launcher label right now. Transient: not saved to disk.
  bool nameBusy = false;

  /// App name whose launcher label failed to change; shown with a retry action. Transient.
  String? nameFailed;

  /// Версия, о новинках которой человек уже прочитал. У новой установки это текущая версия.
  String seen = appVersion;
  SharedPreferences? _sp;
  Map<String, ZonePain>? _pain;

  Map<String, TestResult>? _latest;
  Map<String, MuscleState>? _state;

  Future<void> load() async {
    try {
      _sp = await SharedPreferences.getInstance();
    } catch (_) {
      saveFailed = true;
      return;
    }
    final s = _sp!.getString(_key);
    if (s == null) return;
    final current = toJson();
    try {
      final j = jsonDecode(s);
      if (j is! Map<String, dynamic>) throw const FormatException('stored data is not an object');
      _read(j);
      active = _readActive(j['active']);
      copied = _date(j['copied']);
      copyLater = _date(j['copyLater']);
    } catch (_) {
      _read(current);
      try {
        await _sp!.setString(_unreadableKey, s);
      } catch (_) {}
    }
  }

  static DateTime? _date(Object? s) => s is String ? DateTime.tryParse(s) : null;

  /// Повреждённый черновик не должен мешать загрузке остальных данных.
  ActiveWorkout? _readActive(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    try {
      return ActiveWorkout.fromJson(j, c);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'v': 1,
    'profile': profile.toJson(),
    'onboarded': onboarded,
    'redFlags': redFlags,
    'theme': theme,
    'palette': palette,
    'black': black,
    'name': name,
    'voice': voice,
    'beeps': beeps,
    'chain': chain,
    'breaks': breaks.toJson(),
    'retest': retest,
    'retestTime': retestTime,
    'planRemind': planRemind,
    'planTime': planTime,
    'health': health,
    'lang': langPref,
    'langSync': langSync,
    'seen': seen,
    'pains': [for (final p in pains) p.toJson()],
    'start': start?.toIso8601String(),
    'tests': [for (final t in tests) t.toJson()],
    'workouts': [for (final w in workouts) w.toJson()],
    'progress': {for (final e in progress.entries) e.key: e.value.toJson()},
    'swaps': swaps,
    'focus': focus,
    'pinned': pinned,
    'routines': [for (final r in routines) r.toJson()],
  };

  void _read(Map<String, dynamic> j) {
    profile = Profile.fromJson(j['profile']);
    onboarded = j['onboarded'] ?? false;
    redFlags = j['redFlags'] ?? false;
    theme = j['theme'] ?? 'system';
    palette = j['palette'] ?? 'petrol';
    black = j['black'] ?? false;
    name = j['name'] ?? 'sys';
    voice = j['voice'] ?? false;
    beeps = j['beeps'] ?? true;
    chain = j['chain'] ?? true;
    breaks = Breaks.fromJson(j['breaks']);
    retest = j['retest'] ?? false;
    final rt = j['retestTime'];
    retestTime = rt is int && rt >= 0 && rt < 1440 ? rt : defaultRetestTime;
    planRemind = j['planRemind'] ?? false;
    final pt = j['planTime'];
    planTime = pt is int && pt >= 0 && pt < 1440 ? pt : defaultPlanTime;
    health = j['health'] ?? false;
    healthFailed = false;
    langPref = j['lang'] ?? 'sys';
    langSync = j['langSync'] ?? false;
    seen = j['seen'] ?? '';
    pains = [
      for (final p in j['pains'] as List? ?? const [])
        if (painZones.contains(p['z'])) PainNote.fromJson(p),
    ];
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
    routines = [for (final r in j['routines'] as List? ?? const []) Routine.fromJson(r)];
    for (final r in routines) {
      r.items.removeWhere((i) => !c.exercises.containsKey(i.ex));
    }
  }

  /// Полная замена данных из копии. Бросает исключение, если файл чужой.
  void importJson(String s) {
    final j = jsonDecode(s);
    if (j is! Map<String, dynamic> || j['v'] != 1 || j['profile'] == null) throw const FormatException();
    final backup = _diskState();
    try {
      _read(j);
    } catch (_) {
      _read(backup);
      rethrow;
    }
    // Копия переносит данные, а не историю знакомства с версиями.
    seen = backup['seen'];
    active = null;
    // Данные только что пришли из файла: копия у человека есть.
    copied = DateTime.now();
    copyLater = null;
    langSync = false;
    _beforeImport = backup;
    changed();
  }

  /// Можно ли вернуть данные, которые были до последнего восстановления из копии.
  bool get canUndoImport => _beforeImport != null;

  /// Возвращает данные, которые были до восстановления из копии. Срабатывает один раз за запуск.
  bool undoImport() {
    final backup = _beforeImport;
    if (backup == null) return false;
    _read(backup);
    active = _readActive(backup['active']);
    copied = _date(backup['copied']);
    copyLater = _date(backup['copyLater']);
    _beforeImport = null;
    changed();
    return true;
  }

  void reset() {
    final backup = _diskState();
    final import = _beforeImport;
    if (health) {
      for (final w in workouts) {
        onWorkout?.call(w, false);
      }
    }
    health = false;
    healthFailed = false;
    breaks = Breaks();
    retest = false;
    retestTime = defaultRetestTime;
    planRemind = false;
    planTime = defaultPlanTime;
    profile = Profile();
    onboarded = false;
    redFlags = false;
    start = null;
    tests = [];
    workouts = [];
    progress = {};
    swaps = {};
    focus = [];
    pinned = [];
    routines = [];
    pains = [];
    active = null;
    copied = null;
    copyLater = null;
    _beforeImport = null;
    _beforeReset = backup;
    _resetImport = import;
    _resetting = true;
    changed();
    _resetting = false;
  }

  /// Можно ли вернуть данные, удалённые последним сбросом. Только до следующего изменения.
  bool get canUndoReset => _beforeReset != null;

  /// Возвращает данные, удалённые последним сбросом. Срабатывает один раз и только до следующего изменения.
  bool undoReset() {
    final backup = _beforeReset;
    if (backup == null) return false;
    _beforeReset = null;
    final import = _resetImport;
    _resetImport = null;
    _read(backup);
    active = _readActive(backup['active']);
    copied = _date(backup['copied']);
    copyLater = _date(backup['copyLater']);
    _beforeImport = import;
    changed();
    // Записи вернулись в приложение; в Health Connect их возвращаем, если запись была включена.
    if (health) {
      for (final w in workouts) {
        onWorkout?.call(w, true);
      }
    }
    return true;
  }

  /// Итог записи или удаления в Health Connect. В копию и на диск не попадает.
  void healthResult(bool ok) {
    if (healthFailed == !ok) return;
    healthFailed = !ok;
    notifyListeners();
  }

  /// Сверяет доступ к Health Connect с системой: при запуске и при возврате в приложение.
  Future<void> recheckHealth() async {
    if (!health || await Host.health() == 'on') return;
    health = false;
    healthFailed = false;
    changed();
  }

  /// Whether at least one reminder is currently scheduled.
  bool get hasReminders => reminders.isNotEmpty;

  /// Records a notification permission answer. Transient: not saved to disk.
  void notifyResult(bool ok) {
    final blocked = !ok;
    if (notifyBlocked == blocked) return;
    notifyBlocked = blocked;
    notifyListeners();
  }

  /// Checks the system notification permission on startup and when returning to the app.
  Future<void> recheckNotify() async {
    if (!Host.android) return;
    notifyResult(await Host.notifyAllowed());
  }

  /// App name chosen by the person. The launcher label is updated first; on failure the previous
  /// name stays active and [nameFailed] points at the choice that failed. Returns false when the
  /// label could not be changed or another change is already pending.
  Future<bool> pickName(String id) async {
    if (nameBusy) return false;
    if (id == name) {
      nameFailed = null;
      return true;
    }
    nameBusy = true;
    nameFailed = null;
    notifyListeners();
    try {
      if (!await Host.setName(id)) {
        nameFailed = id;
        return false;
      }
      name = id;
      changed();
      return true;
    } catch (_) {
      nameFailed = id;
      return false;
    } finally {
      nameBusy = false;
      notifyListeners();
    }
  }

  /// Language chosen by the person. On Android 13+ it also goes to the system and is stored there.
  /// Returns false when the switch failed or another switch is already pending; the previous
  /// language stays active and [langFailed] points at the preference that failed.
  Future<bool> pickLang(String pref) async {
    if (langBusy) return false;
    final wasPref = langPref, wasSync = langSync;
    langBusy = true;
    langFailed = null;
    notifyListeners();
    try {
      langSync = await Host.setLang(langTag(pref));
      await useLang(pref);
      return true;
    } catch (_) {
      langPref = wasPref;
      langFailed = pref;
      if (langSync != wasSync) {
        langSync = wasSync;
        try {
          await Host.setLang(langTag(wasPref));
        } catch (_) {
          // The system preference stays as the platform left it; the app still keeps wasPref.
        }
      }
      return false;
    } finally {
      langBusy = false;
      notifyListeners();
    }
  }

  /// Loads the content for a language already stored in the data (import, undo import, system language).
  Future<bool> applyLang() => _applyLang(notifyBusy: true);

  Future<bool> _applyLang({required bool notifyBusy}) async {
    if (langBusy) return false;
    if (resolveLang(langPref) == lang) {
      langFailed = null;
      return true;
    }
    langBusy = true;
    langFailed = null;
    if (notifyBusy) notifyListeners();
    try {
      await useLang();
      return true;
    } catch (_) {
      langFailed = langPref;
      notifyListeners();
      return false;
    } finally {
      langBusy = false;
      if (notifyBusy) notifyListeners();
    }
  }

  /// Reconciles the language with the system: on startup, on resume and when the device language changes.
  /// Returns false when the content for the resolved language could not be loaded.
  Future<bool> syncLang() async {
    if (langBusy) return true;
    final tag = await Host.lang();
    // Before Android 13 there is no system preference: the app stores the language itself.
    if (tag == null) return _applyLang(notifyBusy: false);
    final first = !langSync;
    // First launch after an update or restoring a backup: the saved choice goes to the system once.
    final push = first && tag.isEmpty && langPref != 'sys';
    if (push) await Host.setLang(langTag(langPref));
    final pref = push ? langPref : prefOfTag(tag);
    if (pref == langPref && resolveLang(pref) == lang) {
      if (first) {
        langSync = true;
        changed();
      }
      return true;
    }
    final wasPref = langPref, wasSync = langSync;
    langBusy = true;
    langFailed = null;
    try {
      if (first) langSync = true;
      await useLang(pref);
      return true;
    } catch (_) {
      langPref = wasPref;
      langSync = wasSync;
      langFailed = pref;
      notifyListeners();
      return false;
    } finally {
      langBusy = false;
    }
  }

  /// Applies the language from the settings and reloads the content in it.
  /// The preference is committed only after the content loads, so a failure leaves the current
  /// language fully in place.
  Future<void> useLang([String? pref]) async {
    final target = pref ?? langPref;
    final l = resolveLang(target), was0 = lang;
    if (l != lang) {
      await (contentLoader ?? Content.load)(l);
      setLang(l);
      c = Content.I;
    }
    final prefChanged = target != langPref;
    langPref = target;
    if (prefChanged || l != was0) changed();
  }

  void changed() {
    if (!_resetting) {
      _beforeReset = null;
      _resetImport = null;
    }
    _latest = null;
    _state = null;
    _pain = null;
    notifyListeners();
    _save();
  }

  /// Всё, что хранится на диске: данные из копии и отметки этого телефона.
  Map<String, dynamic> _diskState() => {
    ...toJson(),
    if (active != null) 'active': active!.toJson(),
    if (copied != null) 'copied': copied!.toIso8601String(),
    if (copyLater != null) 'copyLater': copyLater!.toIso8601String(),
  };

  Future<bool> _save() async {
    try {
      final data = jsonEncode(_diskState());
      final ok = saveWriter != null ? await saveWriter!(data) : (await _sp?.setString(_key, data)) ?? false;
      _setSaveFailed(!ok);
      return ok;
    } catch (_) {
      _setSaveFailed(true);
      return false;
    }
  }

  void _setSaveFailed(bool failed) {
    if (saveFailed == failed) return;
    saveFailed = failed;
    notifyListeners();
  }

  /// Tries to save the current state again after a storage failure.
  Future<bool> retrySave() => _save();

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

  Planner get planner => Planner(
    c,
    profile,
    state,
    progress,
    swaps,
    focus,
    pinned,
    pain: {for (final e in pain.entries) e.key: e.value.state},
  );

  /// Состояние зон по дневнику боли на сегодня.
  Map<String, ZonePain> get pain => _pain ??= painNow(pains, DateTime.now());

  /// Одна отметка на зону в день: новая заменяет прежнюю.
  void setPain(String zone, int level, [DateTime? at]) {
    final d = at ?? DateTime.now();
    pains.removeWhere((p) => p.zone == zone && day(p.date) == day(d));
    pains.add(PainNote(d, zone, level));
    changed();
  }

  /// Отменяет сохранение: убирает новую отметку и возвращает заменённую на прежнее место.
  void undoPain(PainNote saved, PainNote? previous, int index) {
    if (!pains.remove(saved)) return;
    if (previous != null && !pains.contains(previous)) {
      pains.insert(index.clamp(0, pains.length), previous);
    }
    changed();
  }

  /// Все выполнения упражнения от старых к новым.
  List<(DateTime, DoneExercise)> historyOf(String id) => [
    for (final w in workouts)
      for (final i in w.items)
        if (i.id == id) (w.date, i),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  int get week => weekAt(DateTime.now());
  int weekAt(DateTime d) => start == null ? 1 : d.difference(start!).inDays ~/ 7 + 1;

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
  int get weekProgramDone => thisWeek.where(counts).length;

  /// Идёт в недельную цель: занятие программы или свой комплекс от 10 минут.
  static bool counts(Workout w) => w.kind == 'program' || w.kind == 'own' && w.seconds >= 600;
  bool get doneToday => workouts.any((w) => counts(w) && day(w.date) == day(DateTime.now()));

  DateTime? get lastScreening {
    final q = c.tests.values.where((t) => t.quick).map((t) => t.id).toSet();
    final d = tests.where((t) => q.contains(t.test)).map((t) => t.date).toList()..sort();
    return d.isEmpty ? null : d.last;
  }

  bool get retestDue => lastScreening != null && DateTime.now().difference(lastScreening!).inDays >= 28;

  /// День, когда пора повторить проверку.
  DateTime? get retestDay {
    final l = lastScreening;
    return l == null ? null : DateTime(l.year, l.month, l.day + 28);
  }

  /// Нужна ли свежая копия данных. Считаются тренировки, тесты и отметки боли.
  Backup backupAt(DateTime now) => Backup.of(
    [for (final w in workouts) w.date, for (final t in tests) t.date, for (final p in pains) p.date],
    now,
    copied: copied,
    later: copyLater,
  );

  /// Файл копии сохранён. at: когда сняты данные, а не когда закрылось окно выбора файла.
  void markCopied(DateTime at) {
    copied = at;
    copyLater = null;
    changed();
  }

  /// «Позже»: напоминание молчит две недели.
  void postponeCopy([DateTime? at]) {
    copyLater = at ?? DateTime.now();
    changed();
  }

  void addTest(TestResult r) {
    tests.add(r);
    changed();
  }

  void deleteTest(TestResult r) {
    if (!tests.remove(r)) return;
    changed();
  }

  void restoreTest(TestResult r, int index) {
    if (tests.contains(r)) return;
    tests.insert(index.clamp(0, tests.length), r);
    changed();
  }

  Routine? routineOf(ActiveWorkout a) => routines.where((r) => r.id == a.routine).firstOrNull;

  /// Запоминает место в тренировке. Экраны не перестраиваются: занятие идёт поверх них.
  void keepActive(ActiveWorkout a) {
    // Начали другое занятие: сделанное в прежнем уходит в историю, а не теряется.
    if (active != null && active!.started != a.started) finishActive();
    active = a;
    _save();
  }

  /// Забывает занятие, начатое в started. Чужой черновик не трогает.
  void dropActive(DateTime started) {
    if (active?.started != started) return;
    active = null;
    changed();
  }

  /// Записывает сделанное в прерванной тренировке датой последней отметки.
  List<String> finishActive() {
    final a = active;
    if (a == null) return const [];
    if (a.done.isEmpty) {
      dropActive(a.started);
      return const [];
    }
    final r = routineOf(a);
    return addWorkout(a.workout(a.at, r?.name ?? a.title), routine: r, own: a.own(r), session: a.started);
  }

  /// own: отзывы по строкам своего комплекса в том же порядке, что и w.items.
  /// session: начало занятия, черновик которого исчезает в той же записи на диск.
  List<String> addWorkout(Workout w, {Routine? routine, List<RoutineItem?> own = const [], DateTime? session}) {
    if (session != null && active?.started == session) active = null;
    if (w.kind == 'program') start ??= day(w.date);
    workouts.add(w);
    final notes = <String>[];
    final pl = planner;
    for (final (n, i) in w.items.indexed) {
      final e = c.exercises[i.id];
      if (e == null) continue;
      final src = n < own.length ? own[n] : null;
      String? note;
      if (routine != null && src != null) {
        src.kg = i.kg;
        if (i.feedback == 'pain') {
          note = applyFeedback(e, 'pain', i.kg, progress, swaps, c, pl.allowed, w.date);
        } else if (routine.auto) {
          note = feedbackItem(e, src, i.feedback);
        }
      } else {
        note = applyFeedback(e, i.feedback, i.kg, progress, swaps, c, pl.allowed, w.date);
      }
      if (note != null) notes.add(note);
    }
    changed();
    onWorkout?.call(w, true);
    return notes;
  }

  Routine addRoutine(String name, List<RoutineItem> items) {
    final base = tr(name);
    var n = base, k = 2;
    while (routines.any((r) => r.name == n)) {
      n = '$base ${k++}';
    }
    final r = Routine('${DateTime.now().microsecondsSinceEpoch}', n, items);
    routines.add(r);
    changed();
    return r;
  }

  void removeRoutine(Routine r) {
    if (routines.remove(r)) changed();
  }

  bool routineDone(Routine r) =>
      workouts.any((w) => w.title == r.name && w.items.isNotEmpty && day(w.date) == day(DateTime.now()));

  /// Комплексы, назначенные на сегодняшний день недели и ещё не сделанные.
  List<Routine> get dueToday => [
    for (final r in routines)
      if (r.items.isNotEmpty && r.days.contains(DateTime.now().weekday) && !routineDone(r)) r,
  ];

  /// Что передать системе для напоминаний. Сделанный сегодня комплекс не напоминает о себе.
  List<Map<String, dynamic>> get reminders => remindersAt(DateTime.now());

  /// [reminders] на момент [now]; время вынесено параметром для тестов.
  List<Map<String, dynamic>> remindersAt(DateTime now) {
    final t = now, p = planner;
    final rd = retestDay;
    final a = active;
    final ar = a == null ? null : activeReminderFor(a, now);
    // После любой записанной нагрузки перерыв не нужен, пока не пройдёт интервал.
    final quiet = workouts.isEmpty
        ? 0
        : workouts.map((w) => w.date.millisecondsSinceEpoch).reduce(math.max) + breaks.every * 60000;
    // Daily workout reminder: skipped during red flags, while a draft exists and when no exercises fit.
    final planDone = workouts.any((w) => counts(w) && day(w.date) == day(t));
    final planItems = planRemind && !redFlags && a == null ? p.session(weekAt(t), programCount) : const <PlanItem>[];
    final planSec = planItems.fold(0, (sum, i) => sum + i.seconds);
    return [
      if (breaks.on && breaks.days.isNotEmpty)
        for (final m in breaks.slots)
          {
            'id': '@desk',
            'n': tr('Пора встать'),
            's': tr('Пройдитесь или сделайте три минуты упражнений у стола'),
            't': m,
            'd': breaks.days.toList()..sort(),
            'x': breaks.every,
            if (quiet > t.millisecondsSinceEpoch) 'q': quiet,
          },
      // Today's workout is done: the slot stays for the next days and skips only this date via `done`.
      if (planItems.isNotEmpty)
        {
          'id': '@plan',
          'n': tr('Пора тренироваться'),
          's': tr(
            'Тренировка дня: ${(planSec / 60).round()} мин, '
            '${plural(planItems.length, 'упражнение', 'упражнения', 'упражнений')}',
          ),
          't': planTime,
          'd': const <int>[1, 2, 3, 4, 5, 6, 7],
          if (planDone) 'done': '${t.year}-${t.month}-${t.day}',
        },
      // Re-check reminder repeats daily from the due date until a new short check moves the date.
      if (retest && rd != null)
        {
          'id': '@test',
          'n': tr('Пора проверить мышцы'),
          's': tr('С прошлой проверки прошло четыре недели. План перестроится по новым результатам'),
          't': retestTime,
          'd': const <int>[1, 2, 3, 4, 5, 6, 7],
          'from': '${rd.year}-${rd.month}-${rd.day}',
        },
      for (final r in routines)
        if (r.time != null && r.days.isNotEmpty && r.items.isNotEmpty)
          {
            'id': r.id,
            'n': r.name,
            's': tr(
              'По плану на сегодня: ${(secondsOf(p.plan(r)) / 60).round()} мин, '
              '${plural(r.items.length, 'упражнение', 'упражнения', 'упражнений')}',
            ),
            't': r.time,
            'd': r.days.toList()..sort(),
            if (routineDone(r)) 'done': '${t.year}-${t.month}-${t.day}',
          },
      // An unfinished workout reminds about itself once, while its draft can still be resumed.
      if (a != null && ar != null)
        {
          'id': '@active',
          'n': tr('Незаконченная тренировка'),
          's': tr('Сделано ${a.done.length} из ${a.items.length}. Вернитесь и продолжите занятие'),
          't': ar.at.hour * 60 + ar.at.minute,
          'd': const <int>[],
          'on': '${ar.at.year}-${ar.at.month}-${ar.at.day}',
          // Minutes until the draft stops being resumable: a late alarm is ignored on the device.
          'x': (ar.until.difference(ar.at).inSeconds / 60).ceil(),
        },
    ];
  }

  void deleteWorkout(Workout w) {
    if (!workouts.remove(w)) return;
    changed();
    onWorkout?.call(w, false);
  }

  /// Возвращает удалённую запись на прежнее место.
  void restoreWorkout(Workout w, int index) {
    if (workouts.contains(w)) return;
    workouts.insert(index.clamp(0, workouts.length), w);
    changed();
    onWorkout?.call(w, true);
  }

  /// План на день вперёд, если до него приложение не откроют: тренировок и отметок боли не прибавится,
  /// поэтому меняются только неделя программы и давность боли.
  Map<String, String> _widgetDay(DateTime d) {
    final items = Planner(
      c,
      profile,
      state,
      progress,
      swaps,
      focus,
      pinned,
      pain: {for (final e in painNow(pains, d).entries) e.key: e.value.state},
    ).session(weekAt(d), programCount);
    return {
      'day': '${d.year}-${d.month}-${d.day}',
      'title': tr('Тренировка дня'),
      'text': tr(
        items.isEmpty
            ? 'Откройте, чтобы настроить план'
            : '${(secondsOf(items) / 60).round()} мин, ${plural(items.length, 'упражнение', 'упражнения', 'упражнений')}',
      ),
      'sub': items.take(3).map((i) => i.ex.name).join(', '),
    };
  }

  /// Тексты для виджета на рабочем столе: сегодня и неделя вперёд.
  /// Дальше недели без открытия приложения виджет покажет приглашение.
  Map<String, dynamic> get homeWidget {
    final t = DateTime.now();
    final items = onboarded ? todaySession : const <PlanItem>[];
    final plan = items.isNotEmpty && !doneToday;
    return {
      'days': [
        if (onboarded)
          for (var i = 1; i <= 7; i++) _widgetDay(DateTime(t.year, t.month, t.day + i, 12)),
      ],
      'day': '${t.year}-${t.month}-${t.day}',
      'title': tr(doneToday ? 'Сегодня сделано' : 'Тренировка дня'),
      'text': tr(
        !onboarded
            ? 'Откройте, чтобы начать'
            : doneToday
            ? 'Мышцам нужен день отдыха, а ходьба подойдёт'
            : items.isEmpty
            ? 'Откройте, чтобы настроить план'
            : '${(secondsOf(items) / 60).round()} мин, ${plural(items.length, 'упражнение', 'упражнения', 'упражнений')}',
      ),
      'sub': plan ? items.take(3).map((i) => i.ex.name).join(', ') : '',
      'rest': tr('Перерыв 3 мин'),
      'staleTitle': tr('Тренировка дня'),
      'stale': tr('Откройте, чтобы увидеть план на сегодня'),
    };
  }

  /// Включает или выключает упражнение в программе на каждый день.
  void setPinned(String id, bool on) {
    if (on == pinned.contains(id)) return;
    if (on) {
      pinned.add(id);
    } else {
      pinned.remove(id);
    }
    changed();
  }

  void togglePin(String id) => setPinned(id, !pinned.contains(id));

  void toggleFocus(List<String> ms) {
    if (ms.every(focus.contains)) {
      focus.removeWhere(ms.contains);
    } else {
      focus = {...focus, ...ms}.toList();
    }
    changed();
  }

  /// Возвращает прежний список акцентов плана после отмены.
  void restoreFocus(List<String> previous) {
    focus = [...previous];
    changed();
  }

  /// Текстовый отчёт для врача или тренера.
  String report() {
    final b = StringBuffer(tr('${nameOf(name)}: домашние тесты мышц\n'))
      ..writeln(tr('${tr(profile.male ? 'Мужчина' : 'Женщина')}, ${profile.age} лет, ${fmt(profile.weight)} кг'))
      ..writeln(tr('Это скрининг силы и выносливости, а не диагноз.\n'));
    final l = latest.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    for (final r in l) {
      final t = c.tests[r.test]!;
      String v(double? x) => tr(
        x == null
            ? 'нет'
            : t.metric == 'scale'
            ? '${x.round()} из 3'
            : '${fmt(x)} ${t.unit}',
      );
      final res = t.sides == 2 ? tr('лево ${v(r.l)}, право ${v(r.r)}') : v(r.l);
      b.writeln(
        '${ruDate(r.date)} ${t.name} (${c.mName(t.muscles.first).toLowerCase()}): $res'
        '${r.pain ? tr(', БОЛЬ') : ''}${isAsymmetric(t, r) ? tr(', разница сторон') : ''}',
      );
    }
    final painful = workouts.expand((w) => w.items.where((i) => i.feedback == 'pain').map((i) => (w.date, i.id)));
    if (pains.any((p) => p.level > 0)) {
      b.writeln(tr('\nДневник боли, 0–10:'));
      for (final z in painZones) {
        final l = pains.where((p) => p.zone == z).toList()..sort((a, b) => a.date.compareTo(b.date));
        if (l.every((p) => p.level == 0)) continue;
        final t = l.length > 12 ? l.sublist(l.length - 12) : l;
        b.writeln('${tr(cautionNames[z]!)}: ${t.map((p) => '${ruDate(p.date)} — ${p.level}').join('; ')}');
      }
    }
    if (painful.isNotEmpty) {
      b.writeln(tr('\nБоль во время упражнений:'));
      for (final (d, id) in painful.toList().reversed.take(20)) {
        b.writeln('${ruDate(d)} ${c.exercises[id]?.name ?? id}');
      }
    }
    b.writeln(
      tr(
        '\nТренировок всего: ${workouts.length}, за последние 28 дней: '
        '${workouts.where((w) => DateTime.now().difference(w.date).inDays < 28).length}',
      ),
    );
    return b.toString();
  }
}
