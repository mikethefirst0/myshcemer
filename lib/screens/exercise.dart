import 'dart:math' as math;

import '../ui.dart';

import '../data/content.dart';
import '../logic/models.dart';
import '../logic/planner.dart' show fmt;
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../theme.dart';
import '../widgets/anim_view.dart';
import '../widgets/body_map.dart';
import '../widgets/chart.dart';
import '../widgets/common.dart';
import '../widgets/safety.dart';
import 'knowledge.dart';
import 'player.dart';
import 'routines.dart';
import 'test_run.dart';

class ExerciseScreen extends StatelessWidget {
  final String id;
  const ExerciseScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (c, _) => _build(c));

  Widget _build(BuildContext context) {
    final c = Content.I, s = Store.I, e = c.exercises[id]!;
    final item = s.planner.item(e, '');
    final pinned = s.pinned.contains(id);
    final caut = e.caut.where(s.profile.cautions.contains).toList();
    final info = <Widget>[
      Text(e.name, style: context.tt.headlineMedium),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          Tag(typeNames[e.type]!),
          Tag(levelNames[e.level]!),
          Tag(equipmentNames[e.eq]!),
          for (final x in e.ctx) Tag(contextNames[x]!),
        ],
      ),
      const SizedBox(height: 16),
      if (caut.isNotEmpty)
        Warn([
          'Вы отметили: ${caut.map((x) => cautionNames[x]!.toLowerCase()).join(', ')}. Согласуйте это упражнение с врачом или выберите другое.',
        ]),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stat('${item.sets}', plural(item.sets, 'подход', 'подхода', 'подходов').split(' ').last),
                ),
                Expanded(
                  child: Stat(
                    e.dose.sec ? '${item.target} с' : '${item.target}',
                    item.sides == 2
                        ? 'на сторону'
                        : e.dose.sec
                        ? 'держать'
                        : plural(item.target, 'повтор', 'повтора', 'повторов').split(' ').last,
                  ),
                ),
                Expanded(child: Stat('${item.rest} с', 'отдых')),
              ],
            ),
            if (!e.dose.sec && e.dose.hold > 0) ...[
              const SizedBox(height: 10),
              Text('Каждый раз держите ${e.dose.hold} с.', style: context.tt.bodyMedium),
            ],
            if (e.type == 'str') ...[
              const SizedBox(height: 10),
              Text('Заканчивайте, когда в запасе остаётся 2–3 чистых повтора.', style: context.tt.bodySmall),
            ],
          ],
        ),
      ),
    ];
    final text = <Widget>[
      const H('Как делать'),
      for (var i = 0; i < e.steps.length; i++) StepRow(i + 1, e.steps[i]),
      const H('Ошибки'),
      for (final x in e.errors) Bullet(x[0].toUpperCase() + x.substring(1), icon: Icons.close_rounded),
      if (e.note != null) ...[const H('Зачем и когда'), Text(e.note!, style: context.tt.bodyMedium)],
      const H('Что работает'),
      AppCard(
        child: Column(
          children: [
            BodyMap(height: 230, colorOf: BodyMap.load(context, e.primary.toSet(), e.secondary.toSet())),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final m in e.primary)
                  Tag(
                    c.mName(m),
                    color: context.cs.secondaryContainer,
                    fg: context.cs.onSecondaryContainer,
                    onTap: () => go(context, MuscleScreen(m)),
                  ),
                for (final m in e.secondary) Tag(c.mName(m), onTap: () => go(context, MuscleScreen(m))),
              ],
            ),
          ],
        ),
      ),
      if (e.easier.isNotEmpty || e.harder.isNotEmpty) ...[
        const H('Другие варианты'),
        if (e.easier.isNotEmpty) ExerciseTile(c.exercises[e.easier]!, label: 'Легче'),
        if (e.harder.isNotEmpty) ExerciseTile(c.exercises[e.harder]!, label: 'Сложнее'),
      ],
      ..._history(context, e),
    ];
    final bar = BottomPanel(
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => startGuarded(
                context,
                () => go(context, Player(items: [item], title: e.name, kind: 'single')),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Делать'),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 54)),
            onPressed: () => showAddSheet(context, e),
            icon: Icon(pinned ? Icons.bookmark : Icons.add_rounded),
            label: Text(pinned ? 'В плане' : 'Добавить'),
          ),
        ],
      ),
    );
    if (!context.wide) {
      return StagePage(
        title: 'Упражнение',
        stage: AnimView(e.anim, label: e.name, height: 320),
        bottomBar: bar,
        children: [...info, ...text],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Упражнение')),
      bottomNavigationBar: bar,
      body: PageBody(
        max: 1120,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimView(e.anim, label: e.name, height: 420, radius: 22),
                    const SizedBox(height: 20),
                    ...info,
                  ],
                ),
              ),
              const SizedBox(width: 36),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: text),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// История упражнения: сколько раз делали, как менялась доза и каким был отзыв.
List<Widget> _history(BuildContext context, Exercise e) {
  final all = Store.I.historyOf(e.id);
  if (all.isEmpty) return const [];
  final h = all.length > 30 ? all.sublist(all.length - 30) : all;
  final best = all.map((x) => x.$2.target).reduce(math.max);
  final kg = h.any((x) => x.$2.kg > 0);
  final unit = e.dose.sec ? ' с' : '';
  return [
    const H('История'),
    AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stat('${all.length}', plural(all.length, 'занятие', 'занятия', 'занятий').split(' ').last),
              ),
              Expanded(child: Stat('$best$unit', 'лучший подход')),
              Expanded(child: Stat(ruDate(all.last.$1), 'последний раз')),
            ],
          ),
          const SizedBox(height: 14),
          if (h.length > 1) ...[
            Text(e.dose.sec ? 'Секунды в подходе' : 'Повторы в подходе', style: context.tt.bodySmall),
            const SizedBox(height: 6),
            Trend(
              [for (final x in h) x.$2.target.toDouble()],
              dots: [for (final x in h) feedbackColor(context, x.$2.feedback)],
            ),
            const SizedBox(height: 8),
            DotLegend({for (final f in feedbackNames.keys) feedbackNames[f]!: feedbackColor(context, f)}),
            if (kg) ...[
              const SizedBox(height: 14),
              Text('Вес, кг', style: context.tt.bodySmall),
              const SizedBox(height: 6),
              Trend([for (final x in h) x.$2.kg], height: 80),
            ],
            const SizedBox(height: 12),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('График появится после второго занятия.', style: context.tt.bodySmall),
            ),
          for (final (d, x) in h.reversed.take(5))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: feedbackColor(context, x.feedback), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${ruDate(d)}: ${x.sets} × ${x.target}$unit${x.kg > 0 ? ', ${fmt(x.kg)} кг' : ''}',
                      style: context.tt.bodyMedium,
                    ),
                  ),
                  Text(feedbackNames[x.feedback] ?? '', style: context.tt.bodySmall),
                ],
              ),
            ),
        ],
      ),
    ),
  ];
}

/// Плитка каталога с крупным рисунком.
class FigureTile extends StatelessWidget {
  final String anim, name, sub;
  final VoidCallback onTap;
  const FigureTile({super.key, required this.anim, required this.name, required this.sub, required this.onTap});

  static const image = 132.0;
  static double extent(BuildContext c) {
    final k = MediaQuery.textScalerOf(c).scale(100) / 100;
    return image + 12 + 24 + (57 + 19) * k + 8;
  }

  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimThumb(anim, width: double.infinity, size: image, radius: 0),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
              const SizedBox(height: 3),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall),
            ],
          ),
        ),
      ],
    ),
  );
}

class ExerciseTile extends StatelessWidget {
  final Exercise e;
  final String? label;
  const ExerciseTile(this.e, {super.key, this.label});
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(10),
    onTap: () => go(context, ExerciseScreen(e.id)),
    child: Row(
      children: [
        AnimThumb(e.anim),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
              const SizedBox(height: 2),
              Text(
                label ?? _names(e.primary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.bodySmall,
              ),
              const SizedBox(height: 2),
              Text(
                '${levelNames[e.level]}, ${equipmentNames[e.eq]!.toLowerCase()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.labelMedium,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class MuscleScreen extends StatelessWidget {
  final String id;
  const MuscleScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (c, _) => _build(c));

  Widget _build(BuildContext context) {
    final c = Content.I, s = Store.I, m = c.muscles[id]!, st = s.state[id]!;
    final tests = c.testsFor(id), ex = c.exercisesFor(id);
    final on = s.focus.contains(id);
    final arts = c.articles.where((a) => a.focus.contains(id)).toList();
    return StagePage(
      title: 'Мышца',
      stage: Builder(
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            children: [
              BodyMap(
                height: 300,
                colorOf: (ms) => ms.any((x) => x.id == id)
                    ? (st.status == Status.none ? context.cs.secondary : statusColor(context, st.status))
                    : null,
              ),
              const SizedBox(height: 12),
              StatusLabel(st.status),
              if (st.left != null && st.right != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Лево: ${statusNames[statusOf(st.left!)]!.toLowerCase()}. Право: ${statusNames[statusOf(st.right!)]!.toLowerCase()}.',
                    textAlign: TextAlign.center,
                    style: context.tt.bodySmall,
                  ),
                ),
              if (st.conf.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${confText[st.conf]}.', textAlign: TextAlign.center, style: context.tt.bodySmall),
                ),
            ],
          ),
        ),
      ),
      children: [
        Text(m.name, style: context.tt.headlineMedium),
        const SizedBox(height: 2),
        Text(m.latin, style: context.tt.bodySmall),
        const SizedBox(height: 18),
        Text('Что делает', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text(m.fn, style: context.tt.bodyMedium),
        const SizedBox(height: 14),
        Text('Как может проявляться слабость', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text(m.weak, style: context.tt.bodyMedium),
        const SizedBox(height: 16),
        on
            ? OutlinedButton(
                onPressed: () => toggleFocusWithUndo(context, [id]),
                child: const Text('Убрать акцент из плана'),
              )
            : FilledButton(
                onPressed: () => toggleFocusWithUndo(context, [id]),
                child: const Text('Сделать акцентом плана'),
              ),
        if (tests.isNotEmpty) ...[
          const H('Тесты'),
          for (final t in tests)
            AppCard(
              padding: const EdgeInsets.all(10),
              onTap: () => startGuarded(context, () => go(context, TestRun([t.id]))),
              child: Row(
                children: [
                  AnimThumb(t.anim),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name, style: context.tt.titleSmall),
                        const SizedBox(height: 3),
                        Text(
                          s.latest[t.id] == null ? 'Ещё не пройден' : 'Последний: ${ruDate(s.latest[t.id]!.date)}',
                          style: context.tt.bodySmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${t.muscles.first == id ? 'Основной тест' : 'Косвенный тест'}, точность ${t.conf}',
                          style: context.tt.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        H('Упражнения (${ex.length})'),
        for (final e in ex) ExerciseTile(e, label: e.primary.contains(id) ? 'Основная нагрузка' : 'Помогает'),
        if (arts.isNotEmpty) ...[
          const H('Методики'),
          for (final a in arts)
            AppCard(
              onTap: () => go(context, ArticleScreen(a)),
              child: Row(
                children: [
                  Expanded(child: Text(a.title, style: context.tt.titleSmall)),
                  Icon(Icons.chevron_right, color: context.cs.onSurfaceVariant),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

String _names(List<String> ids) {
  final l = ids.map(Content.I.mName).toList();
  return [l.first, ...l.skip(1).map((x) => x.toLowerCase())].join(', ');
}
