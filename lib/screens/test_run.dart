import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../ui.dart';

import '../data/content.dart';
import '../logic/dynamics.dart';
import '../logic/models.dart';
import '../logic/pain.dart';
import '../logic/planner.dart';
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import '../widgets/dynamics.dart';
import 'exercise.dart';
import 'pain.dart';

const scaleNames = ['Не получилось', 'Слабо, с подменой', 'Получилось, но с трудом', 'Уверенно и чисто'];
const confText = {
  'A': 'Есть опубликованные нормы или проверенный протокол',
  'B': 'Протокол известен, пороги ориентировочные',
  'C': 'Домашняя адаптация ручного теста, только самооценка',
};

String resultText(MuscleTest t, double? v) =>
    v == null ? 'нет' : (t.metric == 'scale' ? scaleNames[v.round().clamp(0, 3)] : '${fmt(v)} ${t.unit}');

class TestRun extends StatefulWidget {
  final List<String> queue;
  const TestRun(this.queue, {super.key});
  @override
  State<TestRun> createState() => _TestRunState();
}

class _TestRunState extends State<TestRun> {
  int _i = 0;
  double? _l, _r;
  bool _pain = false, _saving = false;
  final _busy = <String>{};
  final _done = <TestResult>[];

  MuscleTest get t => Content.I.tests[widget.queue[_i]]!;

  void _next() => setState(() {
    _i++;
    _l = _r = null;
    _pain = false;
    _busy.clear();
  });

  Future<void> _save() async {
    if (_saving) return;
    final test = t;
    final r = TestResult(test.id, DateTime.now(), _l, _r, _pain);
    if (_pain) {
      setState(() => _saving = true);
      try {
        await showPainSheet(context, zone: painZoneForTest(test), about: test.name, initialLevel: 4);
      } catch (_) {
        // The test result is still saved if the check-in cannot be opened.
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted) return;
    }
    Store.I.addTest(r);
    _done.add(r);
    _next();
  }

  bool get _dirty => _l != null || _r != null || _pain || _busy.isNotEmpty;

  Future<void> _askExit() async {
    final nav = Navigator.of(context);
    if (!_dirty) {
      nav.pop();
      return;
    }
    final ok = await confirm(
      context,
      'Прервать тест?',
      'Текущий результат не сохранится. Уже сохранённые тесты останутся.',
      'Прервать',
      danger: true,
    );
    if (ok && mounted) nav.pop();
  }

  Future<void> _skip() async {
    if (!_dirty) {
      _next();
      return;
    }
    final ok = await confirm(
      context,
      'Пропустить тест?',
      'Введённые ответы не сохранятся. Уже сохранённые тесты останутся.',
      'Пропустить',
      danger: true,
    );
    if (ok && mounted) _next();
  }

  Widget _measure(String? side, double? v, ValueChanged<double?> f) => _Measure(
    key: ValueKey('$_i$side'),
    t: t,
    side: side,
    value: v,
    onChanged: f,
    onBusy: (b) => setState(() => b ? _busy.add(side ?? '') : _busy.remove(side ?? '')),
  );

  @override
  Widget build(BuildContext context) {
    if (_i >= widget.queue.length) return _Summary(_done);
    final two = t.sides == 2;
    final ready = _pain || (_l != null && (!two || _r != null));
    final last = _i == widget.queue.length - 1;
    final page = StagePage(
      listKey: ValueKey(_i),
      title: widget.queue.length == 1 ? 'Тест' : 'Тест ${_i + 1} из ${widget.queue.length}',
      actions: [
        if (widget.queue.length > 1)
          TextButton(onPressed: _busy.isNotEmpty ? null : _skip, child: const Text('Пропустить')),
      ],
      bottom: widget.queue.length == 1 ? null : Segments(widget.queue.length, _i),
      stage: AnimView(t.anim, label: t.name, height: context.wide ? 360 : 290),
      children: [
        Text(t.name, style: context.tt.headlineMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in t.muscles)
              Tag(
                Content.I.mName(m),
                color: m == t.muscles.first ? context.cs.primaryContainer : null,
                fg: m == t.muscles.first ? context.cs.onPrimaryContainer : null,
              ),
          ],
        ),
        const H('Как делать'),
        for (var i = 0; i < t.steps.length; i++) StepRow(i + 1, t.steps[i]),
        const H('Когда попытка не считается'),
        for (final e in t.errors) Bullet(e[0].toUpperCase() + e.substring(1), icon: Icons.close_rounded),
        const H('Результат'),
        if (two) ...[
          _measure('Левая сторона', _l, (v) => setState(() => _l = v)),
          _measure('Правая сторона', _r, (v) => setState(() => _r = v)),
        ] else
          _measure(null, _l, (v) => setState(() => _l = v)),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Было больно'),
            subtitle: const Text('Сильнее 3 из 10. Мышца не попадёт в план'),
            value: _pain,
            onChanged: (v) => setState(() => _pain = v),
          ),
        ),
        const SizedBox(height: 4),
        FilledButton(
          onPressed: ready && _busy.isEmpty && !_saving ? _save : null,
          child: Text(last ? 'Сохранить' : 'Сохранить и дальше'),
        ),
        const H('О точности'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tag(t.conf),
            const SizedBox(width: 10),
            Expanded(child: Text('${confText[t.conf]}.', style: context.tt.bodySmall)),
          ],
        ),
        const SizedBox(height: 8),
        if (t.note != null) Text(t.note!, style: context.tt.bodySmall),
        if (thresholds(t, Store.I.profile).$2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Для вашего возраста проверенной нормы нет, порог приблизительный.',
              style: context.tt.bodySmall,
            ),
          ),
        RefLink(t.src),
      ],
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askExit();
      },
      child: page,
    );
  }
}

class _Measure extends StatefulWidget {
  final MuscleTest t;
  final String? side;
  final double? value;
  final ValueChanged<double?> onChanged;
  final ValueChanged<bool> onBusy;
  const _Measure({
    super.key,
    required this.t,
    required this.side,
    required this.value,
    required this.onChanged,
    required this.onBusy,
  });
  @override
  State<_Measure> createState() => _MeasureState();
}

class _MeasureState extends State<_Measure> {
  final _tick = Ticking();
  DateTime? _from;
  int _lead = 0;
  double _now = 0;

  /// Тест со стулом: повторы за 30 секунд.
  bool get _half => widget.t.norm == 'chair';

  @override
  void dispose() {
    _tick.stop();
    super.dispose();
  }

  void _start() {
    _from = DateTime.now().add(const Duration(seconds: 5));
    _lead = 5;
    _now = 0;
    if (_half) widget.onChanged(0);
    widget.onBusy(true);
    _tick.start(() {
      final d = DateTime.now().difference(_from!).inMilliseconds / 1000;
      final lead = d < 0 ? (-d).ceil() : 0;
      if (lead == 0 && _lead > 0) HapticFeedback.mediumImpact();
      setState(() {
        _lead = lead;
        _now = math.max(0, d);
      });
      if (_half && d >= 30) {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
        _stop();
      }
    });
    setState(() {});
  }

  void _stop() {
    _tick.stop();
    _from = null;
    if (!_half) widget.onChanged(_now.floorToDouble());
    widget.onBusy(false);
    setState(() {});
  }

  void _add(double d) => widget.onChanged(math.max(0, (widget.value ?? 0) + d));

  @override
  Widget build(BuildContext context) {
    final t = widget.t, v = widget.value, running = _from != null;
    final big = context.tt.headlineMedium?.copyWith(fontSize: 40, fontFeatures: const [FontFeature.tabularFigures()]);
    Widget round(IconData i, String tip, VoidCallback? f) => IconButton.outlined(
      iconSize: 26,
      padding: const EdgeInsets.all(12),
      tooltip: tr(tip),
      onPressed: f,
      icon: Icon(i),
    );

    final Widget body;
    switch (t.metric) {
      case 'scale':
        body = Column(
          children: [
            for (var i = 3; i >= 0; i--)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: v == i ? context.cs.primaryContainer : context.cs.surface,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => widget.onChanged(i.toDouble()),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          Icon(
                            v == i ? Icons.radio_button_checked : Icons.radio_button_off,
                            size: 21,
                            color: v == i ? context.cs.primary : context.cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(scaleNames[i], style: context.tt.bodyMedium)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'cm':
        body = Column(
          children: [
            Text(v == null ? 'Сдвиньте ползунок' : '${fmt(v)} см', style: v == null ? context.tt.bodyMedium : big),
            Slider(value: math.min(20, v ?? 0), max: 20, divisions: 40, onChanged: widget.onChanged),
          ],
        );
      case 'sec':
        body = Column(
          children: [
            Text(
              running ? (_lead > 0 ? 'Приготовьтесь: $_lead' : '${_now.floor()} с') : '${fmt(v ?? 0)} с',
              style: big?.copyWith(fontSize: running && _lead > 0 ? 26 : 40),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (!running) ...[
                  round(Icons.remove, 'Меньше', v == null || v == 0 ? null : () => _add(-1)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: running
                      ? FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: context.cs.secondary,
                            foregroundColor: context.cs.onSecondary,
                          ),
                          onPressed: _lead > 0 ? null : _stop,
                          child: const Text('Стоп'),
                        )
                      : OutlinedButton(onPressed: _start, child: Text(v == null ? 'Секундомер' : 'Заново')),
                ),
                if (!running) ...[const SizedBox(width: 8), round(Icons.add, 'Больше', () => _add(1))],
              ],
            ),
          ],
        );
      default:
        body = Column(
          children: [
            if (_half) ...[
              Text(
                running
                    ? (_lead > 0 ? 'Приготовьтесь: $_lead' : 'Осталось ${math.max(0, 30 - _now.floor())} с')
                    : 'Считайте повторы за 30 секунд',
                style: context.tt.titleMedium,
              ),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                round(Icons.remove, 'Меньше', v == null || v == 0 ? null : () => _add(-1)),
                SizedBox(
                  width: 130,
                  child: Column(
                    children: [
                      Text(fmt(v ?? 0), style: big),
                      Text('раз', style: context.tt.bodySmall),
                    ],
                  ),
                ),
                round(Icons.add, 'Больше', () => _add(1)),
              ],
            ),
            const SizedBox(height: 10),
            if (_half && !running)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(onPressed: _start, child: const Text('Запустить таймер')),
              )
            else if (v == null)
              TextButton(onPressed: () => widget.onChanged(0), child: const Text('Ни одного повтора')),
          ],
        );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.side != null) ...[
            Row(
              children: [
                Expanded(child: Text(widget.side!, style: context.tt.titleMedium)),
                if (v != null && !running) Icon(Icons.check_circle, color: context.cs.primary, size: 20),
              ],
            ),
            const SizedBox(height: 12),
          ],
          body,
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final List<TestResult> done;
  const _Summary(this.done);
  @override
  Widget build(BuildContext context) {
    final c = Content.I;
    final weak = Store.I.planner.weak;
    final pain = done.where((r) => r.pain).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Итог проверки'), automaticallyImplyLeading: false),
      body: PageBody(
        children: [
          Text(
            done.isEmpty
                ? 'Тесты пропущены'
                : plural(done.length, 'тест сохранён', 'теста сохранено', 'тестов сохранено'),
            style: context.tt.headlineMedium,
          ),
          const SizedBox(height: 14),
          if (pain.isNotEmpty)
            Warn([
              for (final r in pain)
                '${c.tests[r.test]!.name}: движение вызвало боль. Мышца исключена из плана до нового теста.',
              'Если боль держится больше недели или мешает спать, покажитесь врачу.',
            ]),
          if (weak.isNotEmpty) ...[
            Text('План возьмёт в работу:', style: context.tt.bodyLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final m in weak.take(10)) Tag(c.mName(m), onTap: () => go(context, MuscleScreen(m)))],
            ),
          ] else if (done.isNotEmpty)
            Text('Слабых звеньев среди проверенных мышц нет. План будет общим.', style: context.tt.bodyLarge),
          const SizedBox(height: 16),
          for (final r in done) TestResultCard(r),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Готово')),
        ],
      ),
    );
  }
}

class TestResultCard extends StatelessWidget {
  final TestResult r;
  const TestResultCard(this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = Content.I.tests[r.test]!;
    Status st(double? v) => r.pain
        ? Status.pain
        : v == null
        ? Status.none
        : statusOf(scoreValue(t, v, Store.I.profile));
    Widget side(String? n, double? v) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (n != null) SizedBox(width: 58, child: Text(n, style: context.tt.bodySmall)),
            Expanded(child: Text(resultText(t, v), style: context.tt.bodyMedium)),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .45),
              child: StatusLabel(st(v)),
            ),
          ],
        ),
      ),
    );
    final d = compareResults(t, r, previousResult(Store.I.tests, r));
    final note = dynamicsText(t, d);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.name, style: context.tt.titleSmall),
          if (t.sides == 2) ...[side('Лево', r.l), side('Право', r.r)] else side(null, r.l),
          if (isAsymmetric(t, r))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Заметная разница сторон. Перепроверьте через день.', style: context.tt.bodySmall),
            ),
          if (d != null && note != null) Padding(padding: const EdgeInsets.only(top: 8), child: DynamicsNote(d, note)),
        ],
      ),
    );
  }
}

class RefLink extends StatelessWidget {
  final String id;
  const RefLink(this.id, {super.key});
  @override
  Widget build(BuildContext context) {
    final r = Content.I.refs[id];
    if (r == null || r.url.isEmpty || r.group == 'own') return const SizedBox();
    return InkWell(
      onTap: () => openUrl(context, r.url),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Icon(Icons.open_in_new, size: 17, color: context.cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${r.title}, ${r.year}', style: context.tt.labelMedium?.copyWith(color: context.cs.primary)),
            ),
          ],
        ),
      ),
    );
  }
}
