import 'dart:math' as math;

import '../l10n.dart';
import 'models.dart';

String healthId(Workout w) => 'w${w.date.millisecondsSinceEpoch}';

/// Запись для Health Connect. Калории активные: из оценки по MET вычтен расход в покое, 1 ккал на кг в час.
Map<String, dynamic> healthRecord(Workout w, double weight) {
  final walk = w.kind == 'walk';
  final sec = math.max(60, w.seconds);
  final end = w.date.millisecondsSinceEpoch;
  return {
    'id': healthId(w),
    // Прогулку вносят руками после неё, тренировку приложение засекает само.
    'manual': walk,
    'start': end - sec * 1000,
    'end': end,
    'type': !walk
        ? 'gym'
        : w.title.toLowerCase().contains('бег')
        ? 'run'
        : 'walk',
    'title': tr(w.title),
    'kcal': math.max(0.0, w.kcal - weight * sec / 3600),
  };
}
