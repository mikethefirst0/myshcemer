import '../ui.dart';

import '../logic/scoring.dart';
import '../theme.dart';
import 'common.dart';

/// Цвет точки по отзыву после упражнения.
Color feedbackColor(BuildContext c, String f) => statusColor(c, switch (f) {
  'easy' => Status.strong,
  'ok' => Status.ok,
  'hard' => Status.below,
  _ => Status.pain,
});

/// Цвет по уровню боли 0–10.
Color painLevelColor(BuildContext c, int l) => statusColor(
  c,
  l >= 6
      ? Status.weak
      : l >= 3
      ? Status.below
      : l >= 1
      ? Status.ok
      : Status.none,
);

String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// График значения по занятиям: линия, точки, подписи наибольшего и наименьшего.
class Trend extends StatelessWidget {
  final List<double> v;
  final List<Color>? dots;
  final double height;

  /// Границы шкалы. Без них шкала идёт от наименьшего к наибольшему значению.
  final double? lo, hi;

  /// Без подписей: маленький график в строке списка.
  final bool compact;
  const Trend(this.v, {super.key, this.dots, this.height = 110, this.lo, this.hi, this.compact = false});

  @override
  Widget build(BuildContext context) {
    var a = lo ?? v.reduce((x, y) => x < y ? x : y), b = hi ?? v.reduce((x, y) => x > y ? x : y);
    if (a == b) {
      a -= 1;
      b += 1;
    }
    return Semantics(
      label: tr('График: от ${_num(v.first)} до ${_num(v.last)}'),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _TrendPainter(
            v,
            dots,
            a,
            b,
            compact,
            context.cs.primary,
            context.cs.outlineVariant,
            context.tt.labelSmall!.copyWith(color: context.cs.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> v;
  final List<Color>? dots;
  final double lo, hi;
  final bool compact;
  final Color c, line;
  final TextStyle style;
  _TrendPainter(this.v, this.dots, this.lo, this.hi, this.compact, this.c, this.line, this.style);

  @override
  void paint(Canvas canvas, Size s) {
    final left = compact ? 4.0 : 34.0, pad = compact ? 5.0 : 9.0;
    double y(double x) => s.height - pad - (s.height - pad * 2) * (x - lo) / (hi - lo);
    Offset at(int i) =>
        Offset(v.length == 1 ? (left + s.width) / 2 : left + 6 + (s.width - left - 14) * i / (v.length - 1), y(v[i]));
    if (!compact) {
      final grid = Paint()
        ..color = line
        ..strokeWidth = 1;
      for (final x in [lo, hi]) {
        canvas.drawLine(Offset(left, y(x)), Offset(s.width, y(x)), grid);
        final t = TextPainter(
          text: TextSpan(text: _num(x), style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        t.paint(canvas, Offset(left - 6 - t.width, y(x) - t.height / 2));
      }
    }
    if (v.length > 1) {
      final p = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i < v.length; i++) {
        p.lineTo(at(i).dx, at(i).dy);
      }
      canvas.drawPath(
        p,
        Paint()
          ..color = c.withValues(alpha: dots == null ? 1 : .45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 2 : 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var i = 0; i < v.length; i++) {
      final last = i == v.length - 1;
      if (compact && !last) continue;
      canvas.drawCircle(at(i), last ? 5 : 3.5, Paint()..color = dots?[i] ?? c);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.v != v || o.c != c || o.lo != lo || o.hi != hi;
}

/// Подпись цвета под графиком.
class DotLegend extends StatelessWidget {
  final Map<String, Color> items;
  const DotLegend(this.items, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 14,
    runSpacing: 4,
    children: [
      for (final e in items.entries)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: e.value, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(e.key, style: context.tt.bodySmall),
          ],
        ),
    ],
  );
}
