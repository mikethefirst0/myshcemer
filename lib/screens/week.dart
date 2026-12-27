import 'dart:math' as math;

import '../ui.dart';

import '../logic/models.dart';
import '../logic/routines.dart';
import '../logic/store.dart';
import '../palette.dart';
import '../widgets/body_map.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'routines.dart';

String _days(int n) => plural(n, 'день', 'дня', 'дней');

int _minutes(Routine r) => (secondsOf(Store.I.planner.plan(r)) / 60).round();

/// Неделя одним взглядом: столбик на каждый день, высота показывает минуты.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key});
  @override
  Widget build(BuildContext context) {
    final rs = Store.I.routines.where((r) => r.items.isNotEmpty).toList();
    final mins = [for (var d = 1; d <= 7; d++) rs.where((r) => r.days.contains(d)).fold(0, (a, r) => a + _minutes(r))];
    final n = mins.where((m) => m > 0).length, top = math.max(30, mins.reduce(math.max));
    final low = weekLoad(Store.I.planner, rs).where((g) => g.days < 2).toList();
    final text = n == 0
        ? 'Расставьте комплексы по дням недели'
        : low.isEmpty
        ? 'Все крупные мышцы работают два раза в неделю или чаще'
        : low.length > 3
        ? 'Реже двух раз в неделю: ${plural(low.length, 'группа', 'группы', 'групп')} мышц'
        : 'Реже двух раз в неделю: ${low.map((g) => g.name.toLowerCase()).join(', ')}';
    return AppCard(
      onTap: () => go(context, const WeekScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  n == 0 ? 'Моя неделя' : 'Моя неделя: ${_days(n)}, ${mins.fold(0, (a, b) => a + b)} мин',
                  style: context.tt.titleMedium,
                ),
              ),
              Icon(Icons.chevron_right, color: context.cs.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var d = 1; d <= 7; d++)
                Expanded(
                  child: Semantics(
                    label: '${tr(weekDays[d - 1])}: ${tr(mins[d - 1] == 0 ? 'отдых' : '${mins[d - 1]} мин')}',
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        SpringBuilder(
                          value: mins[d - 1] / top,
                          builder: (context, v, _) => Container(
                            height: math.max(6, 44 * v),
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(
                              color: mins[d - 1] > 0 ? context.cs.primary : context.cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          child: Text(
                            weekDays[d - 1],
                            style: DateTime.now().weekday == d
                                ? context.tt.labelLarge?.copyWith(fontWeight: FontWeight.w700)
                                : context.tt.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(text, style: context.tt.bodySmall),
        ],
      ),
    );
  }
}

/// Расписание и охват мышц за неделю.
class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (c, _) => _build(c));

  Widget _build(BuildContext context) {
    final s = Store.I, p = s.planner;
    final rs = s.routines.where((r) => r.items.isNotEmpty).toList();
    final load = weekLoad(p, rs), low = load.where((g) => g.days < 2).toList();
    return StagePage(
      title: 'Моя неделя',
      stage: _WeekMap(muscleDays(p, rs)),
      bottomBar: low.isEmpty
          ? null
          : BottomPanel(
              child: FilledButton.icon(
                onPressed: () {
                  final r = s.addRoutine(low.length > 4 ? 'Всё тело' : 'Недостающие мышцы', fillWeek(p, low));
                  r.days = freeDays(rs);
                  s.changed();
                  go(context, RoutineScreen(r));
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Собрать недостающее'),
              ),
            ),
      children: [
        Text('По дням', style: context.tt.titleLarge),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [for (var d = 1; d <= 7; d++) _day(context, d, rs)]),
        ),
        const H('Крупные мышцы'),
        AppCard(
          child: Column(
            children: [
              for (final (i, g) in load.indexed) ...[if (i > 0) const SizedBox(height: 14), _group(context, g)],
            ],
          ),
        ),
        Text(
          'ACSM (2026) советует нагружать крупные мышцы не реже двух раз в неделю, для силы по 2–3 подхода. '
          'Вспомогательная работа мышцы здесь считается за половину подхода: это приблизительная оценка. '
          '«Тренировка дня» в расчёт не входит, у неё нет закреплённых дней.',
          style: context.tt.bodySmall,
        ),
      ],
    );
  }

  Widget _day(BuildContext context, int d, List<Routine> rs) {
    final l = rs.where((r) => r.days.contains(d)).toList();
    final today = DateTime.now().weekday == d;
    return InkWell(
      onTap: rs.isEmpty ? null : () => _pick(context, d),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 40,
              padding: const EdgeInsets.all(4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: l.isEmpty ? context.cs.surfaceContainerHigh : context.cs.primary,
                borderRadius: BorderRadius.circular(l.isEmpty ? 12 : 20),
              ),
              child: FittedBox(
                child: Text(
                  weekDays[d - 1],
                  style: context.tt.titleSmall?.copyWith(color: l.isEmpty ? null : context.cs.onPrimary),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.isEmpty ? 'Отдых' : l.map((r) => r.name).join(', '),
                    style: l.isEmpty ? context.tt.bodyMedium : context.tt.titleSmall,
                  ),
                  if (l.isNotEmpty || today)
                    Text(
                      [
                        if (today) 'Сегодня',
                        if (l.isNotEmpty) '${l.fold(0, (a, r) => a + _minutes(r))} мин',
                      ].join(', '),
                      style: context.tt.bodySmall,
                    ),
                ],
              ),
            ),
            if (rs.isNotEmpty) Icon(Icons.edit_outlined, size: 20, color: context.cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _group(BuildContext context, GroupLoad g) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(g.name, style: context.tt.titleSmall),
            Text(
              g.days == 0
                  ? 'Нет нагрузки'
                  : '${_days(g.days)}, около ${plural(math.max(1, g.sets.round()), 'подхода', 'подходов', 'подходов')}',
              style: context.tt.bodySmall,
            ),
          ],
        ),
      ),
      const SizedBox(width: 12),
      for (var i = 0; i < 2; i++)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: SpringBuilder(
            value: g.days > i ? 1 : 0,
            builder: (context, v, _) => Container(
              width: 26,
              height: 12,
              decoration: BoxDecoration(
                color: Color.lerp(context.cs.surfaceContainerHighest, context.cs.primary, v.clamp(0, 1)),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
    ],
  );

  void _pick(BuildContext context, int d) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _DaySheet(d),
  );
}

/// Расписание на один день недели. Снекбар отмены не виден над открытым листом,
/// поэтому отмена живёт внутри листа и относится только к последнему изменению.
class _DaySheet extends StatefulWidget {
  final int d;
  const _DaySheet(this.d);

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  String? _undoText;
  VoidCallback? _undo;

  int get d => widget.d;

  void _offerUndo(String text, VoidCallback restore) => setState(() {
    _undoText = text;
    _undo = restore;
  });

  void _restore() {
    final f = _undo;
    setState(() {
      _undoText = null;
      _undo = null;
    });
    f?.call();
  }

  void _toggle(Routine r, bool on) {
    final s = Store.I, day = _full[d - 1];
    if (on) {
      if (!r.days.add(d)) return;
      s.changed();
      _offerUndo('$day: комплекс «${r.name}» добавлен в расписание', () {
        if (s.routines.contains(r) && r.days.remove(d)) s.changed();
      });
      return;
    }
    if (!r.days.remove(d)) return;
    s.changed();
    _offerUndo('$day: комплекс «${r.name}» убран из расписания', () {
      if (s.routines.contains(r) && r.days.add(d)) s.changed();
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListenableBuilder(
      listenable: Store.I,
      builder: (c, _) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(_full[d - 1], style: c.tt.titleLarge),
          ),
          for (final r in Store.I.routines.where((r) => r.items.isNotEmpty))
            CheckboxListTile(
              title: Text(r.name, style: c.tt.titleSmall),
              subtitle: Text('${_minutes(r)} мин', style: c.tt.bodySmall),
              value: r.days.contains(d),
              onChanged: (v) {
                tick();
                _toggle(r, v ?? false);
              },
            ),
          if (_undoText != null)
            SheetUndoBar(text: _undoText!, onUndo: _restore, padding: const EdgeInsets.fromLTRB(8, 8, 8, 0)),
        ],
      ),
    ),
  );
}

const _full = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];

class _WeekMap extends StatelessWidget {
  final Map<String, int> days;
  const _WeekMap(this.days);
  @override
  Widget build(BuildContext context) => Narrow(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      child: Column(
        children: [
          BodyMap(
            height: context.wide ? 300 : 226,
            colorOf: (ms) {
              // Область красят крупные мышцы: глубокая соседка не должна выдавать себя за квадрицепс.
              final big = ms.where((m) => majors.values.any((g) => g.contains(m.id))).toList();
              final n = (big.isEmpty ? ms : big).fold(0, (a, m) => math.max(a, days[m.id] ?? 0));
              return n >= 2
                  ? Stage.muscle
                  : n == 1
                  ? Color.lerp(context.cs.surfaceContainerHighest, Stage.muscle, .42)
                  : null;
            },
          ),
          const SizedBox(height: 10),
          Text('Ярко: от 2 дней в неделю, бледно: 1 день', textAlign: TextAlign.center, style: context.tt.bodySmall),
        ],
      ),
    ),
  );
}
