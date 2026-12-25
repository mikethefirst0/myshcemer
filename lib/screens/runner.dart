import '../ui.dart';

import '../logic/planner.dart';
import '../logic/routines.dart';
import '../logic/runload.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import 'pain.dart';
import 'routines.dart';
import 'today.dart';

/// Раздел для бегуна: наборы до и после пробежки, силовой комплекс и что о них известно.
class RunnerScreen extends StatelessWidget {
  const RunnerScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (context, _) {
      final s = Store.I;
      final goal = goals.firstWhere((g) => g.id == 'run');
      final own = s.routines.where((r) => r.name == goal.name).firstOrNull;
      final run = s.thisWeek.where((w) => w.kind == 'walk').fold(0, (a, w) => a + w.seconds) ~/ 60;
      final longest = longestRun(s.workouts, DateTime.now());
      return Scaffold(
        appBar: AppBar(title: const Text('Бегуну')),
        body: PageBody(
          children: [
            Text(
              'Три части: движения перед бегом, короткий набор после и силовой комплекс между пробежками.',
              style: context.tt.bodyLarge,
            ),
            const H('В день пробежки'),
            _set(context, 'prerun', 'Перед пробежкой', 'Таз, колено и голень в движении. Без долгих растяжек'),
            _set(context, 'postrun', 'После пробежки', 'Стопа, голень и мягкая растяжка'),
            _row(
              context,
              Icons.directions_run,
              'Записать пробежку',
              run == 0 ? 'Минуты, дистанция и примерные калории' : 'За эту неделю $run мин ходьбы и бега',
              () => showWalkSheet(context, run: true),
            ),
            if (longest != null)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Stat('${fmt(longest)} км', 'Самая длинная за 30 дней')),
                        const SizedBox(width: 10),
                        Expanded(child: Stat('${fmt(noSpikeKm(longest))} км', 'Сегодня без скачка')),
                        const SizedBox(width: 10),
                        Expanded(child: Stat('${fmt((runKm(s.thisWeek) * 10).round() / 10)} км', 'Бег за эту неделю')),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Скачок: пробежка больше чем на 10% длиннее самой длинной за 30 дней. Если дистанцию не поправить, она считается по времени и темпу.',
                      style: context.tt.bodySmall,
                    ),
                  ],
                ),
              ),
            const H('Между пробежками'),
            _row(
              context,
              Icons.fitness_center,
              goal.name,
              own == null
                  ? '${goal.about}. Соберём комплекс на ${s.profile.minutes} мин, его можно править'
                  : 'Ваш комплекс: ${plural(own.items.length, 'упражнение', 'упражнения', 'упражнений')}',
              () {
                if (own != null) {
                  go(context, RoutineScreen(own));
                  return;
                }
                final l = s.planner.build(goal, s.profile.minutes);
                if (l.isEmpty) return toast(context, 'По вашим ограничениям ничего не нашлось.');
                saveAsRoutine(context, goal.name, l);
              },
            ),
            Text('Два раза в неделю, не перед самой быстрой тренировкой.', style: context.tt.bodySmall),
            const H('Что известно'),
            const Bullet(
              'У 325 начинающих бегунов упражнения на таз и корпус перед бегом снизили риск травм ног: отношение рисков 0,66. Занятия вёл физиотерапевт.',
            ),
            const Bullet(
              'Программа на стопу в том же исследовании травм не уменьшила. В другом помогла. Данные расходятся.',
            ),
            const Bullet(
              'Растяжка перед нагрузкой риск травм заметно не снижала, а после почти не уменьшает боль в мышцах.',
            ),
            const Bullet('Заминка почти не ускоряет восстановление. Делайте её, если после неё приятнее.'),
            const Bullet(
              'У 5205 бегунов пробежка больше чем на 10% длиннее самой длинной за 30 дней была связана с травмами от перегрузки: отношение рисков от 1,5 до 2,3. Недельный прирост объёма такой связи не показал. Это наблюдение, причину оно не доказывает.',
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => openArticle(context, 'runner'), child: const Text('Подробнее и источники')),
                TextButton(onPressed: () => openArticle(context, 'run'), child: const Text('Техника и объём')),
                TextButton(onPressed: () => openArticle(context, 'knee'), child: const Text('Если болит колено')),
              ],
            ),
            const H('Самочувствие'),
            const PainCard(),
          ],
        ),
      );
    },
  );

  Widget _set(BuildContext context, String ctx, String name, String text) {
    final l = Store.I.planner.quick(ctx, 5, 0);
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => go(context, QuickScreen(ctx, name, 5)),
      child: Row(
        children: [
          if (l.isNotEmpty)
            AnimThumb(l.first.ex.anim, size: 84)
          else
            const Padding(padding: EdgeInsets.all(4), child: IconBox(Icons.directions_run, size: 52)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: context.tt.titleSmall),
                const SizedBox(height: 3),
                Text(text, style: context.tt.bodySmall),
                const SizedBox(height: 4),
                Meta(Icons.schedule, '5–10 мин'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String title, String text, VoidCallback f) => AppCard(
    onTap: f,
    child: Row(
      children: [
        IconBox(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.tt.titleMedium),
              Text(text, style: context.tt.bodySmall),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}
