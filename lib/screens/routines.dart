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

part 'routines_section.dart';
part 'routines_create.dart';
part 'routines_editor.dart';
part 'routines_picker.dart';
part 'routines_sheets.dart';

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
