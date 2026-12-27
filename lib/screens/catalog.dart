import '../ui.dart';

import '../data/content.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import 'exercise.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  bool _ext = false, _mine = false;
  String _q = '', _region = '', _ctx = '', _target = '';
  final _eq = <String>{}, _type = <String>{};
  int _lvl = 0;
  final _tc = TextEditingController();

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  static String _n(String s) => s.toLowerCase().replaceAll('ё', 'е');
  int get _active => _eq.length + _type.length + (_lvl > 0 ? 1 : 0) + (_region.isEmpty ? 0 : 1) + (_mine ? 1 : 0);

  List<Exercise> get _list {
    final c = Content.I, q = _n(_q.trim());
    return c.exercises.values.where((e) {
      if (_ctx.isNotEmpty && !e.ctx.contains(_ctx)) return false;
      if (_eq.isNotEmpty && !_eq.contains(e.eq)) return false;
      if (_type.isNotEmpty && !_type.contains(e.type)) return false;
      if (_lvl > 0 && e.level != _lvl) return false;
      if (_mine && !Store.I.pinned.contains(e.id)) return false;
      if (_region.isNotEmpty && !e.primary.any((m) => c.muscles[m]!.region == _region)) return false;
      return q.isEmpty || _n('${e.name} ${[...e.primary, ...e.secondary].map(c.mName).join(' ')}').contains(q);
    }).toList();
  }

  List<LibItem> get _lib {
    final q = _n(_q.trim());
    return Content.I.library
        .where(
          (e) => (_target.isEmpty || e.target == _target) && (q.isEmpty || _n('${e.name} ${e.target}').contains(q)),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final a = _ext ? const <Exercise>[] : _list, b = _ext ? _lib : const <LibItem>[];
    final n = _ext ? b.length : a.length;
    final cols = switch (MediaQuery.sizeOf(context).width) {
      > 1300 => 5,
      > 1000 => 4,
      > 620 => 3,
      _ => 2,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Каталог')),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    Expanded(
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
                    if (!_ext) ...[
                      const SizedBox(width: 10),
                      Badge(
                        isLabelVisible: _active > 0,
                        label: Text('$_active'),
                        child: IconButton.outlined(
                          tooltip: tr('Фильтры'),
                          padding: const EdgeInsets.all(13),
                          onPressed: _filters,
                          icon: const Icon(Icons.tune),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Pick(
                  options: {
                    false: 'Основные (${Content.I.exercises.length})',
                    true: 'Дополнительно (${Content.I.library.length})',
                  },
                  value: _ext,
                  onChanged: (v) => setState(() => _ext = v),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final e
                          in (_ext
                                  ? {'': 'Все мышцы', for (final l in Content.I.library) l.target: l.target}
                                  : {'': 'Везде', ...contextNames})
                              .entries)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(e.value),
                            selected: (_ext ? _target : _ctx) == e.key,
                            onSelected: (_) => setState(() => _ext ? _target = e.key : _ctx = e.key),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_ext)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Открытая база: тексты и рисунки не проверены специалистом. В план не попадает.',
                      style: context.tt.bodySmall,
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  n == 0 ? 'Ничего не нашлось. Уберите часть фильтров.' : 'Найдено: $n',
                  style: context.tt.bodySmall,
                ),
                if (n == 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _reset,
                        icon: const Icon(Icons.filter_alt_off_outlined, size: 19),
                        label: const Text('Сбросить фильтры'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisExtent: FigureTile.extent(context),
              ),
              itemCount: n,
              itemBuilder: (_, i) => _ext
                  ? FigureTile(
                      anim: 's:${b[i].id}',
                      name: b[i].name,
                      sub: b[i].target,
                      onTap: () => go(context, _LibScreen(b[i])),
                    )
                  : FigureTile(
                      anim: a[i].anim,
                      name: a[i].name,
                      sub: Content.I.mName(a[i].primary.first),
                      onTap: () => go(context, ExerciseScreen(a[i].id)),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _reset() {
    _tc.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _q = '';
      _region = '';
      _ctx = '';
      _target = '';
      _eq.clear();
      _type.clear();
      _lvl = 0;
      _mine = false;
    });
  }

  void _filters() {
    // Иначе после закрытия листа снова откроется клавиатура поиска.
    FocusManager.instance.primaryFocus?.unfocus();
    _sheet();
  }

  void _sheet() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        void upd(VoidCallback f) {
          set(f);
          setState(() {});
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Зона', style: c.tt.titleMedium),
                Pick(options: {'': 'Любая', ...regionNames}, value: _region, onChanged: (v) => upd(() => _region = v)),
                const SizedBox(height: 12),
                Text('Инвентарь', style: c.tt.titleMedium),
                MultiPick(options: equipmentNames, value: _eq, onChanged: () => upd(() {})),
                const SizedBox(height: 12),
                Text('Вид нагрузки', style: c.tt.titleMedium),
                MultiPick(options: typeNames, value: _type, onChanged: () => upd(() {})),
                const SizedBox(height: 12),
                Text('Сложность', style: c.tt.titleMedium),
                Pick(options: {0: 'Любая', ...levelNames}, value: _lvl, onChanged: (v) => upd(() => _lvl = v)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Только добавленные в план'),
                  value: _mine,
                  onChanged: (v) => upd(() => _mine = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => upd(() {
                          _region = '';
                          _eq.clear();
                          _type.clear();
                          _lvl = 0;
                          _mine = false;
                        }),
                        child: const Text('Сбросить'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(onPressed: () => Navigator.pop(c), child: Text('Показать ${_list.length}')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _LibScreen extends StatelessWidget {
  final LibItem e;
  const _LibScreen(this.e);
  @override
  Widget build(BuildContext context) => StagePage(
    title: 'Дополнительно',
    stage: AnimView('s:${e.id}', label: e.name, height: context.wide ? 420 : 320),
    children: [
      Text(e.name, style: context.tt.headlineMedium),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [Tag(e.target), Tag(e.eq)]),
      const H('Как делать'),
      for (var i = 0; i < e.steps.length; i++) StepRow(i + 1, e.steps[i]),
      const SizedBox(height: 8),
      Text(
        'Описание и рисунок взяты из открытых баз и не проверены специалистом. Начинайте с малой нагрузки.',
        style: context.tt.bodySmall,
      ),
    ],
  );
}
