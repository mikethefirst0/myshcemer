part of 'routines.dart';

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

  void _reset() {
    _tc.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _q = '';
      _region = '';
      _ctx = '';
      _gear = true;
    });
  }

  Future<void> _exit() async {
    final nav = Navigator.of(context);
    if (_sel.isEmpty) {
      nav.pop();
      return;
    }
    final ok = await confirm(
      context,
      'Выйти без добавления?',
      'Выбранные упражнения не будут добавлены.',
      'Выйти',
      danger: true,
    );
    if (ok && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = _list, x = widget.instead;
    final page = Scaffold(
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
                onSubmitted: (_) => FocusScope.of(context).unfocus(),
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
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ничего не нашлось. Уберите часть фильтров.',
                            style: context.tt.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          if (_q.isNotEmpty || _region.isNotEmpty || _ctx.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _reset,
                              icon: const Icon(Icons.filter_alt_off_outlined, size: 19),
                              label: const Text('Сбросить фильтры'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: l.length,
                    itemBuilder: (_, i) => Narrow(key: ValueKey(l[i].id), child: _row(context, l[i])),
                  ),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: page,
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
