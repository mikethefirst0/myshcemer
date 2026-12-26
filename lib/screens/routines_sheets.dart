part of 'routines.dart';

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
