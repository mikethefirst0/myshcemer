import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../anim/figure.dart';
import '../data/content.dart';
import '../logic/scoring.dart';
import '../theme.dart';
import 'common.dart';

final _paths = <String, List<(String, Path)>>{};
List<(String, Path)> _load(String side) => _paths.putIfAbsent(side, () {
  final dx = side == 'back' ? -724.0 : 0.0;
  return [
    for (final (slug, ds) in Content.I.body[side]!)
      for (final d in ds) (slug, parseSvgPathData(d).shift(Offset(dx, 0))),
  ];
});

/// Карта тела спереди и сзади. Нажатие возвращает мышцы выбранной зоны.
class BodyMap extends StatelessWidget {
  final Color? Function(List<Muscle> ms) colorOf;
  final void Function(List<Muscle> ms)? onTap;
  final double height;
  const BodyMap({super.key, required this.colorOf, this.onTap, this.height = 380});

  static List<Muscle> musclesAt(String side, String slug) =>
      Content.I.muscles.values.where((m) => m.zones.contains('${side == 'front' ? 'f' : 'b'}:$slug')).toList();

  /// Основные мышцы ярче, помощники бледнее.
  static Color? Function(List<Muscle>) load(BuildContext c, Set<String> main, Set<String> extra) =>
      (ms) => ms.any((m) => main.contains(m.id))
      ? Stage.muscle
      : ms.any((m) => extra.contains(m.id))
      ? Color.lerp(c.cs.surfaceContainerHighest, Stage.muscle, .42)
      : null;

  /// Цвет по самой слабой мышце зоны.
  static Color? worst(BuildContext c, List<Muscle> ms, Map<String, MuscleState> st) {
    if (ms.isEmpty) return null;
    const order = [Status.pain, Status.weak, Status.below, Status.ok, Status.strong];
    for (final s in order) {
      if (ms.any((m) => st[m.id]!.status == s)) return statusColor(c, s);
    }
    return statusColor(c, Status.none);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(children: [_side(context, 'front', 'Спереди'), _side(context, 'back', 'Сзади')]),
  );

  Widget _side(BuildContext context, String side, String label) => Expanded(
    child: Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              final paths = _load(side);
              return Semantics(
                label: 'Карта мышц, $label',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: onTap == null
                      ? null
                      : (d) {
                          final (k, o) = _fit(box.biggest);
                          final p = (d.localPosition - o) / k;
                          String? hit;
                          var best = 45.0 * 45;
                          for (final (slug, path) in paths) {
                            if (musclesAt(side, slug).isEmpty) continue;
                            if (path.contains(p)) {
                              hit = slug;
                              break;
                            }
                            final c = path.getBounds().center;
                            final dd = (c - p).distanceSquared;
                            if (dd < best) {
                              best = dd;
                              hit = slug;
                            }
                          }
                          if (hit != null) onTap!(musclesAt(side, hit));
                        },
                  child: CustomPaint(
                    size: box.biggest,
                    painter: _MapPainter(
                      paths,
                      {for (final (s, _) in paths) s: colorOf(musclesAt(side, s))},
                      context.cs.surfaceContainerHighest,
                      context.cs.surfaceContainerLowest,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: context.tt.bodySmall),
      ],
    ),
  );
}

(double, Offset) _fit(Size s) {
  final k = (s.width / 724 < s.height / 1448) ? s.width / 724 : s.height / 1448;
  return (k, Offset((s.width - 724 * k) / 2, (s.height - 1448 * k) / 2));
}

class _MapPainter extends CustomPainter {
  final List<(String, Path)> paths;
  final Map<String, Color?> colors;
  final Color base, line;
  _MapPainter(this.paths, this.colors, this.base, this.line);
  @override
  void paint(Canvas c, Size size) {
    final (k, o) = _fit(size);
    c.save();
    c.translate(o.dx, o.dy);
    c.scale(k);
    final f = Paint(),
        l = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = line;
    for (final (s, p) in paths) {
      c.drawPath(p, f..color = colors[s] ?? base);
      c.drawPath(p, l);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

class Legend extends StatelessWidget {
  const Legend({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 8,
    alignment: WrapAlignment.center,
    children: [
      for (final s in [Status.weak, Status.below, Status.ok, Status.strong, Status.pain, Status.none]) StatusLabel(s),
    ],
  );
}
