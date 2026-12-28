import '../data/content.dart';
import '../l10n.dart';
import 'models.dart';
import 'planner.dart' show fmt;

/// Previous measurement of [r]'s test before [r], or null for the first one.
///
/// Results are ordered by date; when dates are equal, the order in [tests]
/// decides. [r] does not have to be in [tests] yet.
TestResult? previousResult(List<TestResult> tests, TestResult r) {
  final at = tests.indexOf(r);
  TestResult? prev;
  var prevAt = -1;
  for (var i = 0; i < tests.length; i++) {
    final x = tests[i];
    if (x.test != r.test || identical(x, r)) continue;
    final before = x.date.isBefore(r.date) || (x.date == r.date && at >= 0 && i < at);
    if (!before) continue;
    if (prev == null || x.date.isAfter(prev.date) || (x.date == prev.date && i > prevAt)) {
      prev = x;
      prevAt = i;
    }
  }
  return prev;
}

/// One side (or the single value) of a test compared with the previous measurement.
class SideDelta {
  /// `null` for a single value, `'l'` or `'r'` for two-sided tests.
  final String? side;
  final double before, after;
  const SideDelta(this.side, this.before, this.after);
  double get delta => after - before;
}

/// Difference between a saved result and the previous measurement of the same test.
class ResultDynamics {
  final TestResult previous;
  final List<SideDelta> sides;

  /// The previous measurement caused pain, the current one does not.
  final bool painCleared;
  const ResultDynamics({required this.previous, this.sides = const [], this.painCleared = false});
}

/// Compares [r] with [prev]; null when there is nothing meaningful to compare.
///
/// All test metrics (seconds, reps, centimetres, 0–3 scale) are better when
/// higher. A painful current result has no numeric comparison: the summary
/// already warns about it.
ResultDynamics? compareResults(MuscleTest t, TestResult r, TestResult? prev) {
  if (prev == null || r.pain) return null;
  if (prev.pain) return ResultDynamics(previous: prev, painCleared: true);
  final sides = <SideDelta>[];
  if (r.l != null && prev.l != null) sides.add(SideDelta(t.sides == 2 ? 'l' : null, prev.l!, r.l!));
  if (t.sides == 2 && r.r != null && prev.r != null) sides.add(SideDelta('r', prev.r!, r.r!));
  if (sides.isEmpty) return null;
  return ResultDynamics(previous: prev, sides: sides);
}

/// Human-readable comparison with the previous measurement, or null when there is nothing to show.
String? dynamicsText(MuscleTest t, ResultDynamics? d) {
  if (d == null) return null;
  if (d.painCleared) return tr('В прошлый раз была боль, сейчас без боли');
  if (d.sides.isEmpty) return null;
  if (d.sides.every((s) => s.delta == 0)) return tr('К прошлому замеру: без изменений');
  final single = d.sides.where((s) => s.side == null).firstOrNull;
  if (single != null) {
    return tr(
      single.delta > 0
          ? 'К прошлому замеру: лучше на ${_amount(t, single.delta)}'
          : 'К прошлому замеру: хуже на ${_amount(t, -single.delta)}',
    );
  }
  final l = d.sides.where((s) => s.side == 'l').firstOrNull;
  final r = d.sides.where((s) => s.side == 'r').firstOrNull;
  if (l == null || r == null) {
    final s = d.sides.first;
    return tr(
      s.delta > 0
          ? 'К прошлому замеру: лучше на ${_amount(t, s.delta)}'
          : 'К прошлому замеру: хуже на ${_amount(t, -s.delta)}',
    );
  }
  return tr('Лево: ${_sideText(t, l.delta)}. Право: ${_sideText(t, r.delta)}');
}

String _sideText(MuscleTest t, double delta) => delta == 0
    ? tr('без изменений')
    : tr(delta > 0 ? 'лучше на ${_amount(t, delta)}' : 'хуже на ${_amount(t, -delta)}');

String _amount(MuscleTest t, double delta) {
  final abs = delta.abs();
  return switch (t.metric) {
    'scale' => plural(abs.round(), 'ступень', 'ступени', 'ступеней'),
    'rep' => plural(abs.round(), 'повтор', 'повтора', 'повторов'),
    'cm' => '${fmt(abs)} см',
    'sec' => '${fmt(abs)} с',
    _ => fmt(abs),
  };
}
