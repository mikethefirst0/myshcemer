part of 'routines.dart';

const _goalIcons = {
  'weak': Icons.my_location,
  'full': Icons.accessibility_new,
  'posture': Icons.straighten,
  'core': Icons.sports_gymnastics,
  'knees': Icons.airline_seat_legroom_extra,
  'run': Icons.directions_run,
  'feet': Icons.directions_walk,
  'shoulder': Icons.sports_handball,
  'arms': Icons.back_hand_outlined,
  'desk': Icons.chair_alt_outlined,
  'bus': Icons.directions_bus_outlined,
};

/// Создание: время и цель сверху, готовый состав виден сразу.
class CreateRoutineScreen extends StatefulWidget {
  const CreateRoutineScreen({super.key});
  @override
  State<CreateRoutineScreen> createState() => _CreateRoutineScreenState();
}

class _CreateRoutineScreenState extends State<CreateRoutineScreen> {
  late Goal _g = Store.I.planner.weak.isEmpty ? goals[1] : goals[0];
  int _m = 20, _seed = 0;

  @override
  Widget build(BuildContext context) {
    final p = Store.I.planner;
    final l = p.build(_g, _m, seed: _seed);
    final gs = [
      for (final g in goals)
        if (g.id != 'weak' || p.weak.isNotEmpty) g,
    ];
    return StagePage(
      title: 'Новый комплекс',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => RoutineScreen(Store.I.addRoutine('Мой комплекс', []))),
          ),
          child: const Text('С нуля'),
        ),
        const SizedBox(width: 8),
      ],
      stage: _Coverage(l),
      bottomBar: BottomPanel(
        child: Row(
          children: [
            IconButton.outlined(
              tooltip: tr('Другие упражнения'),
              constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
              onPressed: l.isEmpty ? null : () => setState(() => _seed++),
              icon: const Icon(Icons.shuffle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: l.isEmpty
                    ? null
                    : () {
                        final r = Store.I.addRoutine(_g.name, l.map(routineItem).toList());
                        Navigator.of(context)
                            .pushReplacement(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
                      },
                child: const Text('Создать'),
              ),
            ),
          ],
        ),
      ),
      children: [
        Text('Сколько времени', style: context.tt.titleLarge),
        const SizedBox(height: 10),
        Group(
          options: const {5: '5 мин', 10: '10 мин', 20: '20 мин', 30: '30 мин'},
          value: _m,
          onChanged: (v) => setState(() => _m = v),
        ),
        const H('Для чего'),
        LayoutBuilder(
          builder: (context, c) {
            final k = MediaQuery.textScalerOf(context).scale(10) / 10;
            final n = math.max(2, c.maxWidth ~/ (170 * k));
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final g in gs)
                  SizedBox(
                    width: (c.maxWidth - 10 * (n - 1)) / n,
                    child: _GoalTile(g, g.id == _g.id, () => setState(() => _g = g)),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        const H('Что получится'),
        if (l.isEmpty)
          Text(
            'По вашим ограничениям ничего не нашлось. Выберите другую цель или соберите комплекс с нуля.',
            style: context.tt.bodyMedium,
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [for (final i in l) PlanRow(i)]),
          ),
        Text('Состав, подходы и порядок меняются на следующем экране.', style: context.tt.bodySmall),
      ],
    );
  }
}

class _GoalTile extends StatelessWidget {
  final Goal g;
  final bool on;
  final VoidCallback onTap;
  const _GoalTile(this.g, this.on, this.onTap);
  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    button: true,
    child: SpringBuilder(
      value: on ? 1 : 0,
      builder: (context, v, _) {
        final t = v.clamp(0.0, 1.0);
        final fg = Color.lerp(context.cs.onSurface, context.cs.onPrimary, t)!;
        return Material(
          color: Color.lerp(context.cs.surfaceContainerLowest, context.cs.primary, t),
          borderRadius: BorderRadius.circular((16 + 12 * v).clamp(10, 34)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              tick();
              onTap();
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_goalIcons[g.id], color: fg, size: 24),
                  const SizedBox(height: 8),
                  Text(g.name, style: context.tt.titleSmall?.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Карта охвата: какие мышцы получат нагрузку, сколько времени и подходов.
class _Coverage extends StatelessWidget {
  final List<PlanItem> l;
  const _Coverage(this.l);
  @override
  Widget build(BuildContext context) {
    final main = {for (final i in l) ...i.ex.primary}, extra = {for (final i in l) ...i.ex.secondary};
    final kcal = l.fold(0.0, (a, i) => a + i.kcal(Store.I.profile.weight));
    final sets = l.fold(0, (a, i) => a + i.sets);
    Widget stat(String v, String t) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Roll(
              v,
              style: context.tt.titleLarge?.copyWith(fontSize: 23, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(t, style: context.tt.bodySmall),
          ),
        ],
      ),
    );
    return Narrow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          children: [
            BodyMap(height: context.wide ? 300 : 226, colorOf: BodyMap.load(context, main, extra)),
            const SizedBox(height: 12),
            Row(
              children: [
                stat('${l.isEmpty ? 0 : _min(l)}', 'мин'),
                stat('$sets', plural(sets, 'подход', 'подхода', 'подходов').split(' ').last),
                stat(l.isEmpty ? '0' : kcalRange(kcal).replaceAll(' ккал', ''), 'ккал'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

