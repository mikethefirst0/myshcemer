import '../ui.dart';

import '../data/content.dart';
import '../logic/scoring.dart';
import '../logic/store.dart';
import '../widgets/body_map.dart';
import '../widgets/common.dart';
import '../widgets/safety.dart';
import 'exercise.dart';
import 'test_run.dart';
import 'today.dart';

class TestsScreen extends StatefulWidget {
  const TestsScreen({super.key});
  @override
  State<TestsScreen> createState() => _TestsScreenState();
}

class _TestsScreenState extends State<TestsScreen> {
  String _region = '';

  @override
  Widget build(BuildContext context) {
    final c = Content.I, st = Store.I.state;
    final blocked = Store.I.redFlags;
    final known = st.values.where((x) => x.status != Status.none).length;
    final regions = _region.isEmpty ? regionNames.keys.toList() : [_region];
    return StagePage(
      title: 'Тест мышц',
      stage: Builder(
        builder: (dark) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            children: [
              BodyMap(
                height: context.wide ? 460 : 400,
                colorOf: (ms) => BodyMap.worst(dark, ms, st),
                onTap: (ms) => _zone(context, ms),
              ),
              const SizedBox(height: 14),
              if (known > 0) ...[const Legend(), const SizedBox(height: 10)],
              Text(
                known == 0
                    ? 'Нажмите на зону, чтобы увидеть её мышцы'
                    : 'Есть данные по $known из ${c.muscles.length} мышц. Цвет зоны задаёт самая слабая мышца в ней.',
                textAlign: TextAlign.center,
                style: dark.tt.bodySmall,
              ),
            ],
          ),
        ),
      ),
      children: [
        if (blocked) const SafetyBanner(),
        const CheckButtons(),
        const SizedBox(height: 12),
        const Warn([
          'Тест проверяет движение, в котором мышца главная. Соседние мышцы тоже работают, поэтому результат указывает на слабое звено, а не ставит диагноз.',
          'Прекратите тест при боли сильнее 3 из 10, онемении или головокружении.',
        ]),
        const H('Прицельная проверка'),
        Pick(options: {'': 'Все', ...regionNames}, value: _region, onChanged: (v) => setState(() => _region = v)),
        for (final r in regions) ...[
          H(
            regionNames[r]!,
            action: blocked ? null : 'Тесты зоны',
            onAction: blocked
                ? null
                : () {
                    final ids = [
                      for (final t in c.tests.values)
                        if (c.muscles[t.muscles.first]!.region == r) t.id,
                    ];
                    startGuarded(context, () => go(context, TestRun(ids)));
                  },
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final m in c.muscles.values.where((m) => m.region == r)) MuscleRow(m)]),
          ),
        ],
      ],
    );
  }

  void _zone(BuildContext context, List<Muscle> ms) => ms.length == 1
      ? go(context, MuscleScreen(ms.first.id))
      : showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          constraints: const BoxConstraints(maxWidth: 560),
          builder: (c) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('Мышцы этой зоны', style: c.tt.titleLarge),
                  ),
                  for (final m in ms)
                    MuscleRow(
                      m,
                      onTap: () {
                        Navigator.pop(c);
                        go(context, MuscleScreen(m.id));
                      },
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        );
}

class MuscleRow extends StatelessWidget {
  final Muscle m;
  final VoidCallback? onTap;
  const MuscleRow(this.m, {super.key, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap ?? () => go(context, MuscleScreen(m.id)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name, style: context.tt.titleSmall),
                const SizedBox(height: 3),
                StatusLabel(Store.I.state[m.id]!.status),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.cs.onSurfaceVariant),
        ],
      ),
    ),
  );
}
