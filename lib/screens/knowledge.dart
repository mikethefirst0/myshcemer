import '../ui.dart';

import '../data/content.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import '../widgets/safety.dart';
import 'exercise.dart';
import 'settings.dart';
import 'test_run.dart';

/// Рисунок статьи: первое упражнение или тест из неё.
String? articleAnim(Article a) {
  for (final b in a.blocks) {
    if (b[0] == 'x') return Content.I.exercises[b[1]]!.anim;
    if (b[0] == 't') return Content.I.tests[b[1]]!.anim;
  }
  return null;
}

/// Переключает акцент плана и показывает отмену.
void toggleFocusWithUndo(BuildContext context, List<String> ms) {
  final s = Store.I, before = [...s.focus];
  final on = ms.isNotEmpty && ms.every(before.contains);
  s.toggleFocus(ms);
  undo(context, on ? 'Акцент плана убран' : 'План учтёт эти мышцы', () => s.restoreFocus(before));
}

class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key});
  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final _tc = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _clear() {
    _tc.clear();
    setState(() => _q = '');
  }

  static bool _hit(Article a, String q) {
    if (a.title.toLowerCase().contains(q) || a.sub.toLowerCase().contains(q)) return true;
    for (final b in a.blocks) {
      if (b.length > 1 && const {'p', 'h', 'li'}.contains(b[0]) && b[1].toLowerCase().contains(q)) return true;
    }
    return false;
  }

  Widget _card(BuildContext context, Article a) => AppCard(
    padding: const EdgeInsets.all(10),
    onTap: () => go(context, ArticleScreen(a)),
    child: Row(
      children: [
        if (articleAnim(a) case final x?)
          AnimThumb(x, size: 84)
        else
          const Padding(padding: EdgeInsets.all(4), child: IconBox(Icons.menu_book_outlined, size: 52)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.title, style: context.tt.titleSmall),
              const SizedBox(height: 3),
              Text(a.sub, style: context.tt.bodySmall),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    const sections = [
      ('method', 'Решить проблему'),
      ('guide', 'Осанка, ходьба, бег'),
      ('science', 'Как устроена программа'),
    ];
    final q = _q.trim().toLowerCase();
    final found = q.isEmpty ? Content.I.articles : Content.I.articles.where((a) => _hit(a, q)).toList();
    final list = <Widget>[];
    for (final (k, n) in sections) {
      final arts = found.where((a) => a.kind == k).toList();
      if (arts.isEmpty) continue;
      list
        ..add(H(n))
        ..addAll(arts.map((a) => _card(context, a)));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Знания'),
        actions: [
          IconButton(
            tooltip: tr('Настройки'),
            onPressed: () => go(context, const SettingsScreen()),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: PageBody(
        children: [
          TextField(
            controller: _tc,
            onChanged: (v) => setState(() => _q = v),
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: tr('Поиск по статьям'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(tooltip: tr('Очистить'), onPressed: _clear, icon: const Icon(Icons.close)),
            ),
          ),
          const SizedBox(height: 12),
          if (q.isNotEmpty && found.isEmpty) ...[
            Text('Ничего не нашлось. Попробуйте другой запрос.', style: context.tt.bodyLarge),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _clear,
                icon: const Icon(Icons.search_off, size: 19),
                label: const Text('Очистить'),
              ),
            ),
          ],
          if (q.isNotEmpty && found.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Найдено: ${found.length}', style: context.tt.bodySmall),
            ),
          ...list,
          if (q.isEmpty) ...[
            const H('Литература'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final (g, n, s) in const [
                    ('ru', 'На русском', 'Учебники и клинические рекомендации'),
                    ('en', 'На английском', 'Учебники и руководства'),
                    ('ev', 'Исследования', 'На чём основаны советы и нормы'),
                  ])
                    ListTile(
                      title: Text(
                        '${tr(n)} (${Content.I.refs.values.where((r) => r.group == g).length})',
                        style: context.tt.titleSmall,
                      ),
                      subtitle: Text(s, style: context.tt.bodySmall),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => go(context, RefsScreen(g, n)),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class RefsScreen extends StatelessWidget {
  final String group, name;
  const RefsScreen(this.group, this.name, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name)),
    body: PageBody(children: [for (final r in Content.I.refs.values.where((r) => r.group == group)) RefCard(r)]),
  );
}

class RefCard extends StatelessWidget {
  final Ref r;
  const RefCard(this.r, {super.key});
  @override
  Widget build(BuildContext context) => AppCard(
    onTap: r.url.isEmpty ? null : () => openUrl(context, r.url),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.title, style: context.tt.titleSmall),
              const SizedBox(height: 4),
              Text([r.year, r.note].where((x) => x.isNotEmpty).join('. '), style: context.tt.bodySmall),
            ],
          ),
        ),
        if (r.url.isNotEmpty) ...[
          const SizedBox(width: 10),
          Icon(Icons.open_in_new, size: 19, color: context.cs.primary),
        ],
      ],
    ),
  );
}

class ArticleScreen extends StatelessWidget {
  final Article a;
  const ArticleScreen(this.a, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (context, _) {
      final c = Content.I, s = Store.I;
      final on = a.focus.isNotEmpty && a.focus.every(s.focus.contains);
      final anim = articleAnim(a);
      return StagePage(
        title: const {'method': 'Методика', 'guide': 'Совет'}[a.kind] ?? 'О программе',
        stage: anim == null
            ? const SizedBox()
            : AnimView(anim, label: a.title, height: context.wide ? 340 : 240, controls: false),
        max: 700,
        children: [
          Text(a.title, style: context.tt.headlineMedium),
          const SizedBox(height: 6),
          Text(a.sub, style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant)),
          const SizedBox(height: 14),
          if (a.focus.isNotEmpty) ...[
            on
                ? OutlinedButton(
                    onPressed: () => toggleFocusWithUndo(context, a.focus),
                    child: const Text('Убрать из программы'),
                  )
                : FilledButton(
                    onPressed: () => toggleFocusWithUndo(context, a.focus),
                    child: const Text('Добавить в программу'),
                  ),
            const SizedBox(height: 14),
          ],
          for (final b in a.blocks)
            switch (b[0]) {
              'h' => H(b[1]),
              'p' => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(b[1], style: context.tt.bodyLarge),
              ),
              'li' => Bullet(b[1]),
              'w' => Warn(b.sublist(1)),
              't' => Column(
                children: [
                  for (final id in b.skip(1))
                    AppCard(
                      padding: const EdgeInsets.all(10),
                      onTap: () => startGuarded(context, () => go(context, TestRun([id]))),
                      child: Row(
                        children: [
                          AnimThumb(c.tests[id]!.anim, size: 64),
                          const SizedBox(width: 14),
                          Expanded(child: Text(c.tests[id]!.name, style: context.tt.titleSmall)),
                          const Tag('Тест'),
                        ],
                      ),
                    ),
                ],
              ),
              'x' => Column(children: [for (final id in b.skip(1)) ExerciseTile(c.exercises[id]!)]),
              _ => const SizedBox(),
            },
          if (a.refs.isNotEmpty) ...[const H('Источники'), for (final r in a.refs) RefCard(c.refs[r]!)],
        ],
      );
    },
  );
}
