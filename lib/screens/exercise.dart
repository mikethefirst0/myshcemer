import 'package:material_ui/material_ui.dart';
import '../data/content.dart';
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../theme.dart';
import '../widgets/anim_view.dart';
import '../widgets/body_map.dart';
import '../widgets/common.dart';
import 'knowledge.dart';
import 'player.dart';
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
      Wrap(spacing: 8, runSpacing: 8, children: [
        Tag(typeNames[e.type]!),
        Tag(levelNames[e.level]!),
        Tag(equipmentNames[e.eq]!),
        for (final x in e.ctx) Tag(contextNames[x]!),
      ]),
      const SizedBox(height: 16),
      if (caut.isNotEmpty)
        Warn([
          'Вы отметили: ${caut.map((x) => cautionNames[x]!.toLowerCase()).join(', ')}. Согласуйте это упражнение с врачом или выберите другое.'
        ]),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.doseText, style: context.tt.titleLarge),
          const SizedBox(height: 4),
          Text(
              'Отдых ${item.rest} с между подходами.${e.type == 'str' ? ' Заканчивайте, когда в запасе остаётся 2–3 чистых повтора.' : ''}',
              style: context.tt.bodySmall),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => go(context, Player(items: [item], title: e.name, kind: 'single')),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Делать'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                  onPressed: () => s.togglePin(id),
                  child: Text(pinned ? 'Убрать из плана' : 'В план', textAlign: TextAlign.center)),
            ),
          ]),
        ]),
      ),
    ];
    final text = <Widget>[
      const H('Как делать'),
      for (var i = 0; i < e.steps.length; i++) StepRow(i + 1, e.steps[i]),
      const H('Ошибки'),
      for (final x in e.errors) Bullet(x[0].toUpperCase() + x.substring(1), icon: Icons.close_rounded),
      if (e.note != null) ...[const H('Зачем и когда'), Text(e.note!, style: context.tt.bodyMedium)],
      const H('Что работает'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in e.primary)
          Tag(c.mName(m),
              color: context.cs.primaryContainer,
              fg: context.cs.onPrimaryContainer,
              onTap: () => go(context, MuscleScreen(m))),
        for (final m in e.secondary) Tag(c.mName(m), onTap: () => go(context, MuscleScreen(m))),
      ]),
      if (e.easier.isNotEmpty || e.harder.isNotEmpty) ...[
        const H('Другие варианты'),
        if (e.easier.isNotEmpty) ExerciseTile(c.exercises[e.easier]!, label: 'Легче'),
        if (e.harder.isNotEmpty) ExerciseTile(c.exercises[e.harder]!, label: 'Сложнее'),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Упражнение')),
      body: context.wide
          ? PageBody(max: 1120, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AnimView(e.anim, label: e.name, height: 420),
                  const SizedBox(height: 20),
                  ...info,
                ])),
                const SizedBox(width: 36),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: text)),
              ]),
            ])
          : PageBody(children: [
              AnimView(e.anim, label: e.name, height: 290),
              const SizedBox(height: 16),
              ...info,
              ...text,
            ]),
    );
  }
}

class ExerciseTile extends StatelessWidget {
  final Exercise e;
  final String? label;
  const ExerciseTile(this.e, {super.key, this.label});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(10),
        onTap: () => go(context, ExerciseScreen(e.id)),
        child: Row(children: [
          AnimThumb(e.anim),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
              const SizedBox(height: 2),
              Text(label ?? _names(e.primary),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall),
              const SizedBox(height: 2),
              Text('${levelNames[e.level]}, ${equipmentNames[e.eq]!.toLowerCase()}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelMedium),
            ]),
          ),
        ]),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Мышца')),
      body: PageBody(children: [
        Text(m.name, style: context.tt.headlineMedium),
        const SizedBox(height: 2),
        Text(m.latin, style: context.tt.bodySmall),
        const SizedBox(height: 14),
        AppCard(
          child: Column(children: [
            BodyMap(
              height: 250,
              colorOf: (ms) => ms.any((x) => x.id == id)
                  ? (st.status == Status.none ? context.cs.secondary : statusColor(context, st.status))
                  : null,
            ),
            const SizedBox(height: 10),
            StatusLabel(st.status),
            if (st.left != null && st.right != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    'Лево: ${statusNames[statusOf(st.left!)]!.toLowerCase()}. Право: ${statusNames[statusOf(st.right!)]!.toLowerCase()}.',
                    textAlign: TextAlign.center,
                    style: context.tt.bodySmall),
              ),
            if (st.conf.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${confText[st.conf]}.', textAlign: TextAlign.center, style: context.tt.bodySmall),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Text('Что делает', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text(m.fn, style: context.tt.bodyMedium),
        const SizedBox(height: 14),
        Text('Как может проявляться слабость', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text(m.weak, style: context.tt.bodyMedium),
        const SizedBox(height: 16),
        on
            ? OutlinedButton(onPressed: () => s.toggleFocus([id]), child: const Text('Убрать акцент из плана'))
            : FilledButton(onPressed: () => s.toggleFocus([id]), child: const Text('Сделать акцентом плана')),
        if (tests.isNotEmpty) ...[
          const H('Тесты'),
          for (final t in tests)
            AppCard(
              padding: const EdgeInsets.all(10),
              onTap: () => go(context, TestRun([t.id])),
              child: Row(children: [
                AnimThumb(t.anim),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: context.tt.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                        s.latest[t.id] == null
                            ? 'Ещё не пройден'
                            : 'Последний: ${ruDate(s.latest[t.id]!.date)}',
                        style: context.tt.bodySmall),
                    const SizedBox(height: 3),
                    Text('${t.muscles.first == id ? 'Основной тест' : 'Косвенный тест'}, точность ${t.conf}',
                        style: context.tt.labelMedium),
                  ]),
                ),
              ]),
            ),
        ],
        H('Упражнения (${ex.length})'),
        for (final e in ex) ExerciseTile(e, label: e.primary.contains(id) ? 'Основная нагрузка' : 'Помогает'),
        if (arts.isNotEmpty) ...[
          const H('Методики'),
          for (final a in arts)
            AppCard(
              onTap: () => go(context, ArticleScreen(a)),
              child: Row(children: [
                Expanded(child: Text(a.title, style: context.tt.titleSmall)),
                Icon(Icons.chevron_right, color: context.cs.onSurfaceVariant),
              ]),
            ),
        ],
      ]),
    );
  }
}

String _names(List<String> ids) {
  final l = ids.map(Content.I.mName).toList();
  return [l.first, ...l.skip(1).map((x) => x.toLowerCase())].join(', ');
}
