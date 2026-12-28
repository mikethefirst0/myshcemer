import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../ui.dart';

import 'package:path_drawing/path_drawing.dart';

import '../data/content.dart';
import '../logic/scoring.dart';
import '../palette.dart';
import '../theme.dart';
import 'common.dart';
import 'motion.dart';

/// Минимальная сторона тач-цели зоны на карте, dp.
const _minTap = 48.0;

final _paths = <String, List<(String, Path)>>{};
List<(String, Path)> _load(String side) => _paths.putIfAbsent(side, () {
  final dx = side == 'back' ? -724.0 : 0.0;
  return [
    for (final (slug, ds) in Content.I.body[side]!)
      for (final d in ds) (slug, parseSvgPathData(d).shift(Offset(dx, 0))),
  ];
});

/// Границы всех путей зоны в координатах SVG: считаются один раз на сторону.
final _zoneBounds = <String, List<(String, Rect)>>{};
List<(String, Rect)> _loadBounds(String side) => _zoneBounds.putIfAbsent(side, () {
  final b = <String, Rect>{};
  for (final (slug, p) in _load(side)) {
    final r = p.getBounds();
    b[slug] = b[slug]?.expandToInclude(r) ?? r;
  }
  return [for (final e in b.entries) (e.key, e.value)];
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
              final size = box.biggest;
              final (k, o) = _fit(size);
              final zones = <(String, List<Muscle>, Rect, Rect)>[
                if (onTap != null)
                  for (final (slug, b) in _loadBounds(side))
                    if (musclesAt(side, slug).isNotEmpty)
                      (slug, musclesAt(side, slug), _inBox(b, k, o), _target(_inBox(b, k, o), size)),
              ];
              return Semantics(
                container: true,
                label: tr('Карта мышц, $label'),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Зоны под картой: обычные касания ловит GestureDetector поверх них,
                    // а экранный диктор видит каждую зону отдельной кнопкой.
                    if (onTap != null)
                      for (final (_, ms, _, r) in zones)
                        Positioned.fromRect(
                          rect: r,
                          child: Semantics(
                            container: true,
                            button: true,
                            label: tr('Зона: ${ms.map((m) => m.name).join(', ')}'),
                            onTap: () => onTap!(ms),
                            child: const SizedBox.expand(),
                          ),
                        ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: onTap == null
                          ? null
                          : (d) {
                              final hit = _hit(side, paths, zones, (d.localPosition - o) / k, d.localPosition);
                              if (hit != null) onTap!(hit);
                            },
                      child: _Map(
                        size,
                        paths,
                        {for (final (s, _) in paths) s: colorOf(musclesAt(side, s))},
                        context.cs.surfaceContainerHighest,
                        context.cs.surfaceContainerLowest,
                      ),
                    ),
                  ],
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

/// Зона под касанием: сначала точное попадание в контур, затем ближайшая зона,
/// чья тач-цель (не меньше 48×48dp) накрывает точку.
List<Muscle>? _hit(
  String side,
  List<(String, Path)> paths,
  List<(String, List<Muscle>, Rect, Rect)> zones,
  Offset svg,
  Offset local,
) {
  for (final (slug, path) in paths) {
    final ms = BodyMap.musclesAt(side, slug);
    if (ms.isEmpty) continue;
    if (path.contains(svg)) return ms;
  }
  var best = double.infinity;
  List<Muscle>? near;
  for (final (_, ms, shape, target) in zones) {
    if (!target.contains(local)) continue;
    final d = (shape.center - local).distanceSquared;
    if (d < best) {
      best = d;
      near = ms;
    }
  }
  return near;
}

Rect _inBox(Rect r, double k, Offset o) =>
    Rect.fromLTRB(r.left * k + o.dx, r.top * k + o.dy, r.right * k + o.dx, r.bottom * k + o.dy);

/// Тач-цель зоны: её контур, расширенный до 48×48dp и вписанный в границы карты.
Rect _target(Rect r, Size box) {
  final w = math.min(math.max(r.width, _minTap), box.width);
  final h = math.min(math.max(r.height, _minTap), box.height);
  final l = (r.center.dx - w / 2).clamp(0.0, box.width - w);
  final t = (r.center.dy - h / 2).clamp(0.0, box.height - h);
  return Rect.fromLTWH(l, t, w, h);
}

(double, Offset) _fit(Size s) {
  final k = (s.width / 724 < s.height / 1448) ? s.width / 724 : s.height / 1448;
  return (k, Offset((s.width - 724 * k) / 2, (s.height - 1448 * k) / 2));
}

class _Map extends StatefulWidget {
  final Size size;
  final List<(String, Path)> paths;
  final Map<String, Color?> colors;
  final Color base, line;
  const _Map(this.size, this.paths, this.colors, this.base, this.line);
  @override
  State<_Map> createState() => _MapState();
}

class _MapState extends State<_Map> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  Map<String, Color?> _from = const {};
  bool _first = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first) {
      _first = false;
      calm(context) ? _c.value = 1 : _c.forward();
    }
  }

  @override
  void didUpdateWidget(_Map o) {
    super.didUpdateWidget(o);
    if (mapEquals(o.colors, widget.colors)) return;
    _from = _mix(o.colors, o.base);
    calm(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  Map<String, Color?> _mix(Map<String, Color?> to, Color base) {
    final t = effects.transform(_c.value);
    return {for (final e in to.entries) e.key: Color.lerp(_from[e.key] ?? base, e.value ?? base, t)};
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => CustomPaint(
      size: widget.size,
      painter: _MapPainter(widget.paths, _mix(widget.colors, widget.base), widget.base, widget.line),
    ),
  );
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
  bool shouldRepaint(_MapPainter old) =>
      old.base != base || old.line != line || old.paths != paths || !mapEquals(old.colors, colors);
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
