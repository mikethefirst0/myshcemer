import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../logic/models.dart';
import '../logic/planner.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import 'exercise.dart';
import 'today.dart';

enum _S { work, rest, rate, done }

class Player extends StatefulWidget {
  final List<PlanItem> items;
  final String title, kind;
  const Player({super.key, required this.items, required this.title, required this.kind});
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  _S _s = _S.work;
  int _i = 0, _set = 1, _side = 0;
  final _tick = Ticking();
  DateTime? _end;
  int _left = 0;
  bool _lead = false;
  double _kg = 0, _kcal = 0;
  int _secs = 0;
  final _started = DateTime.now();
  final _done = <DoneExercise>[];
  List<String> _notes = [];
  Workout? _saved;

  PlanItem get it => widget.items[_i];
  bool get timed => it.ex.dose.sec;

  @override
  void initState() {
    super.initState();
    _kg = it.kg;
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    _tick.stop();
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  void _count(int s, VoidCallback done) {
    _tick.stop();
    _end = DateTime.now().add(Duration(seconds: s));
    _left = s;
    _tick.start(() {
      final l = (_end!.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      if (l <= 0) {
        _tick.stop();
        _end = null;
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
        done();
      } else if (l != _left) {
        setState(() => _left = l);
      }
    });
    setState(() {});
  }

  void _startWork() {
    _lead = true;
    _count(5, () {
      _lead = false;
      _count(it.target, _finishSet);
    });
  }

  void _cancelTimer() => setState(() {
        _tick.stop();
        _end = null;
        _lead = false;
      });

  void _finishSet() {
    _cancelTimer();
    setState(() {
      if (it.sides == 2 && _side == 0) {
        _side = 1;
        return;
      }
      _side = 0;
      if (_set >= it.sets) {
        _s = _S.rate;
      } else {
        _s = _S.rest;
        _count(it.rest, _afterRest);
      }
    });
  }

  void _afterRest() {
    _cancelTimer();
    setState(() {
      _set++;
      _s = _S.work;
    });
  }

  void _rate(String f) {
    _done.add(DoneExercise(it.ex.id, it.sets, it.target, f, _kg));
    _kcal += it.kcal(Store.I.profile.weight);
    _secs += it.seconds;
    _advance();
  }

  void _advance() {
    _cancelTimer();
    if (_i + 1 >= widget.items.length) {
      _finish();
      return;
    }
    setState(() {
      _i++;
      _set = 1;
      _side = 0;
      _kg = it.kg;
      _s = _S.work;
    });
  }

  void _finish() {
    _tick.stop();
    if (_done.isEmpty) {
      Navigator.pop(context);
      return;
    }
    // Реальное время, но без забытого на паузе телефона.
    final real = DateTime.now().difference(_started).inSeconds;
    final secs = math.max(30, math.min(real, (_secs * 1.6).round()));
    // Меньше половины программы не считаем полной тренировкой.
    final kind = widget.kind == 'program' && _done.length * 2 < widget.items.length ? 'quick' : widget.kind;
    final w = Workout(DateTime.now(), widget.title, kind, secs, _kcal, _done);
    _notes = Store.I.addWorkout(w);
    setState(() {
      _saved = w;
      _s = _S.done;
    });
  }

  Future<void> _exit() async {
    if (_s == _S.done || (_done.isEmpty && _i == 0 && _set == 1 && _side == 0 && _s == _S.work)) {
      Navigator.pop(context);
      return;
    }
    final ok = await confirm(
        context,
        'Закончить сейчас?',
        _done.isEmpty ? 'Ни одно упражнение не завершено, запись не сохранится.' : 'Сохраним то, что вы уже сделали.',
        'Закончить');
    if (ok && mounted) _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (p, _) {
          if (!p) _exit();
        },
        child: Scaffold(
          appBar: _s == _S.done
              ? AppBar(automaticallyImplyLeading: false, title: const Text('Итог'))
              : AppBar(
                  leading: IconButton(tooltip: 'Закончить', onPressed: _exit, icon: const Icon(Icons.close)),
                  title: Text('${_i + 1} из ${widget.items.length}'),
                  actions: [if (_s != _S.rate) TextButton(onPressed: _advance, child: const Text('Пропустить'))],
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(4),
                    child: LinearProgressIndicator(value: _i / widget.items.length, minHeight: 4),
                  ),
                ),
          body: switch (_s) { _S.work => _work(), _S.rest => _rest(), _S.rate => _rateView(), _S.done => _doneView() },
        ),
      );

  TextStyle? get _big =>
      context.tt.headlineMedium?.copyWith(fontSize: 44, fontFeatures: const [FontFeature.tabularFigures()]);

  Widget _work() {
    final h = MediaQuery.sizeOf(context).height;
    final d = it.ex.dose;
    final running = _end != null;
    return Column(children: [
      Expanded(
        child: PageBody(key: ValueKey('$_i'), children: [
          AnimView(it.ex.anim, label: it.ex.name, height: (h * .38).clamp(180, 420)),
          const SizedBox(height: 14),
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
            child: TextButton(onPressed: () => go(context, ExerciseScreen(it.ex.id)), child: const Text('Подробнее')),
          ),
        ]),
      ),
      _bar(Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Подход $_set из ${it.sets}', style: context.tt.titleSmall),
              if (it.sides == 2)
                Text(_side == 0 ? 'Левая сторона' : 'Правая сторона',
                    style: context.tt.bodyMedium?.copyWith(color: context.cs.secondary, fontWeight: FontWeight.w600)),
              if (_lead) Text('Приготовьтесь', style: context.tt.bodySmall),
              if (!timed && d.hold > 0) Text('Каждый раз держите ${d.hold} с', style: context.tt.bodySmall),
            ]),
          ),
          Text(timed ? _clock(running ? _left : it.target) : '${it.target}', style: _big),
          if (!timed)
            Padding(padding: const EdgeInsets.only(left: 6, top: 14), child: Text('раз', style: context.tt.bodyMedium)),
        ]),
        const SizedBox(height: 10),
        if (timed && !running)
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                  onPressed: _startWork, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Таймер')),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: _finishSet, child: const Text('Готово')),
          ])
        else if (timed)
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _cancelTimer, child: const Text('Сбросить'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _finishSet, child: const Text('Готово'))),
          ])
        else
          SizedBox(
              width: double.infinity, child: FilledButton(onPressed: _finishSet, child: const Text('Подход сделан'))),
      ])),
    ]);
  }

  String _clock(int s) => s >= 60 ? '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}' : '$s с';

  Widget _bar(Widget w) => Container(
        width: double.infinity,
        decoration: BoxDecoration(
            color: context.cs.surfaceContainerLowest,
            border: Border(top: BorderSide(color: context.cs.outlineVariant))),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 14), child: w)),
          ),
        ),
      );

  Widget _rest() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Text('Отдых', style: context.tt.titleLarge),
            const SizedBox(height: 8),
            Text(_clock(_left), style: _big?.copyWith(fontSize: 72)),
            const SizedBox(height: 8),
            Text('Дальше подход ${_set + 1} из ${it.sets}', style: context.tt.bodyMedium),
            const SizedBox(height: 24),
            AnimThumb(it.ex.anim, size: 160),
            const SizedBox(height: 24),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              OutlinedButton(onPressed: () => _count(_left + 15, _afterRest), child: const Text('+15 с')),
              FilledButton(onPressed: _afterRest, child: const Text('Продолжить')),
            ]),
          ]),
        ),
      );

  Widget _rateView() {
    final next = _i + 1 < widget.items.length ? widget.items[_i + 1] : null;
    return PageBody(max: 560, children: [
      const SizedBox(height: 12),
      Text('Как прошло?', style: context.tt.headlineMedium),
      const SizedBox(height: 4),
      Text(it.ex.name, style: context.tt.bodyMedium),
      const SizedBox(height: 16),
      if (it.ex.eq == 'db')
        AppCard(
          child: Row(children: [
            Expanded(child: Text('Вес гантели: ${fmt(_kg)} кг', style: context.tt.titleSmall)),
            IconButton.outlined(
                tooltip: 'Меньше',
                onPressed: _kg > 0 ? () => setState(() => _kg -= .5) : null,
                icon: const Icon(Icons.remove)),
            const SizedBox(width: 6),
            IconButton.outlined(
                tooltip: 'Больше', onPressed: () => setState(() => _kg += .5), icon: const Icon(Icons.add)),
          ]),
        ),
      for (final (f, t, s, i) in const [
        ('easy', 'Легко', 'Мог бы сделать ещё 4 повтора и больше', Icons.trending_up),
        ('ok', 'Нормально', 'В запасе было 2–3 повтора', Icons.check),
        ('hard', 'Тяжело', 'Техника начала ломаться', Icons.trending_down),
        ('pain', 'Было больно', 'Упражнение уйдёт из плана на 2 недели', Icons.warning_amber_rounded),
      ])
        AppCard(
          onTap: () => _rate(f),
          child: Row(children: [
            Icon(i, color: f == 'pain' ? context.cs.secondary : context.cs.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: context.tt.titleMedium),
                Text(s, style: context.tt.bodySmall),
              ]),
            ),
          ]),
        ),
      if (next != null) ...[const SizedBox(height: 4), Text('Дальше: ${next.ex.name}', style: context.tt.bodySmall)],
    ]);
  }

  Widget _doneView() {
    final w = _saved!;
    return PageBody(max: 560, children: [
      const SizedBox(height: 12),
      Text('Тренировка записана', style: context.tt.headlineMedium),
      const SizedBox(height: 14),
      AppCard(
        child: Wrap(spacing: 22, runSpacing: 10, children: [
          Meta(Icons.fitness_center, plural(_done.length, 'упражнение', 'упражнения', 'упражнений')),
          Meta(Icons.schedule, '${math.max(1, (w.seconds / 60).round())} мин'),
          Meta(Icons.local_fire_department_outlined, kcalRange(w.kcal)),
        ]),
      ),
      if (_done.any((d) => d.feedback == 'pain'))
        const Warn([
          'Если боль не прошла за сутки, усилилась или появились отёк и онемение, остановите программу и покажитесь врачу.'
        ]),
      if (_notes.isNotEmpty) ...[
        const H('Что изменится'),
        for (final n in _notes) Bullet(n, icon: Icons.sync_alt),
      ],
      const SizedBox(height: 10),
      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
    ]);
  }
}
