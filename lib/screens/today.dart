import 'package:material_ui/material_ui.dart';
import '../data/content.dart';
import '../logic/models.dart';
import '../logic/planner.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import 'exercise.dart';
import 'player.dart';
import 'settings.dart';
import 'shell.dart';
import 'test_run.dart';

List<String> quickQueue() => [
      for (final t in Content.I.tests.values)
        if (t.quick) t.id,
    ];

/// Старт за четверть часа: по одному тесту на каждую большую зону.
const expressQueue = ['t_dnf', 't_lowtrap', 't_pec', 't_tva', 't_gmax', 'f_chair', 't_gastroc'];
int minutesOf(Iterable<String> ids) => ids.fold(0.0, (a, i) => a + Content.I.tests[i]!.minutes).ceil();

String kcalRange(double k) {
  int r(double v) => v < 20 ? v.round() : (v / 5).round() * 5;
  return '${r(k * .75)}–${r(k * 1.25)} ккал';
}

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.I;
    final items = s.todaySession;
    final weak = s.planner.weak;
    final ph = phaseOf(s.week);
    final sec = items.fold(0, (a, i) => a + i.seconds);
    final kcal = items.fold(0.0, (a, i) => a + i.kcal(s.profile.weight));
    final q = quickQueue();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Сегодня'),
        actions: [
          IconButton(
              tooltip: 'Настройки',
              onPressed: () => go(context, const SettingsScreen()),
              icon: const Icon(Icons.settings_outlined)),
          const SizedBox(width: 6),
        ],
      ),
      body: PageBody(children: [
        if (s.saveFailed)
          const Warn(['Данные не сохраняются: хранилище недоступно. После закрытия результаты пропадут.']),
        if (s.lastScreening == null)
          _call(
              context,
              'Проверьте мышцы',
              'После тестов план учтёт ваши слабые места. Пока он общий. Короткая проверка охватывает основные зоны, полная добавляет мелкие мышцы и разницу сторон.',
              q)
        else if (s.retestDue)
          _call(context, 'Пора проверить прогресс',
              'С прошлой проверки прошло четыре недели. План перестроится по новым результатам.', q),
        H(s.doneToday ? 'Следующая тренировка' : 'Тренировка на сегодня'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Неделя ${s.week}. ${ph.name}', style: context.tt.titleMedium),
                const SizedBox(height: 4),
                Text(ph.about, style: context.tt.bodySmall),
                const SizedBox(height: 12),
                Wrap(spacing: 16, runSpacing: 8, children: [
                  Meta(Icons.schedule, '${(sec / 60).round()} мин'),
                  Meta(Icons.local_fire_department_outlined, kcalRange(kcal)),
                  Meta(Icons.check_circle_outline, 'За неделю ${s.weekProgramDone} из ${s.profile.days}'),
                ]),
                if (s.doneToday) ...[
                  const SizedBox(height: 10),
                  Text('Сегодня силовая уже сделана. Тем же мышцам нужен день отдыха, а ходьба подойдёт.',
                      style: context.tt.bodySmall),
                ],
              ]),
            ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'По вашим ограничениям подходящих упражнений не нашлось. Измените инвентарь или зоны в настройках.'),
              ),
            for (final i in items) PlanRow(i),
            if (items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: s.doneToday
                      ? OutlinedButton(onPressed: () => _start(context, items), child: const Text('Сделать ещё одну'))
                      : FilledButton.icon(
                          onPressed: () => _start(context, items),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Начать тренировку')),
                ),
              ),
          ]),
        ),
        const H('Короткие подборки'),
        for (final (ctx, name, text, icon, m) in const [
          ('desk', 'За рабочим столом', 'Сидя и рядом со стулом', Icons.chair_alt_outlined, 5),
          ('bus', 'В транспорте', 'Незаметно, сидя или стоя', Icons.directions_bus_outlined, 5),
          ('walk', 'На ходу', 'Упражнения внутри прогулки', Icons.directions_walk, 10),
        ])
          AppCard(
            onTap: () => go(context, QuickScreen(ctx, name, m)),
            child: Row(children: [
              Icon(icon, size: 28, color: context.cs.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: context.tt.titleMedium),
                  Text('$text, $m мин', style: context.tt.bodySmall),
                ]),
              ),
              Icon(Icons.chevron_right, color: context.cs.onSurfaceVariant),
            ]),
          ),
        const H('Ходьба и бег'),
        AppCard(
          onTap: () => showWalkSheet(context),
          child: Row(children: [
            Icon(Icons.add_circle_outline, size: 28, color: context.cs.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Записать прогулку или пробежку', style: context.tt.titleMedium),
                Text(_walkText(s), style: context.tt.bodySmall),
              ]),
            ),
          ]),
        ),
        if (weak.isNotEmpty) ...[
          H('На что нацелен план', action: 'Карта мышц', onAction: () => Shell.of(context).tab(1)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in weak.take(8)) Tag(Content.I.mName(m), onTap: () => go(context, MuscleScreen(m))),
          ]),
        ],
      ]),
    );
  }

  Widget _call(BuildContext context, String title, String text, List<String> q) => AppCard(
        color: context.cs.primaryContainer,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: context.tt.titleLarge),
          const SizedBox(height: 6),
          Text(text, style: context.tt.bodyMedium),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton(
                onPressed: () => go(context, const TestRun(expressQueue)),
                child: Text('Короткая, ${minutesOf(expressQueue)} мин')),
            OutlinedButton(
                onPressed: () => go(context, TestRun(q)), child: Text('Полная, ${minutesOf(q)} мин')),
          ]),
        ]),
      );

  static String _walkText(Store s) {
    final w = s.thisWeek.where((w) => w.kind == 'walk').fold(0, (a, w) => a + w.seconds) ~/ 60;
    return w == 0
        ? 'Ориентир ВОЗ: от 150 минут умеренной нагрузки в неделю'
        : 'За эту неделю $w мин. Ориентир ВОЗ: от 150';
  }

  static void _start(BuildContext c, List<PlanItem> items) =>
      go(c, Player(items: items, title: 'Тренировка, неделя ${Store.I.week}', kind: 'program'));
}

class PlanRow extends StatelessWidget {
  final PlanItem i;
  const PlanRow(this.i, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => go(context, ExerciseScreen(i.ex.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          child: Row(children: [
            AnimThumb(i.ex.anim, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.ex.name, style: context.tt.titleSmall),
                const SizedBox(height: 2),
                Text(i.doseText, style: context.tt.labelMedium),
                Text(i.why, style: context.tt.bodySmall),
              ]),
            ),
          ]),
        ),
      );
}

class QuickScreen extends StatefulWidget {
  final String ctx, name;
  final int minutes;
  const QuickScreen(this.ctx, this.name, this.minutes, {super.key});
  @override
  State<QuickScreen> createState() => _QuickScreenState();
}

class _QuickScreenState extends State<QuickScreen> {
  late int _m = widget.minutes;
  int _seed = DateTime.now().day;

  static const tips = {
    'desk': 'Вставайте каждые 20–30 минут хотя бы на пару минут. Короткие перерывы важнее идеальной позы.',
    'bus': 'Стоя держитесь за поручень. За рулём упражнения не выполняйте, даже в пробке.',
    'walk': 'Выберите ровный участок без машин. В экран смотрите только на остановке.',
  };

  @override
  Widget build(BuildContext context) {
    final items = Store.I.planner.quick(widget.ctx, _m, _seed);
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: PageBody(children: [
        Bullet(tips[widget.ctx]!, icon: Icons.info_outline, color: context.cs.primary),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Pick(
                options: const {3: '3 мин', 5: '5 мин', 10: '10 мин'},
                value: _m,
                onChanged: (v) => setState(() => _m = v)),
          ),
          IconButton.outlined(
              tooltip: 'Другие упражнения', onPressed: () => setState(() => _seed++), icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Text('По вашим ограничениям ничего не нашлось.')),
            for (final i in items) PlanRow(i),
          ]),
        ),
        if (items.isNotEmpty)
          FilledButton.icon(
            onPressed: () => go(context, Player(items: items, title: widget.name, kind: 'quick')),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Начать'),
          ),
      ]),
    );
  }
}

const walkKinds = {
  'Спокойная ходьба': 2.8,
  'Обычная ходьба, 5 км/ч': 3.8,
  'Быстрая ходьба, 6 км/ч': 4.8,
  'Лёгкий бег, 8 км/ч': 8.5,
  'Бег, 9–10 км/ч': 9.3,
};

void showWalkSheet(BuildContext context) {
  var kind = walkKinds.keys.elementAt(1);
  var min = 30.0;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final kcal = walkKinds[kind]! * Store.I.profile.weight * min / 60;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Ходьба или бег', style: c.tt.titleLarge),
            const SizedBox(height: 14),
            Pick(options: {for (final k in walkKinds.keys) k: k}, value: kind, onChanged: (v) => set(() => kind = v)),
            const SizedBox(height: 14),
            Text('${min.round()} мин, примерно ${kcalRange(kcal)}', style: c.tt.titleMedium),
            Slider(value: min, min: 5, max: 180, divisions: 35, onChanged: (v) => set(() => min = v)),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Store.I.addWorkout(Workout(DateTime.now(), kind, 'walk', min.round() * 60, kcal, []));
                  Navigator.pop(c);
                  toast(context, 'Записано');
                },
                child: const Text('Записать'),
              ),
            ),
          ]),
        ),
      );
    }),
  );
}
