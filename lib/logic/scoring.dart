import 'dart:math' as math;
import '../data/content.dart';
import 'models.dart';

enum Status { none, pain, weak, below, ok, strong }

const statusNames = {
  Status.none: 'Нет данных',
  Status.pain: 'Была боль',
  Status.weak: 'Слабое звено',
  Status.below: 'Ниже ориентира',
  Status.ok: 'Достаточно',
  Status.strong: 'Сильная сторона',
};

Status statusOf(double score) => score < 35
    ? Status.weak
    : score < 60
        ? Status.below
        : score < 85
            ? Status.ok
            : Status.strong;

/// Пороги «слабо, средне, хорошо» с учётом пола и возраста.
/// Второе значение: true, если для этого возраста нет проверенной нормы.
(List<double>, bool) thresholds(MuscleTest t, Profile p) {
  final age = p.age;
  if (t.norm == 'age') {
    // CSEP: границы «нужно улучшить», «хорошо», «очень хорошо».
    if (p.male) {
      if (age < 30) return ([17, 22, 29], false);
      if (age < 40) return ([12, 17, 22], false);
      if (age < 50) return ([10, 13, 17], false);
      if (age < 60) return ([7, 10, 13], false);
      return ([5, 8, 11], age >= 70);
    }
    if (age < 30) return ([10, 15, 21], false);
    if (age < 40) return ([8, 13, 20], false);
    if (age < 50) return ([5, 11, 15], false);
    return ([3, 7, 11], true);
  }
  if (t.norm == 'chair') {
    if (age <= 35) return ([22, 27.6, 33], false);
    if (age < 60) return ([17, 22, 28], true);
    const men = <double>[14, 12, 12, 11, 10, 8, 7], women = <double>[12, 11, 10, 10, 9, 8, 4];
    final c = (p.male ? men : women)[((age - 60) ~/ 5).clamp(0, 6)];
    return ([c, c + 3, c + 7], false);
  }
  return ((p.male ? t.m : t.f) ?? const [1, 2, 3], false);
}

/// Перевод результата в шкалу 0–100 (35, 60 и 85 соответствуют порогам).
double scoreValue(MuscleTest t, double v, Profile p) {
  if (t.metric == 'scale') return const [10.0, 35.0, 65.0, 90.0][v.round().clamp(0, 3)];
  final (th, _) = thresholds(t, p);
  double lerp(double a, double b, double x, double y) => x + (y - x) * ((v - a) / (b - a)).clamp(0, 1);
  if (v < th[0]) return lerp(0, th[0], 0, 34.9);
  if (v < th[1]) return lerp(th[0], th[1], 35, 59.9);
  if (v < th[2]) return lerp(th[1], th[2], 60, 84.9);
  return lerp(th[2], th[2] * 1.4, 85, 100);
}

class MuscleState {
  final double? score, left, right;
  final bool pain;
  final String conf;
  final DateTime? date;
  const MuscleState({this.score, this.left, this.right, this.pain = false, this.conf = '', this.date});
  Status get status => pain
      ? Status.pain
      : score == null
          ? Status.none
          : statusOf(score!);
}

/// Разница сторон в процентах. Для шкалы 0–3 сравнение ступеней.
double? asymmetry(MuscleTest t, TestResult r) {
  if (t.sides != 2 || r.pain || r.l == null || r.r == null) return null;
  final hi = math.max(r.l!, r.r!), lo = math.min(r.l!, r.r!);
  if (hi <= 0) return 0;
  return (hi - lo) / hi * 100;
}

bool isAsymmetric(MuscleTest t, TestResult r) {
  final a = asymmetry(t, r);
  if (a == null) return false;
  if (t.metric == 'cm') return (r.l! - r.r!).abs() > 2;
  if (t.metric == 'scale') return r.l != r.r;
  return a > 15 && (r.l! - r.r!).abs() >= 3;
}

MuscleState muscleState(String m, Content c, Map<String, TestResult> latest, Profile p) {
  double sum = 0, w = 0, ls = 0, rs = 0, sw = 0;
  var pain = false, conf = 'C';
  DateTime? date;
  for (final t in c.tests.values) {
    final i = t.muscles.indexOf(m);
    final r = latest[t.id];
    if (i < 0 || r == null) continue;
    if (r.pain) {
      if (i == 0) pain = true;
      continue;
    }
    // Подвижность голеностопа не характеризует силу.
    if (t.metric == 'cm') continue;
    final weight = (i == 0 ? 1.0 : .3) * (t.conf == 'C' ? .7 : 1);
    final vals = [r.l, r.r].whereType<double>().map((v) => scoreValue(t, v, p)).toList();
    if (vals.isEmpty) continue;
    sum += vals.reduce(math.min) * weight;
    w += weight;
    if (r.l != null && r.r != null) {
      ls += scoreValue(t, r.l!, p) * weight;
      rs += scoreValue(t, r.r!, p) * weight;
      sw += weight;
    }
    if (i == 0 && t.conf.compareTo(conf) < 0) conf = t.conf;
    if (date == null || r.date.isAfter(date)) date = r.date;
  }
  return MuscleState(
    score: w == 0 ? null : sum / w,
    left: sw == 0 ? null : ls / sw,
    right: sw == 0 ? null : rs / sw,
    pain: pain,
    conf: w == 0 ? '' : conf,
    date: date,
  );
}
