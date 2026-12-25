import 'package:material_ui/material_ui.dart';

import '../host.dart';
import '../logic/store.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'catalog.dart';
import 'knowledge.dart';
import 'progress.dart';
import 'tests.dart';
import 'today.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();
  static ShellState of(BuildContext c) => c.findAncestorStateOfType<ShellState>()!;
}

class ShellState extends State<Shell> {
  int _i = 0;
  final _seen = {0};
  void tab(int i) {
    if (i == _i) return;
    tick();
    setState(() {
      _i = i;
      _seen.add(i);
    });
  }

  static const _tabs = [
    (Icons.today_outlined, Icons.today, 'Сегодня'),
    (Icons.accessibility_new_outlined, Icons.accessibility_new, 'Тест'),
    (Icons.fitness_center_outlined, Icons.fitness_center, 'Каталог'),
    (Icons.insights_outlined, Icons.insights, 'Прогресс'),
    (Icons.menu_book_outlined, Icons.menu_book, 'Знания'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = context.wide;
    const pages = [TodayScreen(), TestsScreen(), CatalogScreen(), ProgressScreen(), KnowledgeScreen()];
    final body = IndexedStack(
      index: _i,
      children: [
        for (var i = 0; i < pages.length; i++)
          _seen.contains(i)
              ? TickerMode(
                  enabled: i == _i,
                  child: TabReveal(
                    active: i == _i,
                    child: ListenableBuilder(listenable: Store.I, builder: (_, _) => _page(i)),
                  ),
                )
              : const SizedBox(),
      ],
    );
    if (!wide) {
      return Scaffold(
        body: body,
        // Пять подписей не помещаются при крупном шрифте на узком экране.
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: MediaQuery.sizeOf(context).width < 380 ? 1.12 : 1.25,
          child: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: tab,
            destinations: [
              for (final (a, b, t) in _tabs)
                NavigationDestination(
                  icon: Icon(a),
                  selectedIcon: Pop(child: Icon(b)),
                  label: t,
                ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: context.cs.surfaceContainer,
            indicatorColor: context.cs.primaryContainer,
            extended: MediaQuery.sizeOf(context).width >= 1200,
            minExtendedWidth: 208,
            labelType: MediaQuery.sizeOf(context).width >= 1200 ? null : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(nameOf(Store.I.name), style: context.tt.titleLarge?.copyWith(color: context.cs.primary)),
            ),
            selectedIndex: _i,
            onDestinationSelected: tab,
            destinations: [
              for (final (a, b, t) in _tabs)
                NavigationRailDestination(
                  icon: Icon(a),
                  selectedIcon: Pop(child: Icon(b)),
                  label: Text(t),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }

  // Не const: экран перестраивается после изменения данных.
  Widget _page(int i) => switch (i) {
    // ignore: prefer_const_constructors
    0 => TodayScreen(key: ValueKey(0)),
    // ignore: prefer_const_constructors
    1 => TestsScreen(key: ValueKey(1)),
    // ignore: prefer_const_constructors
    2 => CatalogScreen(key: ValueKey(2)),
    // ignore: prefer_const_constructors
    3 => ProgressScreen(key: ValueKey(3)),
    // ignore: prefer_const_constructors
    _ => KnowledgeScreen(key: ValueKey(4)),
  };
}
