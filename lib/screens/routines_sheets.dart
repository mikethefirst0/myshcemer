part of 'routines.dart';

/// Куда добавить упражнение: в программу, в свой комплекс или в новый.
void showAddSheet(BuildContext context, Exercise e) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 620),
  builder: (_) => _AddSheet(e),
);

class _AddSheet extends StatefulWidget {
  final Exercise e;
  const _AddSheet(this.e);

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

/// Снекбар отмены не виден над открытым листом, поэтому отмена живёт внутри листа.
/// Как и у снекбара, отменяется только последнее изменение.
class _AddSheetState extends State<_AddSheet> {
  String? _undoText;
  VoidCallback? _undo;

  Exercise get e => widget.e;

  RoutineItem _fresh() => routineItem(Store.I.planner.item(e, ''));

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

  void _togglePin() {
    final s = Store.I, was = s.pinned.contains(e.id);
    s.setPinned(e.id, !was);
    _offerUndo(
      was ? 'Убрано из программы на каждый день' : 'Добавлено в программу на каждый день',
      () => s.setPinned(e.id, was),
    );
  }

  void _toggleRoutine(Routine r, bool on) {
    final s = Store.I;
    if (on) {
      final added = _fresh();
      r.items.add(added);
      s.changed();
      _offerUndo('Добавлено в «${r.name}»', () {
        if (r.items.remove(added)) s.changed();
      });
      return;
    }
    // Снятая галочка убирает все копии упражнения; отмена возвращает их на прежние места.
    final removed = <(int, RoutineItem)>[
      for (final (i, it) in r.items.indexed)
        if (it.ex == e.id) (i, it),
    ];
    if (removed.isEmpty) return;
    r.items.removeWhere((i) => i.ex == e.id);
    s.changed();
    _offerUndo('Убрано из «${r.name}»', () {
      for (final (i, it) in removed) {
        r.items.insert(math.min(i, r.items.length), it);
      }
      s.changed();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (c, _) {
      final s = Store.I, pin = s.pinned.contains(e.id);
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
                onChanged: (_) => _togglePin(),
              ),
              for (final r in s.routines)
                CheckboxListTile(
                  value: r.items.any((i) => i.ex == e.id),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(r.name, style: c.tt.titleSmall),
                  subtitle: Text(_count(r.items.length), style: c.tt.bodySmall),
                  onChanged: (v) => _toggleRoutine(r, v ?? false),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.add_rounded),
                title: Text('Новый комплекс', style: c.tt.titleSmall),
                onTap: () {
                  final nav = Navigator.of(c);
                  final r = s.addRoutine('Мой комплекс', [_fresh()]);
                  nav.pop();
                  nav.push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
                },
              ),
              if (_undoText != null) SheetUndoBar(text: _undoText!, onUndo: _restore),
            ],
          ),
        ),
      );
    },
  );
}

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
