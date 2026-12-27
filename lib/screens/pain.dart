import 'dart:math' as math;

import '../ui.dart';

import '../data/content.dart';
import '../logic/pain.dart';
import '../logic/store.dart';
import '../widgets/chart.dart';
import '../widgets/common.dart';
import 'knowledge.dart';

String painLevelText(int l) => l == 0
    ? 'Боли нет.'
    : l <= 2
    ? 'Слабая. Нагрузка останется прежней.'
    : l <= 5
    ? 'Умеренная. Допустима, если к утру утихает. Оставим простые варианты и уберём подход.'
    : 'Сильная. Упражнения с нагрузкой на эту зону уберём на неделю.';

void openArticle(BuildContext context, String id) {
  final a = Content.I.articles.where((a) => a.id == id).firstOrNull;
  if (a != null) go(context, ArticleScreen(a));
}

/// Отметка боли: зона и уровень 0–10.
Future<void> showPainSheet(
  BuildContext context, {
  String? zone,
  String? about,
  int? initialLevel,
  VoidCallback? onUndo,
}) {
  final s = Store.I;
  final now = DateTime.now();
  int defaultLevel(String v) {
    if (initialLevel != null) {
      final today = s.pains.where((p) => p.zone == v && Store.day(p.date) == Store.day(now)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      return today.isEmpty ? initialLevel : math.max(today.last.level, initialLevel);
    }
    return s.pain[v]?.level ?? 3;
  }

  String? recentZone() {
    final notes = [...s.pains]..sort((a, b) => b.date.compareTo(a.date));
    return notes.firstOrNull?.zone;
  }

  var z = zone ?? painAsk(s.pains, now).firstOrNull ?? recentZone() ?? 'knee';
  var l = defaultLevel(z).toDouble();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Где болит и насколько', style: c.tt.titleLarge),
              if (about != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(about, style: c.tt.titleSmall),
                ),
              const SizedBox(height: 4),
              Text('Оцените самую сильную боль за сегодня: при нагрузке или после неё.', style: c.tt.bodySmall),
              const SizedBox(height: 14),
              Pick(
                options: {for (final x in painZones) x: cautionNames[x]!},
                value: z,
                onChanged: (v) => set(() {
                  z = v;
                  l = defaultLevel(v).toDouble();
                }),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: painLevelColor(c, l.round()), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text('${l.round()} из 10', style: c.tt.titleMedium),
                ],
              ),
              Slider(value: l, max: 10, divisions: 10, label: '${l.round()}', onChanged: (v) => set(() => l = v)),
              Text(painLevelText(l.round()), style: c.tt.bodyMedium),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final savedAt = DateTime.now();
                    final old = s.pains
                        .where((p) => p.zone == z && Store.day(p.date) == Store.day(savedAt))
                        .firstOrNull;
                    final at = old == null ? -1 : s.pains.indexOf(old);
                    s.setPain(z, l.round(), savedAt);
                    final saved = s.pains.last;
                    final text = painText(s.pain[z]!);
                    Navigator.pop(c);
                    if (context.mounted) {
                      undo(context, text, () {
                        s.undoPain(saved, old, at);
                        onUndo?.call();
                      });
                    }
                  },
                  child: const Text('Сохранить'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Строка зоны: цвет, уровень и что из этого следует.
class _ZoneRow extends StatelessWidget {
  final ZonePain p;
  const _ZoneRow(this.p);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: painLevelColor(context, p.active ? p.level : 0), shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${p.name}: ${p.level} из 10, ${ruDate(p.date)}', style: context.tt.labelLarge),
              Text(painText(p), style: context.tt.bodySmall),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Карточка дневника на экране «Сегодня».
class PainCard extends StatelessWidget {
  const PainCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Store.I;
    final ask = painAsk(s.pains, DateTime.now());
    final act = s.pain.values.where((p) => p.active && p.level > 0).toList();
    final stop = act.any((p) => p.state == PainState.stop);
    return AppCard(
      onTap: () => showPainSheet(context, zone: ask.firstOrNull),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBox(Icons.healing_outlined),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Дневник боли', style: context.tt.titleMedium),
                    Text(
                      ask.isNotEmpty
                          ? 'Как сегодня: ${ask.map((z) => tr(cautionNames[z]!)).map((n) => n[0].toLowerCase() + n.substring(1)).join(', ')}? Оцените заново'
                          : act.isEmpty
                          ? 'Если что-то болит, отметьте. План снизит нагрузку на эту зону'
                          : 'План подстроен под отметки',
                      style: context.tt.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          for (final p in act) _ZoneRow(p),
          if (stop) ...[
            const SizedBox(height: 10),
            Text('Если за неделю не станет легче, покажитесь врачу.', style: context.tt.bodyMedium),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => openArticle(context, 'medical'), child: const Text('Когда к врачу')),
            ),
          ],
        ],
      ),
    );
  }
}

/// Раздел на экране «Прогресс»: графики по зонам.
class PainSection extends StatelessWidget {
  const PainSection({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (context, _) {
      final s = Store.I;
      final zones = [
        for (final z in painZones)
          if (s.pains.any((p) => p.zone == z && p.level > 0)) z,
      ];
      if (zones.isEmpty) return _empty(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          H('Дневник боли', action: 'Отметить', onAction: () => showPainSheet(context)),
          for (final z in zones) _zone(context, z),
          Text(
            'Правило взято из исследования боли в ахилловом сухожилии. Для других зон это ориентир, а не диагноз.',
            style: context.tt.bodySmall,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => openArticle(context, 'painscale'),
              child: const Text('Как это работает'),
            ),
          ),
        ],
      );
    },
  );

  /// Пустое состояние: объясняет дневник и ведёт к отметке боли.
  Widget _empty(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const H('Дневник боли'),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Если что-то болит, отметьте. План снизит нагрузку на эту зону', style: context.tt.bodyMedium),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => showPainSheet(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Отметить боль'),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _zone(BuildContext context, String z) {
    final s = Store.I;
    var l = s.pains.where((p) => p.zone == z).toList()..sort((a, b) => a.date.compareTo(b.date));
    if (l.length > 30) l = l.sublist(l.length - 30);
    return AppCard(
      onTap: () => showPainSheet(context, zone: z),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ZoneRow(s.pain[z]!),
          if (l.length > 1) ...[
            const SizedBox(height: 12),
            Trend(
              [for (final p in l) p.level.toDouble()],
              dots: [for (final p in l) painLevelColor(context, p.level)],
              lo: 0,
              hi: 10,
              height: 90,
            ),
          ],
        ],
      ),
    );
  }
}
