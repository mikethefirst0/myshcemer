import 'models.dart';

/// Скорость по названию записи, км/ч. По ней оценивается дистанция, если её не указали.
const paceOf = {
  'Спокойная ходьба': 3.5,
  'Обычная ходьба, 5 км/ч': 5.0,
  'Быстрая ходьба, 6 км/ч': 6.0,
  'Лёгкий бег, 8 км/ч': 8.0,
  'Бег, 9–10 км/ч': 9.5,
};

const runKinds = {'Лёгкий бег, 8 км/ч', 'Бег, 9–10 км/ч'};

bool isRun(Workout w) => w.kind == 'walk' && runKinds.contains(w.title);

/// Оценка дистанции по времени и скорости, с шагом 0,1 км.
double paceKm(String title, int seconds) => ((paceOf[title] ?? 0) * seconds / 360).round() / 10;

/// Дистанция записи: указанная человеком или оценка по времени.
double kmOf(Workout w) => w.km > 0 ? w.km : paceKm(w.title, w.seconds);

/// Самая длинная пробежка за 30 дней до [now]. Если пробежек не было, сравнивать не с чем.
double? longestRun(Iterable<Workout> all, DateTime now) {
  final from = now.subtract(const Duration(days: 30));
  double? best;
  for (final w in all) {
    if (!isRun(w) || w.date.isBefore(from) || !w.date.isBefore(now)) continue;
    final km = kmOf(w);
    if (km > 0 && (best == null || km > best)) best = km;
  }
  return best;
}

/// Скачок дистанции одной пробежки относительно самой длинной за 30 дней.
/// Границы взяты из когорты 5205 бегунов (Schuster Brandt Frandsen и др., 2025): до 10% скачка нет.
enum Spike { none, small, moderate, large }

/// Прирост в процентах. Считается в десятых долях процента, чтобы ровно 10% не стали скачком из-за округления.
int spikePercent(double km, double longest) => ((km / longest - 1) * 1000).round();

Spike spikeOf(double km, double longest) {
  final p = spikePercent(km, longest);
  return p > 1000
      ? Spike.large
      : p > 300
      ? Spike.moderate
      : p > 100
      ? Spike.small
      : Spike.none;
}

/// Дистанция, до которой скачка нет: плюс 10% к самой длинной, с округлением вниз до 0,1 км.
double noSpikeKm(double longest) => (longest * 11 + 1e-9).floor() / 10;

/// Километры бега за период.
double runKm(Iterable<Workout> all) => all.where(isRun).fold(0.0, (a, w) => a + kmOf(w));
