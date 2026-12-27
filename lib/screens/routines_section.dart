part of 'routines.dart';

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

