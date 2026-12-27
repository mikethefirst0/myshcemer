import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../ui.dart';

import '../palette.dart';
import '../data/content.dart';
import '../logic/dynamics.dart';
import '../logic/models.dart';
import '../logic/planner.dart';
import '../logic/runload.dart';
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../widgets/chart.dart';
import '../widgets/common.dart';
import '../widgets/dynamics.dart';
import '../widgets/safety.dart';
import 'exercise.dart';
import 'pain.dart';
import 'shell.dart';
import 'test_run.dart';
import 'today.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Store.I;
    final tested = <String, List<TestResult>>{};
    for (final t in s.tests) {
      (tested[t.test] ??= []).add(t);
    }
    final min = s.thisWeek.fold(0, (a, w) => a + w.seconds) ~/ 60;
    final kcal = s.thisWeek.fold(0.0, (a, w) => a + w.kcal);
    final hist = s.workouts.reversed.toList();
    // Упражнения, которые делали чаще всего.
    final times = <String, int>{};
    for (final w in s.workouts) {
      for (final i in w.items) {
        if (Content.I.exercises.containsKey(i.id)) times[i.id] = (times[i.id] ?? 0) + 1;
      }
    }
    final top = times.keys.toList()..sort((a, b) => times[b]!.compareTo(times[a]!));
    return StagePage(
      title: 'Прогресс',
      stage: Builder(
        builder: (context) => Narrow(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            child: Row(
              children: [
                Ring(
                  value: s.weekProgramDone / s.profile.days,
                  size: 148,
                  stroke: 12,
                  wavy: true,
                  color: Stage.band,
                  child: Column(
                    children: [
                      Text(
                        '${s.weekProgramDone} из ${s.profile.days}',
                        style: context.tt.headlineMedium?.copyWith(fontSize: 30),
                      ),
                      Text('за неделю', style: context.tt.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stat('$min', 'минут движения'),
                      const SizedBox(height: 14),
                      Stat(kcal == 0 ? '0' : kcalRange(kcal).replaceAll(' ккал', ''), 'ккал, примерно'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      children: [
        if (s.redFlags) const SafetyBanner(),
        if (s.workouts.isEmpty && s.tests.isEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.redFlags
                      ? 'Здесь появятся тренировки и результаты тестов.'
                      : 'Здесь появятся тренировки и результаты тестов. Начните с проверки мышц или первой тренировки.',
                  style: context.tt.bodyLarge,
                ),
                if (!s.redFlags) ...[
                  const SizedBox(height: 14),
                  const CheckButtons(),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Shell.of(context).tab(0),
                      icon: const Icon(Icons.today_outlined, size: 19),
                      label: const Text('К тренировке на сегодня'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        const H('Последние шесть недель'),
        AppCard(child: _Calendar(s)),
        const H('Минуты по неделям'),
        AppCard(child: _Weeks(s)),
        if (tested.isNotEmpty) ...[
          H('Тесты', action: 'Отчёт', onAction: () => _report(context)),
          for (final e in tested.entries) _TestCard(Content.I.tests[e.key]!, e.value),
        ],
        const PainSection(),
        if (top.isNotEmpty) ...[
          const H('Упражнения'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final id in top.take(10)) _exercise(context, id, times[id]!)]),
          ),
        ],
        if (hist.isNotEmpty) ...[
          const H('История'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final w in hist.take(60)) _hist(context, w)]),
          ),
        ],
      ],
    );
  }

  Widget _exercise(BuildContext context, String id, int n) {
    final e = Content.I.exercises[id]!, h = Store.I.historyOf(id);
    final last = h.last.$2;
    return ListTile(
      title: Text(e.name, style: context.tt.titleSmall),
      subtitle: Text(
        '${plural(n, 'занятие', 'занятия', 'занятий')}, последний раз ${last.sets} × ${last.target}${e.dose.sec ? ' с' : ''}',
        style: context.tt.bodySmall,
      ),
      trailing: h.length > 1
          ? SizedBox(
              width: 72,
              child: Trend(
                [for (final x in h.skip(math.max(0, h.length - 12))) x.$2.target.toDouble()],
                height: 34,
                compact: true,
              ),
            )
          : const Icon(Icons.chevron_right),
      onTap: () => go(context, ExerciseScreen(id)),
    );
  }

  Widget _hist(BuildContext context, Workout w) => ListTile(
    title: Text(w.title, style: context.tt.titleSmall),
    subtitle: Text(
      [
        '${ruDate(w.date)}, ${math.max(1, (w.seconds / 60).round())} мин, ${kcalRange(w.kcal)}',
        if (w.kind == 'walk' && kmOf(w) > 0) '${_km(w)} км',
      ].join(', '),
      style: context.tt.bodySmall,
    ),
    trailing: IconButton(
      tooltip: tr('Удалить'),
      icon: const Icon(Icons.delete_outline),
      onPressed: () async {
        if (await confirm(context, 'Удалить запись?', '${w.title}, ${ruDate(w.date)}', 'Удалить', danger: true)) {
          final at = Store.I.workouts.indexOf(w);
          Store.I.deleteWorkout(w);
          if (context.mounted) {
            undo(context, 'Запись удалена', () => Store.I.restoreWorkout(w, at));
          }
        }
      },
    ),
    onTap: w.items.isEmpty
        ? null
        : () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            constraints: const BoxConstraints(maxWidth: 560),
            builder: (c) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.title, style: c.tt.titleLarge),
                    const SizedBox(height: 12),
                    for (final i in w.items)
                      Bullet(
                        '${Content.I.exercises[i.id]?.name ?? i.id}: '
                        '${feedbackNames[i.feedback]}',
                      ),
                  ],
                ),
              ),
            ),
          ),
  );

  /// Дистанция записи. Оценка по времени помечена знаком «≈».
  static String _km(Workout w) => (w.km > 0 ? '' : '≈ ') + fmt(kmOf(w));

  void _report(BuildContext context) {
    final r = Store.I.report();
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Отчёт для врача или тренера'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: SelectableText(r, style: d.tt.bodyMedium)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Закрыть')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(d);
              try {
                await Clipboard.setData(ClipboardData(text: r));
                if (context.mounted) toast(context, 'Скопировано');
              } catch (_) {
                if (context.mounted) toast(context, 'Буфер недоступен. Выделите текст вручную.');
              }
            },
            child: const Text('Скопировать'),
          ),
        ],
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  final Store s;
  const _Calendar(this.s);
  @override
  Widget build(BuildContext context) {
    final byDay = <DateTime, Set<String>>{};
    for (final w in s.workouts) {
      (byDay[Store.day(w.date)] ??= {}).add(Store.counts(w) ? 'program' : w.kind);
    }
    final today = Store.day(DateTime.now()), mo = s.monday;
    Widget cell(DateTime d) {
      final k = byDay[d] ?? const <String>{};
      final strong = k.contains('program');
      final (Color? bg, Color fg) = strong
          ? (context.cs.primary, context.cs.onPrimary)
          : k.isNotEmpty
          ? (context.cs.primaryContainer, context.cs.onPrimaryContainer)
          : (
              d.isAfter(today) ? null : context.cs.surfaceContainerHigh.withValues(alpha: .55),
              context.cs.onSurfaceVariant,
            );
      return Expanded(
        child: Container(
          height: 38,
          margin: const EdgeInsets.all(2.5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            border: d == today ? Border.all(color: context.cs.secondary, width: 2) : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('${d.day}', style: context.tt.labelMedium?.copyWith(color: fg)),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'])
              Expanded(
                child: Center(child: Text(d, style: context.tt.bodySmall)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 5; w >= 0; w--)
          Row(children: [for (var i = 0; i < 7; i++) cell(DateTime(mo.year, mo.month, mo.day - w * 7 + i))]),
        const SizedBox(height: 10),
        Text(
          'Яркий цвет: занятие программы или свой комплекс от 10 минут. Приглушённый: прогулка, подборка или отдельное упражнение.',
          style: context.tt.bodySmall,
        ),
      ],
    );
  }
}

class _Weeks extends StatelessWidget {
  final Store s;
  const _Weeks(this.s);
  @override
  Widget build(BuildContext context) {
    final mo = s.monday;
    final v = <(DateTime, int)>[];
    for (var i = 5; i >= 0; i--) {
      final a = DateTime(mo.year, mo.month, mo.day - i * 7), b = DateTime(mo.year, mo.month, mo.day - i * 7 + 7);
      v.add((
        a,
        s.workouts.where((w) => !w.date.isBefore(a) && w.date.isBefore(b)).fold(0, (x, w) => x + w.seconds) ~/ 60,
      ));
    }
    final top = math.max(30, v.map((x) => x.$2).reduce(math.max));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, (d, m)) in v.indexed)
          Expanded(
            child: Semantics(
              label: tr('Неделя с ${ruDate(d)}: $m мин'),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    FittedBox(child: Text('$m', style: context.tt.titleSmall)),
                    const SizedBox(height: 6),
                    Container(
                      height: 120,
                      alignment: Alignment.bottomCenter,
                      decoration: BoxDecoration(
                        color: context.cs.surfaceContainerHigh.withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Container(
                        height: m == 0 ? 0 : math.max(10, 120 * m / top),
                        decoration: BoxDecoration(
                          color: i == v.length - 1 ? context.cs.secondary : context.cs.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(child: Text(ruDate(d), style: context.tt.bodySmall)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TestCard extends StatelessWidget {
  final MuscleTest t;
  final List<TestResult> all;
  const _TestCard(this.t, this.all);
  @override
  Widget build(BuildContext context) {
    final r = [...all]..sort((a, b) => a.date.compareTo(b.date));
    final last = r.last;
    final d = compareResults(t, last, previousResult(r, last));
    final note = dynamicsText(t, d);
    double? low(TestResult x) {
      final v = [x.l, x.r].whereType<double>();
      return x.pain || v.isEmpty ? null : v.reduce(math.min);
    }

    final pts = [
      for (final x in r)
        if (low(x) != null) scoreValue(t, low(x)!, Store.I.profile),
    ];
    return AppCard(
      onTap: () => startGuarded(context, () => go(context, TestRun([t.id]))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.name, style: context.tt.titleSmall),
                const SizedBox(height: 4),
                Text(
                  last.pain
                      ? 'Была боль'
                      : t.sides == 2
                      ? 'Лево: ${resultText(t, last.l).toLowerCase()}. Право: ${resultText(t, last.r).toLowerCase()}'
                      : resultText(t, last.l),
                  style: context.tt.bodyMedium,
                ),
                Text(
                  '${ruDate(last.date)}${r.length > 1 ? ', ${plural(r.length, 'замер', 'замера', 'замеров')}' : ''}',
                  style: context.tt.bodySmall,
                ),
                if (d != null && note != null)
                  Padding(padding: const EdgeInsets.only(top: 4), child: DynamicsNote(d, note)),
              ],
            ),
          ),
          if (pts.length > 1) ...[
            const SizedBox(width: 12),
            CustomPaint(size: const Size(96, 44), painter: _Spark(pts, context.cs.primary, context.cs.outlineVariant)),
          ],
          const SizedBox(width: 4),
          IconButton(
            tooltip: tr('Удалить результат'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(
                context,
                'Удалить результат теста?',
                '${t.name}, ${ruDate(last.date)}. План пересчитается по оставшимся замерам.',
                'Удалить',
                danger: true,
              );
              if (!ok || !context.mounted) return;
              final at = Store.I.tests.indexOf(last);
              if (at < 0) return;
              Store.I.deleteTest(last);
              undo(context, 'Результат удалён', () => Store.I.restoreTest(last, at));
            },
          ),
        ],
      ),
    );
  }
}

class _Spark extends CustomPainter {
  final List<double> v;
  final Color c, line;
  _Spark(this.v, this.c, this.line);
  @override
  void paint(Canvas canvas, Size s) {
    double yOf(double x) => s.height - 4 - (s.height - 8) * x / 100;
    Offset at(int i) => Offset(4 + (s.width - 8) * i / (v.length - 1), yOf(v[i]));
    // Линия: граница «достаточно».
    canvas.drawLine(
      Offset(0, yOf(60)),
      Offset(s.width, yOf(60)),
      Paint()
        ..color = line
        ..strokeWidth = 1.5,
    );
    final p = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) {
      p.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      p,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(v.length - 1), 4, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_Spark o) => o.v != v || o.c != c;
}
