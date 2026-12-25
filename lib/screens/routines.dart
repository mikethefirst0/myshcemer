import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';

import '../ui.dart';

import '../data/content.dart';
import '../host.dart';
import '../logic/models.dart';
import '../logic/planner.dart';
import '../logic/routines.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/body_map.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'exercise.dart';
import 'player.dart';
import 'today.dart';
import 'week.dart';

int _min(Iterable<PlanItem> l) => math.max(1, (secondsOf(l) / 60).round());
String _count(int n) => plural(n, 'упражнение', 'упражнения', 'упражнений');

void _undo(BuildContext c, String text, VoidCallback f) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: tr('Вернуть'), onPressed: f),
    ),
  );

/// Запуск комплекса. Упражнения на паузе из-за боли пропускаются.
void startRoutine(BuildContext context, Routine r) {
  final p = Store.I.planner;
  final all = p.plan(r), ok = all.where((i) => p.stopped(i.ex) == null).toList();
  if (ok.isEmpty) {
    toast(context, all.isEmpty ? 'Добавьте хотя бы одно упражнение' : 'Все упражнения на паузе из-за боли');
    return;
  }
  if (ok.length < all.length) toast(context, 'Пропустим из-за боли: ${_count(all.length - ok.length)}');
  go(context, Player(items: ok, title: r.name, kind: 'own', routine: r));
}

/// Сохранить готовую подборку как свой комплекс и сразу открыть её.
void saveAsRoutine(BuildContext context, String name, List<PlanItem> items) {
  final r = Store.I.addRoutine(name, items.map(routineItem).toList());
  go(context, RoutineScreen(r));
}

/// Раздел на экране «Сегодня».
class RoutinesSection extends StatelessWidget {
  const RoutinesSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Store.I, due = s.dueToday;
    final list = [...due, ...s.routines.where((r) => !due.contains(r))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        H(
          'Мои комплексы',
          action: list.isEmpty ? null : 'Создать',
          onAction: () => go(context, const CreateRoutineScreen()),
        ),
        if (list.isEmpty)
          AppCard(
            onTap: () => go(context, const CreateRoutineScreen()),
            child: Row(
              children: [
                const IconBox(Icons.add_rounded),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Собрать свой комплекс', style: context.tt.titleMedium),
                      Text('Выберите цель и время, остальное подберём', style: context.tt.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        for (final r in list) _RoutineCard(r, due: due.contains(r), key: ValueKey(r.id)),
        if (s.routines.any((r) => r.items.isNotEmpty)) const WeekCard(),
      ],
    );
  }
}

class _RoutineCard extends StatelessWidget {
  final Routine r;
  final bool due;
  const _RoutineCard(this.r, {super.key, required this.due});
  @override
  Widget build(BuildContext context) {
    final l = Store.I.planner.plan(r);
    final status = Store.I.routineDone(r)
        ? 'Сегодня сделан'
        : due
        ? (r.time == null ? 'По расписанию сегодня' : 'Сегодня в ${clock(r.time!)}')
        : r.days.isEmpty
        ? null
        : '${daysText(r.days)}${r.time == null ? '' : ', ${clock(r.time!)}'}';
    return AppCard(
      padding: const EdgeInsets.all(12),
      color: due ? context.cs.primaryContainer : null,
      onTap: () => go(context, RoutineScreen(r)),
      child: Row(
        children: [
          if (l.isEmpty) const IconBox(Icons.playlist_add, size: 72) else AnimThumb(l.first.ex.anim, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleMedium),
                const SizedBox(height: 2),
                Text(l.isEmpty ? 'Пока пусто' : '${_min(l)} мин, ${_count(l.length)}', style: context.tt.bodySmall),
                if (status != null) Text(status, style: context.tt.labelMedium),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (l.isNotEmpty)
            IconButton.filled(
              tooltip: tr('Начать «${r.name}»'),
              constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
              onPressed: () => startRoutine(context, r),
              icon: const Icon(Icons.play_arrow_rounded),
            ),
        ],
      ),
    );
  }
}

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

/// Просмотр и правка комплекса на одном экране. Сохраняется само.
class RoutineScreen extends StatefulWidget {
  final Routine r;
  const RoutineScreen(this.r, {super.key});
  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  late final _name = TextEditingController(text: r.name);
  RoutineItem? _open;
  Routine get r => widget.r;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(VoidCallback f) {
    setState(f);
    Store.I.changed();
  }

  Future<void> _add() async {
    final ids = await go<List<String>>(context, PickerScreen(have: r.items.map((i) => i.ex).toSet()));
    if (ids == null || ids.isEmpty || !mounted) return;
    final p = Store.I.planner;
    _edit(() => r.items.addAll([for (final id in ids) routineItem(p.item(Content.I.exercises[id]!, ''))]));
  }

  Future<void> _replace(RoutineItem i) async {
    final ids = await go<List<String>>(context, PickerScreen(instead: Content.I.exercises[i.ex]));
    if (ids == null || ids.isEmpty || !mounted) return;
    final n = routineItem(Store.I.planner.item(Content.I.exercises[ids.first]!, '', sets: i.sets));
    _edit(() {
      final at = r.items.indexOf(i);
      if (at >= 0) r.items[at] = n;
      _open = n;
    });
  }

  void _remove(RoutineItem i) {
    final at = r.items.indexOf(i);
    if (at < 0) return;
    _edit(() => r.items.removeAt(at));
    _undo(context, 'Упражнение убрано', () {
      r.items.insert(math.min(at, r.items.length), i);
      if (mounted) setState(() {});
      Store.I.changed();
    });
  }

  void _move(int a, int b) {
    if (b < 0 || b >= r.items.length || a == b) return;
    tick();
    _edit(() => r.items.insert(b, r.items.removeAt(a)));
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'copy':
        final n = Store.I.addRoutine('${r.name}, копия', [for (final i in r.items) i.copy()]);
        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RoutineScreen(n)));
      case 'text':
        try {
          await Clipboard.setData(ClipboardData(text: routineText(Store.I.planner, r)));
          if (mounted) toast(context, 'Скопировано');
        } catch (_) {
          if (mounted) toast(context, 'Буфер обмена недоступен');
        }
      case 'del':
        final at = Store.I.routines.indexOf(r);
        final messenger = context;
        _undo(messenger, 'Комплекс «${r.name}» удалён', () {
          Store.I.routines.insert(math.min(math.max(0, at), Store.I.routines.length), r);
          Store.I.changed();
        });
        Navigator.pop(context);
        Store.I.removeRoutine(r);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (done, _) {
      // Пустой черновик не нужен в списке.
      if (done && r.items.isEmpty) Future.microtask(() => Store.I.removeRoutine(r));
    },
    child: ListenableBuilder(listenable: Store.I, builder: (c, _) => _build(c)),
  );

  Widget _build(BuildContext context) {
    final p = Store.I.planner, l = p.plan(r);
    return StagePage(
      title: 'Комплекс',
      actions: [
        PopupMenuButton<String>(
          tooltip: tr('Ещё'),
          onSelected: _menu,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'copy', child: Text('Дублировать')),
            PopupMenuItem(value: 'text', child: Text('Скопировать текстом')),
            PopupMenuItem(value: 'del', child: Text('Удалить')),
          ],
        ),
        const SizedBox(width: 6),
      ],
      stage: _Coverage(l),
      bottomBar: BottomPanel(
        child: Row(
          children: [
            Expanded(
              child: r.items.isEmpty
                  ? FilledButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Добавить упражнения'),
                    )
                  : FilledButton.icon(
                      onPressed: () => startRoutine(context, r),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Начать'),
                    ),
            ),
            if (r.items.isNotEmpty) ...[
              const SizedBox(width: 10),
              IconButton.outlined(
                tooltip: tr('Добавить упражнения'),
                constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
                onPressed: _add,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ],
        ),
      ),
      slivers: [
        if (l.isNotEmpty)
          SliverReorderableList(
            itemCount: l.length,
            onReorderStart: (_) => HapticFeedback.mediumImpact(),
            onReorderItem: _move,
            proxyDecorator: (w, _, a) => AnimatedBuilder(
              animation: a,
              builder: (_, w) => Transform.scale(
                scale: 1 + .03 * effects.transform(a.value),
                child: Material(type: MaterialType.transparency, child: w),
              ),
              child: w,
            ),
            itemBuilder: (context, i) => Narrow(key: ObjectKey(r.items[i]), child: _card(context, p, l[i], i)),
          ),
        SliverToBoxAdapter(child: Narrow(child: _tail(context))),
      ],
      children: [
        const SizedBox(height: 10),
        TextField(
          controller: _name,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          style: context.tt.titleLarge,
          decoration: InputDecoration(labelText: tr('Название'), counterText: '', suffixIcon: const Icon(Icons.edit)),
          onChanged: (v) => _edit(() => r.name = v.trim().isEmpty ? 'Мой комплекс' : v.trim()),
        ),
        const SizedBox(height: 16),
        Text('Дни недели', style: context.tt.titleSmall),
        const SizedBox(height: 8),
        _Days(r.days, (d) => _edit(() => r.days.contains(d) ? r.days.remove(d) : r.days.add(d))),
        const SizedBox(height: 4),
        AnimatedSize(
          duration: calm(context) ? const Duration(milliseconds: 1) : const Duration(milliseconds: 320),
          curve: effects,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              if (r.days.isNotEmpty && Host.android) _reminder(context),
              const SizedBox(width: double.infinity, height: 12),
              for (final h in routineHints(p, r)) _hint(context, h),
            ],
          ),
        ),
        if (l.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Добавьте упражнения из каталога. Подходы, повторы и отдых подставим, дальше их можно менять.',
              style: context.tt.bodyLarge,
            ),
          )
        else
          H(
            _count(l.length),
            action: listEquals(arrange(l), l) ? null : 'Упорядочить',
            onAction: () {
              final old = [...r.items];
              _edit(() => r.items = [for (final i in arrange(l)) i.src!]);
              _undo(context, 'Разминка первой, затем крупные мышцы, удержания в конце', () {
                r.items = old;
                if (mounted) setState(() {});
                Store.I.changed();
              });
            },
          ),
      ],
    );
  }

  Widget _reminder(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      onTap: _pickTime,
      leading: Icon(r.time == null ? Icons.notifications_none : Icons.notifications_active_outlined),
      title: Text(r.time == null ? 'Напоминать' : 'Напомним в ${clock(r.time!)}', style: context.tt.titleSmall),
      subtitle: Text(
        r.time == null ? 'В дни занятий, в выбранное время' : 'В отмеченные дни',
        style: context.tt.bodySmall,
      ),
      trailing: Switch(value: r.time != null, onChanged: (v) => v ? _pickTime() : _edit(() => r.time = null)),
    ),
  );

  Future<void> _pickTime() async {
    final t = await pickClock(context, r.time ?? 19 * 60, 'Когда напомнить');
    if (t == null || !mounted) return;
    final ok = await Host.askNotify();
    if (!mounted) return;
    if (!ok) return toast(context, 'Уведомления запрещены. Разрешите их в настройках телефона.');
    tick();
    _edit(() => r.time = t);
  }

  Widget _hint(BuildContext context, Hint h) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    decoration: BoxDecoration(color: context.cs.secondaryContainer, borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        Icon(Icons.lightbulb_outline, color: context.cs.onSecondaryContainer),
        const SizedBox(width: 12),
        Expanded(
          child: Text(h.text, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSecondaryContainer)),
        ),
        if (h.action != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.cs.onSecondaryContainer),
            onPressed: () => _edit(h.fix!),
            child: Text(h.action!),
          )
        else
          const SizedBox(width: 6),
      ],
    ),
  );

  Widget _tail(BuildContext context) => r.items.isEmpty
      ? const SizedBox()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Добавить упражнения'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text('Менять нагрузку по отзывам', style: context.tt.titleSmall),
              subtitle: Text(
                'Легко: повторов станет больше. Тяжело: меньше. При боли упражнение встанет на паузу в любом случае.',
                style: context.tt.bodySmall,
              ),
              value: r.auto,
              onChanged: (v) => _edit(() => r.auto = v),
            ),
          ],
        );

  Widget _card(BuildContext context, Planner p, PlanItem i, int n) {
    final it = i.src!, e = i.ex, open = _open == it;
    final stop = p.stopped(e);
    return Dismissible(
      key: ObjectKey(it),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _remove(it),
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.only(right: 24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(color: context.cs.errorContainer, borderRadius: BorderRadius.circular(22)),
        child: Icon(Icons.delete_outline, color: context.cs.onErrorContainer),
      ),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => setState(() => _open = open ? null : it),
        child: Column(
          children: [
            Row(
              children: [
                ReorderableDragStartListener(
                  index: n,
                  child: Semantics(
                    label: tr('Перетащить'),
                    child: Container(
                      width: 40,
                      height: 88,
                      color: Colors.transparent,
                      child: Icon(Icons.drag_indicator, color: context.cs.onSurfaceVariant),
                    ),
                  ),
                ),
                AnimThumb(e.anim, size: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
                        const SizedBox(height: 2),
                        Text(i.doseText, style: context.tt.labelMedium),
                        Text(
                          stop ?? (i.rest == 0 ? 'Без отдыха' : 'Отдых ${i.rest} с'),
                          style: context.tt.bodySmall?.copyWith(color: stop == null ? null : context.cs.error),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: SpringBuilder(
                    value: open ? .5 : 0,
                    builder: (_, v, w) => Transform.rotate(angle: v * 2 * math.pi, child: w),
                    child: Icon(Icons.expand_more, color: context.cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: calm(context) ? const Duration(milliseconds: 1) : const Duration(milliseconds: 340),
              curve: effects,
              alignment: Alignment.topCenter,
              child: open ? _details(context, i, n) : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context, PlanItem i, int n) {
    final it = i.src!, e = i.ex, sec = e.dose.sec;
    final step = sec ? (it.target >= 120 ? 30 : 5) : 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 10, 10),
      child: Column(
        children: [
          _Stepper(
            'Подходы',
            '${it.sets}',
            it.sets > 1 ? () => _edit(() => it.sets--) : null,
            it.sets < 10 ? () => _edit(() => it.sets++) : null,
          ),
          _Stepper(
            '${sec ? 'Время' : 'Повторы'}${e.dose.two ? ' на сторону' : ''}',
            sec
                ? (it.target >= 60 ? '${it.target ~/ 60}:${'${it.target % 60}'.padLeft(2, '0')}' : '${it.target} с')
                : '${it.target}',
            it.target > (sec ? 5 : 1)
                ? () => _edit(() => it.target = math.max(sec ? 5 : 1, it.target - (sec && it.target <= 120 ? 5 : step)))
                : null,
            it.target < (sec ? 3600 : 100) ? () => _edit(() => it.target += step) : null,
          ),
          _Stepper(
            'Отдых',
            '${it.rest} с',
            it.rest > 0 ? () => _edit(() => it.rest = math.max(0, it.rest - 5)) : null,
            it.rest < 300 ? () => _edit(() => it.rest += 5) : null,
          ),
          if (e.eq == 'db' || it.kg > 0)
            _Stepper(
              'Вес',
              '${fmt(it.kg)} кг',
              it.kg > 0 ? () => _edit(() => it.kg -= .5) : null,
              it.kg < 200 ? () => _edit(() => it.kg += .5) : null,
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  children: [
                    TextButton(onPressed: () => _replace(it), child: const Text('Заменить')),
                    TextButton(onPressed: () => go(context, ExerciseScreen(e.id)), child: const Text('Подробнее')),
                  ],
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: tr('Ещё'),
                onSelected: (f) => f(),
                itemBuilder: (_) => [
                  if (n > 0) PopupMenuItem(value: () => _move(n, n - 1), child: const Text('Выше')),
                  if (n < r.items.length - 1) PopupMenuItem(value: () => _move(n, n + 1), child: const Text('Ниже')),
                  PopupMenuItem(
                    value: () => _edit(() => r.items.insert(n + 1, it.copy())),
                    child: const Text('Дублировать'),
                  ),
                  PopupMenuItem(value: () => _remove(it), child: const Text('Удалить')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final String label, value;
  final VoidCallback? less, more;
  const _Stepper(this.label, this.value, this.less, this.more);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.tt.bodyLarge)),
        HoldButton(Icons.remove, '$label: меньше', less),
        SizedBox(
          width: 82,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Roll(
                value,
                style: context.tt.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
        ),
        HoldButton(Icons.add, '$label: больше', more),
      ],
    ),
  );
}

class _Days extends StatelessWidget {
  final Set<int> days;
  final ValueChanged<int> onTap;
  const _Days(this.days, this.onTap);
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var d = 1; d <= 7; d++)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Semantics(
              button: true,
              selected: days.contains(d),
              child: SpringBuilder(
                value: days.contains(d) ? 1 : 0,
                builder: (context, v, _) {
                  final t = v.clamp(0.0, 1.0);
                  return Material(
                    color: Color.lerp(context.cs.surfaceContainerHigh, context.cs.primary, t),
                    borderRadius: BorderRadius.circular((12 + 12 * v).clamp(8, 28)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        tick();
                        onTap(d);
                      },
                      child: SizedBox(
                        height: 48,
                        child: Center(
                          child: FittedBox(
                            child: Text(
                              weekDays[d - 1],
                              style: context.tt.titleSmall?.copyWith(
                                color: Color.lerp(context.cs.onSurface, context.cs.onPrimary, t),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
    ],
  );
}

/// Выбор упражнений. instead: замена одного, тогда выбор срабатывает по нажатию.
class PickerScreen extends StatefulWidget {
  final Set<String> have;
  final Exercise? instead;
  const PickerScreen({super.key, this.have = const {}, this.instead});
  @override
  State<PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends State<PickerScreen> {
  final _tc = TextEditingController();
  final _sel = <String>[];
  String _q = '', _region = '', _ctx = '';
  bool _gear = true;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  static String _n(String s) => s.toLowerCase().replaceAll('ё', 'е');

  List<Exercise> get _list {
    final c = Content.I, q = _n(_q.trim()), eq = Store.I.profile.equipment, x = widget.instead;
    final l = c.exercises.values.where((e) {
      if (e.id == x?.id) return false;
      if (_gear && e.eq != 'none' && !eq.contains(e.eq)) return false;
      if (_ctx.isNotEmpty && !e.ctx.contains(_ctx)) return false;
      if (_region.isNotEmpty && !e.primary.any((m) => c.muscles[m]!.region == _region)) return false;
      return q.isEmpty || _n('${e.name} ${[...e.primary, ...e.secondary].map(c.mName).join(' ')}').contains(q);
    }).toList();
    if (x == null) return l;
    // Для замены сначала идут варианты легче и сложнее, затем те же мышцы.
    int near(Exercise e) => e.id == x.easier || e.id == x.harder
        ? 0
        : e.primary.first == x.primary.first
        ? 1
        : e.primary.any(x.primary.contains)
        ? 2
        : 3;
    final idx = {for (final (i, e) in l.indexed) e.id: i};
    return l..sort((a, b) => near(a) != near(b) ? near(a) - near(b) : idx[a.id]! - idx[b.id]!);
  }

  @override
  Widget build(BuildContext context) {
    final l = _list, x = widget.instead;
    return Scaffold(
      appBar: AppBar(title: Text(x == null ? 'Упражнения' : 'Чем заменить')),
      bottomNavigationBar: x != null
          ? null
          : BottomPanel(
              child: FilledButton(
                onPressed: _sel.isEmpty ? null : () => Navigator.pop(context, _sel),
                child: Text(_sel.isEmpty ? 'Ничего не выбрано' : 'Добавить ${_sel.length}'),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Narrow(
              child: TextField(
                controller: _tc,
                onChanged: (v) => setState(() => _q = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: tr('Название или мышца'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('Очистить'),
                          onPressed: () => setState(() {
                            _q = '';
                            _tc.clear();
                          }),
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ),
          ),
          _chips([
            for (final e in {'': 'Все зоны', ...regionNames}.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: _region == e.key,
                onSelected: (_) => setState(() => _region = e.key),
              ),
          ]),
          _chips([
            FilterChip(
              label: const Text('Мой инвентарь'),
              selected: _gear,
              onSelected: (v) => setState(() => _gear = v),
            ),
            for (final e in contextNames.entries)
              FilterChip(
                label: Text(e.value),
                selected: _ctx == e.key,
                onSelected: (v) => setState(() => _ctx = v ? e.key : ''),
              ),
          ]),
          Expanded(
            child: l.isEmpty
                ? Center(child: Text('Ничего не нашлось. Уберите часть фильтров.', style: context.tt.bodyMedium))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: l.length,
                    itemBuilder: (_, i) => Narrow(key: ValueKey(l[i].id), child: _row(context, l[i])),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chips(List<Widget> l) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [for (final w in l) Padding(padding: const EdgeInsets.only(right: 8), child: w)],
    ),
  );

  Widget _row(BuildContext context, Exercise e) {
    final on = _sel.contains(e.id), one = widget.instead != null;
    final stop = Store.I.planner.stopped(e);
    final caut = e.caut.any(Store.I.profile.cautions.contains);
    final note = stop ?? (caut ? 'Нагружает зону, которую вы бережёте' : null);
    return Semantics(
      selected: on,
      child: AppCard(
        padding: const EdgeInsets.all(8),
        color: on ? context.cs.primaryContainer : null,
        onTap: () {
          if (one) return Navigator.pop(context, [e.id]);
          tick();
          setState(() => on ? _sel.remove(e.id) : _sel.add(e.id));
        },
        child: Row(
          children: [
            AnimThumb(e.anim, size: 68),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    Content.I.mName(e.primary.first),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.bodySmall,
                  ),
                  if (note != null)
                    Text(note, style: context.tt.bodySmall?.copyWith(color: context.cs.error))
                  else if (widget.have.contains(e.id))
                    Text('Уже в комплексе', style: context.tt.labelMedium),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Как делать'),
              onPressed: () => go(context, ExerciseScreen(e.id)),
              icon: const Icon(Icons.info_outline),
            ),
            if (!one)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: on
                    ? Pop(
                        key: const ValueKey(1),
                        child: Icon(Icons.check_circle, color: context.cs.primary, size: 28),
                      )
                    : Icon(Icons.add_circle_outline, color: context.cs.onSurfaceVariant, size: 28),
              ),
          ],
        ),
      ),
    );
  }
}

/// Куда добавить упражнение: в программу, в свой комплекс или в новый.
void showAddSheet(BuildContext context, Exercise e) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 620),
  builder: (c) => ListenableBuilder(
    listenable: Store.I,
    builder: (c, _) {
      final s = Store.I, pin = s.pinned.contains(e.id);
      RoutineItem fresh() => routineItem(s.planner.item(e, ''));
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Куда добавить', style: c.tt.titleLarge),
              ),
              CheckboxListTile(
                value: pin,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text('Программа на каждый день', style: c.tt.titleSmall),
                subtitle: Text('Будет появляться в тренировке дня', style: c.tt.bodySmall),
                onChanged: (_) => s.togglePin(e.id),
              ),
              for (final r in s.routines)
                CheckboxListTile(
                  value: r.items.any((i) => i.ex == e.id),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(r.name, style: c.tt.titleSmall),
                  subtitle: Text(_count(r.items.length), style: c.tt.bodySmall),
                  onChanged: (v) {
                    v! ? r.items.add(fresh()) : r.items.removeWhere((i) => i.ex == e.id);
                    s.changed();
                  },
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.add_rounded),
                title: Text('Новый комплекс', style: c.tt.titleSmall),
                onTap: () {
                  final r = s.addRoutine('Мой комплекс', [fresh()]);
                  Navigator.pop(c);
                  go(context, RoutineScreen(r));
                },
              ),
            ],
          ),
        ),
      );
    },
  ),
);

/// Выбор времени суток, 24 часа. Возвращает минуты от полуночи.
Future<int?> pickClock(BuildContext context, int m, String help) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    helpText: tr(help),
    cancelText: tr('Отмена'),
    confirmText: tr('Готово'),
    hourLabelText: 'Часы',
    minuteLabelText: 'Минуты',
    errorInvalidText: 'Проверьте время',
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: w!),
    ),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}
