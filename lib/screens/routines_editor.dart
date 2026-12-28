part of 'routines.dart';

/// Просмотр и правка комплекса на одном экране. Сохраняется само.
class RoutineScreen extends StatefulWidget {
  final Routine r;
  const RoutineScreen(this.r, {super.key});
  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  late final _name = TextEditingController(text: r.name);
  late final bool _hadItems = r.items.isNotEmpty;
  RoutineItem? _open;

  /// Последнее убранное упражнение и его место: с ним вернём опустевший комплекс.
  RoutineItem? _last;
  int _lastAt = 0;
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
    final at = r.items.indexOf(i);
    if (at < 0) return;
    final n = routineItem(Store.I.planner.item(Content.I.exercises[ids.first]!, '', sets: i.sets));
    _edit(() {
      r.items[at] = n;
      _open = n;
    });
    // Замена теряла настроенные подходы, повторы, отдых и вес прежнего упражнения: «Вернуть» возвращает его.
    undo(context, 'Упражнение заменено', () {
      if (!Store.I.routines.contains(r)) return;
      final now = r.items.indexOf(n);
      if (now < 0) return;
      r.items[now] = i;
      if (mounted) setState(() => _open = i);
      Store.I.changed();
    });
  }

  void _remove(RoutineItem i) {
    final at = r.items.indexOf(i);
    if (at < 0) return;
    _last = i;
    _lastAt = at;
    _edit(() => r.items.removeAt(at));
    undo(context, 'Упражнение убрано', () {
      r.items.insert(math.min(at, r.items.length), i);
      if (mounted) setState(() {});
      Store.I.changed();
    });
  }

  /// Комплекс опустел при правке: при выходе убираем его, но даём вернуть.
  bool get _emptied => _hadItems && r.items.isEmpty;

  void _leaveEmpty() {
    final nav = Navigator.of(context);
    final at = Store.I.routines.indexOf(r);
    if (at < 0) {
      nav.pop();
      return;
    }
    Store.I.removeRoutine(r);
    // Прежние отмены убранных упражнений больше не применимы к комплексу.
    ScaffoldMessenger.of(context).clearSnackBars();
    undo(context, 'Комплекс «${r.name}» удалён', () {
      if (Store.I.routines.contains(r)) return;
      Store.I.routines.insert(at.clamp(0, Store.I.routines.length), r);
      if (r.items.isEmpty && _last != null) {
        r.items.insert(_lastAt.clamp(0, r.items.length), _last!);
      }
      Store.I.changed();
    });
    nav.pop();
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
        undo(messenger, 'Комплекс «${r.name}» удалён', () {
          Store.I.routines.insert(math.min(math.max(0, at), Store.I.routines.length), r);
          Store.I.changed();
        });
        Navigator.pop(context);
        Store.I.removeRoutine(r);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_emptied,
    onPopInvokedWithResult: (done, _) {
      if (!done) {
        _leaveEmpty();
        return;
      }
      // Пустой черновик не нужен в списке.
      if (r.items.isEmpty && Store.I.routines.contains(r)) {
        Future.microtask(() => Store.I.removeRoutine(r));
      }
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
              undo(context, 'Разминка первой, затем крупные мышцы, удержания в конце', () {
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
    child: PendingSwitchTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(r.time == null ? Icons.notifications_none : Icons.notifications_active_outlined),
      title: Text(r.time == null ? 'Напоминать' : 'Напомним в ${clock(r.time!)}', style: context.tt.titleSmall),
      subtitle: Text(
        r.time == null ? 'В дни занятий, в выбранное время' : 'В отмеченные дни',
        style: context.tt.bodySmall,
      ),
      value: r.time != null,
      onChanged: (v) => v ? _pickTime() : _edit(() => r.time = null),
    ),
  );

  Future<void> _pickTime() async {
    final t = await pickClock(context, r.time ?? 19 * 60, 'Когда напомнить');
    if (t == null || !mounted) return;
    final ok = await Host.askNotify();
    Store.I.notifyResult(ok);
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
