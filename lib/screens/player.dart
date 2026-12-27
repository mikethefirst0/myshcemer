import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../ui.dart';

import 'package:wakelock_plus/wakelock_plus.dart';

import '../host.dart';
import '../palette.dart';
import '../data/content.dart';
import '../logic/active.dart';
import '../logic/models.dart';
import '../logic/pain.dart';
import '../logic/planner.dart';
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../theme.dart';
import '../widgets/anim_view.dart';
import '../widgets/body_map.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'exercise.dart';
import 'pain.dart';
import 'today.dart';

enum _S { work, rest, rate, done }

class Player extends StatefulWidget {
  final List<PlanItem> items;
  final String title, kind;

  /// Свой комплекс, дозы которого меняются по отзывам.
  final Routine? routine;

  /// Прерванное занятие, которое нужно продолжить.
  final ActiveWorkout? from;
  const Player({super.key, required this.items, required this.title, required this.kind, this.routine, this.from});

  factory Player.resume(ActiveWorkout a) {
    final r = Store.I.routineOf(a);
    return Player(items: a.plan(Store.I.c, r), title: r?.name ?? a.title, kind: a.kind, routine: r, from: a);
  }

  /// Часы таймера. Тесты подставляют свои.
  static DateTime Function() now = DateTime.now;
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  _S _s = _S.work;
  int _i = 0, _set = 1, _side = 0;
  final _tick = Ticking();
  DateTime? _end;
  int _left = 0, _total = 1;
  bool _lead = false;

  /// Упражнения занятия: после отметки боли оставшиеся на эту зону убираются или облегчаются.
  late List<PlanItem> _items;
  final List<String> _painNotices = [];

  /// Снимок занятия до пересчёта по боли: его возвращает «Вернуть» в снекбаре дневника.
  _PainUndo? _painUndo;

  /// Таймер запущен человеком: дальше стороны, отдых и подходы этого упражнения идут сами.
  bool _auto = false;
  bool _voiceBusy = false;
  bool _rating = false;
  double _kg = 0, _kcal = 0;
  int _secs = 0;

  /// Начало занятия и начало текущего показа экрана. После продолжения они разные.
  late final DateTime _started;
  final _shown = DateTime.now();
  final _done = <DoneExercise>[];

  /// Номера упражнений из _items в порядке _done.
  final _rows = <int>[];
  List<String> _notes = [];
  Workout? _saved;

  PlanItem get it => _items[_i];
  bool get timed => it.ex.dose.sec;
  bool get _hands => _auto && timed && Store.I.chain;
  bool get _dirty => _end != null || _side == 1 || _set > 1 || _s == _S.rest;
  String get _sideName => _side == 0 ? 'Левая сторона' : 'Правая сторона';

  void _say(String s) {
    if (Store.I.voice) Host.say(s);
  }

  void _announce() {
    final d = it.ex.dose;
    _say(
      '${it.ex.name}. ${plural(it.sets, 'подход', 'подхода', 'подходов')}, '
      '${timed ? plural(it.target, 'секунда', 'секунды', 'секунд') : plural(it.target, 'раз', 'раза', 'раз')}'
      '${!timed && d.hold > 0 ? ', держать ${plural(d.hold, 'секунду', 'секунды', 'секунд')}' : ''}'
      '${it.sides == 2 ? ' на каждую сторону' : ''}',
    );
  }

  Future<void> _toggleVoice() async {
    if (_voiceBusy) return;
    final s = Store.I;
    if (s.voice) {
      s.voice = false;
      Host.hush();
      s.changed();
      if (mounted) setState(() {});
      return;
    }
    setState(() => _voiceBusy = true);
    try {
      final ok = await Host.voice();
      if (!mounted) return;
      if (!ok) {
        toast(context, noVoice);
        return;
      }
      s.voice = true;
      _announce();
      s.changed();
    } finally {
      if (mounted) setState(() => _voiceBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _items = [...widget.items];
    final a = widget.from;
    _started = a?.started ?? _shown;
    if (a == null) {
      _kg = it.kg;
    } else {
      _i = a.index;
      _set = a.set;
      _side = a.side;
      _kg = a.kg;
      _kcal = a.kcal;
      _secs = a.seconds;
      _done.addAll(a.done);
      _rows.addAll(a.rows);
      if (a.rate) _s = _S.rate;
    }
    if (_s == _S.work) _announce();
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    _tick.stop();
    Host.hush();
    WakelockPlus.disable().catchError((_) {});
    // Плеер могли закрыть переходом из виджета: экраны под ним ещё не знают о черновике.
    if (Store.I.active?.started == _started) scheduleMicrotask(Store.I.changed);
    super.dispose();
  }

  /// Место в занятии. Отдых не восстанавливаем: к возвращению он уже прошёл.
  ActiveWorkout _snapshot() {
    final now = DateTime.now();
    return ActiveWorkout(
      started: _started,
      at: now,
      title: widget.title,
      kind: widget.kind,
      routine: widget.routine?.id,
      items: ActiveWorkout.itemsOf(_items, widget.routine),
      index: _i,
      set: _s == _S.rest ? _set + 1 : _set,
      side: _side,
      rate: _s == _S.rate,
      kg: _kg,
      done: [..._done],
      rows: [..._rows],
      elapsed: (widget.from?.elapsed ?? 0) + now.difference(_shown).inSeconds,
      seconds: _secs,
      kcal: _kcal,
    );
  }

  void _keep() {
    final a = _snapshot();
    a.blank ? Store.I.dropActive(_started) : Store.I.keepActive(a);
  }

  void _setKg(double v) {
    setState(() => _kg = v);
    _keep();
  }

  void _count(int s, VoidCallback done, [int? total]) {
    _tick.stop();
    _end = Player.now().add(Duration(seconds: s));
    _left = s;
    _total = total ?? s;
    _tick.start(() {
      final l = (_end!.difference(Player.now()).inMilliseconds / 1000).ceil();
      if (l <= 0) {
        _tick.stop();
        _end = null;
        HapticFeedback.heavyImpact();
        if (!Store.I.beeps) {
        } else if (Host.android) {
          Host.beep(true);
        } else {
          SystemSound.play(SystemSoundType.alert);
        }
        done();
      } else if (l != _left) {
        if (Store.I.beeps && l <= 3) Host.beep();
        if (_s == _S.work && !_lead && _total >= 30 && l == _total ~/ 2) _say('Половина');
        setState(() => _left = l);
      }
    });
    setState(() {});
  }

  void _startWork() {
    _auto = true;
    _begin();
  }

  /// Отсчёт перед подходом. На смену стороны времени больше: нужно перелечь или развернуться.
  void _begin() {
    _lead = true;
    _say([if (_side == 0 && _set > 1) 'Подход $_set', if (it.sides == 2) _sideName, 'Приготовьтесь'].join('. '));
    _count(_side == 1 ? 8 : 5, () {
      _lead = false;
      _count(it.target, _finishSet);
    });
  }

  void _cancelTimer() => setState(() {
    _tick.stop();
    _end = null;
    _lead = false;
  });

  void _reset() {
    _auto = false;
    Host.hush();
    _cancelTimer();
  }

  void _finishSet() {
    HapticFeedback.mediumImpact();
    _cancelTimer();
    var more = false;
    setState(() {
      if (it.sides == 2 && _side == 0) {
        _side = 1;
        more = true;
        return;
      }
      _side = 0;
      if (_set >= it.sets) {
        _s = _S.rate;
        _say('Упражнение сделано');
      } else if (it.rest <= 0) {
        _set++;
        more = true;
      } else {
        _s = _S.rest;
        _say('Отдых, ${plural(it.rest, 'секунда', 'секунды', 'секунд')}');
        _count(it.rest, _afterRest);
      }
    });
    _keep();
    if (more) _next();
  }

  void _afterRest() {
    _cancelTimer();
    setState(() {
      _set++;
      _s = _S.work;
    });
    _next();
  }

  /// Следующий отрезок того же упражнения. Если таймер уже запускали, он стартует сам.
  void _next() {
    if (_hands) return _begin();
    _say([if (_side == 0) 'Подход $_set', if (it.sides == 2) _sideName].join('. '));
  }

  /// Пересчитывает оставшиеся упражнения после отметки боли в дневнике.
  /// Сильная боль убирает упражнения на эту зону, умеренная оставляет на подход меньше.
  void _applyPain() {
    _painUndo = null;
    final before = [..._items];
    final dose = [for (final i in before) (i, i.sets, i.target, i.eased)];
    final notices = [..._painNotices];
    final keep = _items.sublist(0, _i + 1);
    var dropped = 0, eased = 0;
    for (var i = _i + 1; i < _items.length; i++) {
      final item = _items[i];
      final hit = activePainFor(item.ex, Store.I.pain);
      if (hit?.state == PainState.stop) {
        dropped++;
        continue;
      }
      if (hit?.state == PainState.reduce && item.eased == null) {
        item.eased = hit!.zone;
        item.sets = math.max(1, item.sets - 1);
        item.target = math.min(item.target, item.ex.dose.lo);
        eased++;
      }
      keep.add(item);
    }
    if (dropped == 0 && eased == 0) return;
    _items = keep;
    if (dropped > 0) {
      const note = 'Из-за боли упражнения на эту зону убраны из тренировки';
      if (!_painNotices.contains(note)) _painNotices.add(note);
    }
    if (eased > 0) {
      const note = 'Из-за боли оставшиеся упражнения на эту зону полегче: на подход меньше';
      if (!_painNotices.contains(note)) _painNotices.add(note);
    }
    _painUndo = _PainUndo(before, dose, notices, _i + 1);
  }

  /// «Вернуть» в снекбаре дневника боли: записи журнала отменены, занятие возвращается к прежнему плану.
  void _undoPain() {
    final u = _painUndo;
    if (u == null || !mounted || _s == _S.done) return;
    _painUndo = null;
    final current = _items[_i];
    final rows = <int>[];
    for (final n in _rows) {
      final at = u.items.indexWhere((x) => identical(x, _items[n]));
      if (at < 0) return;
      rows.add(at);
    }
    // Если следующее упражнение ещё не начато, возвращаемся к первому из восстановленных.
    final fresh = _s == _S.work && !_dirty;
    final at = fresh ? u.next : u.items.indexWhere((x) => identical(x, current));
    if (at < 0 || at >= u.items.length) return;
    setState(() {
      for (final (item, sets, target, eased) in u.dose) {
        // Начатое упражнение не пересчитываем задним числом: выполненное уже записано.
        if (!fresh && identical(item, current)) continue;
        item.sets = sets;
        item.target = target;
        item.eased = eased;
      }
      _rows
        ..clear()
        ..addAll(rows);
      _items = [...u.items];
      _i = at;
      _painNotices
        ..clear()
        ..addAll(u.notices);
      if (fresh) {
        _set = 1;
        _side = 0;
        _kg = _items[_i].kg;
      }
    });
    _keep();
  }

  Future<void> _rate(String f) async {
    if (_rating) return;
    final row = _i;
    final item = it;
    final ex = item.ex, sets = item.sets, target = item.target;
    final kg = _kg;
    final kcal = item.kcal(Store.I.profile.weight);
    final secs = item.seconds;
    tick();
    if (f == 'pain') {
      setState(() => _rating = true);
      try {
        await showPainSheet(context, zone: painZoneForExercise(ex), about: ex.name, initialLevel: 4, onUndo: _undoPain);
      } catch (_) {
        // The pain feedback is still recorded if the check-in cannot be opened.
      } finally {
        if (mounted) setState(() => _rating = false);
      }
      if (!mounted) return;
      _applyPain();
      if (!mounted) return;
    }
    _rows.add(row);
    _done.add(DoneExercise(ex.id, sets, target, f, kg));
    _kcal += kcal;
    _secs += secs;
    _advance();
  }

  void _advance() {
    _cancelTimer();
    if (_i + 1 >= _items.length) {
      _finish();
      return;
    }
    setState(() {
      _i++;
      _set = 1;
      _side = 0;
      _kg = it.kg;
      _s = _S.work;
      _auto = false;
    });
    _keep();
    _announce();
  }

  Future<void> _skip() async {
    if (!_dirty) {
      _advance();
      return;
    }
    final ok = await confirm(
      context,
      'Пропустить упражнение?',
      'Упражнение не попадёт в запись. Уже выполненные упражнения останутся.',
      'Пропустить',
      danger: true,
    );
    if (ok && mounted) _advance();
  }

  void _finish() {
    _tick.stop();
    Host.hush();
    if (_done.isEmpty) {
      Store.I.dropActive(_started);
      Navigator.pop(context);
      return;
    }
    final a = _snapshot();
    final w = a.workout(a.at, widget.title);
    final notes = Store.I.addWorkout(
      w,
      routine: widget.routine,
      own: [for (final n in _rows) _items[n].src],
      session: _started,
    );
    _notes = [..._painNotices, ...notes];
    setState(() {
      _saved = w;
      _s = _S.done;
    });
  }

  Future<void> _exit() async {
    if (_s == _S.done || (_done.isEmpty && _s == _S.work && !_dirty)) {
      Navigator.pop(context);
      return;
    }
    final ok = await confirm(
      context,
      'Закончить сейчас?',
      _done.isEmpty ? 'Ни одно упражнение не завершено, запись не сохранится.' : 'Сохраним то, что вы уже сделали.',
      'Закончить',
    );
    if (ok && mounted) _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (p, _) {
      if (!p) _exit();
    },
    child: Scaffold(
      backgroundColor: _s == _S.rest ? Stage.bg : null,
      appBar: _s == _S.done
          ? stageBar(title: 'Итог')
          : stageBar(
              leading: IconButton(tooltip: tr('Закончить'), onPressed: _exit, icon: const Icon(Icons.close)),
              title: '${_i + 1} из ${_items.length}',
              actions: [
                if (Host.android)
                  IconButton(
                    tooltip: tr(Store.I.voice ? 'Выключить голос' : 'Включить голос'),
                    onPressed: _voiceBusy ? null : _toggleVoice,
                    icon: _voiceBusy
                        ? const PendingSpinner()
                        : Icon(Store.I.voice ? Icons.volume_up_outlined : Icons.volume_off_outlined),
                  ),
                if (_s != _S.rate) TextButton(onPressed: _skip, child: const Text('Пропустить')),
              ],
              bottom: Segments(_items.length, _i),
            ),
      body: Column(
        children: [
          if (_s != _S.done && _painNotices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Narrow(max: 560, child: Warn(_painNotices)),
            ),
          Expanded(
            child: FadeThrough(
              child: KeyedSubtree(
                key: ValueKey('$_i ${_s.name}'),
                child: switch (_s) {
                  _S.work => _work(),
                  _S.rest => _rest(),
                  _S.rate => _rateView(),
                  _S.done => _doneView(),
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );

  TextStyle? get _big =>
      context.tt.headlineMedium?.copyWith(fontSize: 44, fontFeatures: const [FontFeature.tabularFigures()]);

  Widget _work() {
    final h = MediaQuery.sizeOf(context).height;
    final d = it.ex.dose;
    final running = _end != null;
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: ValueKey('$_i'),
            padding: EdgeInsets.zero,
            children: [
              StageTop(AnimView(it.ex.anim, label: it.ex.name, height: (h * .4).clamp(180, 440))),
              for (final w in <Widget>[
                Text(it.ex.name, style: context.tt.headlineMedium),
                const SizedBox(height: 4),
                Text([it.doseText, if (it.why.isNotEmpty) it.why].join('. '), style: context.tt.bodySmall),
                const SizedBox(height: 14),
                for (var i = 0; i < it.ex.steps.length; i++) StepRow(i + 1, it.ex.steps[i]),
                Text('Ошибки', style: context.tt.titleSmall),
                const SizedBox(height: 8),
                for (final e in it.ex.errors) Bullet(e[0].toUpperCase() + e.substring(1), icon: Icons.close_rounded),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => go(context, ExerciseScreen(it.ex.id)),
                    child: const Text('Подробнее'),
                  ),
                ),
                const SizedBox(height: 16),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Narrow(child: w),
                ),
            ],
          ),
        ),
        BottomPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Подход $_set из ${it.sets}', style: context.tt.titleMedium),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (var i = 1; i <= it.sets; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: i == _set ? 22 : 9,
                                height: 9,
                                margin: const EdgeInsets.only(right: 5),
                                decoration: BoxDecoration(
                                  color: i < _set
                                      ? context.cs.primary
                                      : i == _set
                                      ? context.cs.secondary
                                      : context.cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (it.sides == 2)
                          Text(
                            _side == 0 ? 'Левая сторона' : 'Правая сторона',
                            style: context.tt.bodyMedium?.copyWith(
                              color: context.cs.secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (_lead) Text('Приготовьтесь', style: context.tt.bodySmall),
                        if (!timed && d.hold > 0) Text('Каждый раз держите ${d.hold} с', style: context.tt.bodySmall),
                      ],
                    ),
                  ),
                  if (timed)
                    Ring(
                      value: running ? _left / _total : 1,
                      size: 104,
                      wavy: running,
                      live: running,
                      step: const Duration(seconds: 1),
                      color: _lead
                          ? statusColor(context, Status.below)
                          : running
                          ? context.cs.secondary
                          : context.cs.surfaceContainerHighest,
                      child: Text(_clock(running ? _left : it.target), style: _big?.copyWith(fontSize: 30)),
                    )
                  else
                    Column(
                      children: [
                        Text('${it.target}', style: _big?.copyWith(height: 1)),
                        Text(plural(it.target, 'раз', 'раза', 'раз').split(' ').last, style: context.tt.bodyMedium),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (timed && !running)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _startWork,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Таймер'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(onPressed: _finishSet, child: const Text('Готово')),
                  ],
                )
              else if (timed)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: _reset, child: const Text('Сбросить')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(onPressed: _finishSet, child: const Text('Готово')),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: _finishSet, child: const Text('Подход сделан')),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _clock(int s) => s >= 60 ? '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}' : '$s с';

  Widget _rest() => Theme(
    data: stageTheme,
    child: Builder(
      builder: (context) => SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Ring(
                  value: _left / _total,
                  size: 232,
                  stroke: 12,
                  wavy: true,
                  live: true,
                  step: const Duration(seconds: 1),
                  color: Stage.band,
                  child: Column(
                    children: [
                      Text('Отдых', style: context.tt.titleMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                      Text(
                        _clock(_left),
                        style: context.tt.headlineMedium?.copyWith(
                          fontSize: 60,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AnimView(it.ex.anim, label: it.ex.name, height: 190, controls: false),
                Text(it.ex.name, textAlign: TextAlign.center, style: context.tt.titleMedium),
                const SizedBox(height: 2),
                Text('Дальше подход ${math.min(_set + 1, it.sets)} из ${it.sets}', style: context.tt.bodySmall),
                const SizedBox(height: 24),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Row(
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(84, 54)),
                        onPressed: () => _count(_left + 15, _afterRest, _total + 15),
                        child: const Text('+15 с'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(onPressed: _afterRest, child: const Text('Продолжить')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _rateView() {
    final next = _i + 1 < _items.length ? _items[_i + 1] : null;
    return PageBody(
      max: 560,
      children: [
        const SizedBox(height: 12),
        Text('Как прошло?', style: context.tt.headlineMedium),
        const SizedBox(height: 4),
        Text(it.ex.name, style: context.tt.bodyMedium),
        const SizedBox(height: 16),
        if (it.ex.eq == 'db')
          AppCard(
            child: Row(
              children: [
                Expanded(child: Text('Вес гантели: ${fmt(_kg)} кг', style: context.tt.titleSmall)),
                IconButton.outlined(
                  tooltip: tr('Меньше'),
                  onPressed: _kg > 0 ? () => _setKg(_kg - .5) : null,
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: tr('Больше'),
                  onPressed: () => _setKg(_kg + .5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
        for (final (f, t, s, i, c) in const [
          ('easy', 'Легко', 'Мог бы сделать ещё 4 повтора и больше', Icons.keyboard_double_arrow_up, Status.strong),
          ('ok', 'Нормально', 'В запасе было 2–3 повтора', Icons.check_rounded, Status.ok),
          ('hard', 'Тяжело', 'Техника начала ломаться', Icons.fitness_center, Status.below),
          ('pain', 'Было больно', 'Упражнение встанет на паузу на 2 недели', Icons.bolt, Status.pain),
        ])
          AppCard(
            onTap: _rating ? null : () => _rate(f),
            child: Row(
              children: [
                IconBox(i, color: statusColor(context, c)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t, style: context.tt.titleMedium),
                      Text(s, style: context.tt.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (next != null) ...[const SizedBox(height: 4), Text('Дальше: ${next.ex.name}', style: context.tt.bodySmall)],
      ],
    );
  }

  Widget _doneView() {
    final w = _saved!;
    final ex = [for (final d in _done) Content.I.exercises[d.id]].nonNulls;
    final main = {for (final e in ex) ...e.primary}, extra = {for (final e in ex) ...e.secondary};
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        StageTop(
          Builder(
            builder: (context) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              child: Column(
                children: [
                  Text('Тренировка записана', textAlign: TextAlign.center, style: context.tt.headlineMedium),
                  const SizedBox(height: 16),
                  BodyMap(height: 300, colorOf: BodyMap.load(context, main, extra)),
                  const SizedBox(height: 8),
                  Text(
                    'Ярким выделены мышцы, которые работали больше всего',
                    textAlign: TextAlign.center,
                    style: context.tt.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
        for (final x in <Widget>[
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Stat(
                    '${_done.length}',
                    plural(_done.length, 'упражнение', 'упражнения', 'упражнений').split(' ').last,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(flex: 3, child: Stat('${math.max(1, (w.seconds / 60).round())}', 'мин')),
                const SizedBox(width: 14),
                Expanded(flex: 4, child: Stat(kcalRange(w.kcal).replaceAll(' ккал', ''), 'ккал')),
              ],
            ),
          ),
          if (_done.any((d) => d.feedback == 'pain'))
            const Warn([
              'Если боль не прошла за сутки, усилилась или появились отёк и онемение, остановите программу и покажитесь врачу.',
            ]),
          if (_notes.isNotEmpty) ...[const H('Что изменится'), for (final n in _notes) Bullet(n, icon: Icons.sync_alt)],
          const SizedBox(height: 10),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
          const SizedBox(height: 28),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Narrow(max: 560, child: x),
          ),
      ],
    );
  }
}

/// Состояние занятия до пересчёта по отметке боли.
class _PainUndo {
  final List<PlanItem> items;
  final List<(PlanItem, int, int, String?)> dose;
  final List<String> notices;

  /// Номер упражнения сразу после того, где отметили боль.
  final int next;
  const _PainUndo(this.items, this.dose, this.notices, this.next);
}
