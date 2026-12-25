import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Собственный движок анимации: шарнирная фигура, у которой заданы опорные
/// точки (таз, кисти, стопы), а колени и локти вычисляются обратной кинематикой.
/// Единицы — сантиметры, пол на y = 0, ось y направлена вверх.
class Stage {
  static const bg = Color(0xFF103C46);
  static const cream = Color(0xFFF4F2ED);
  static const far = Color(0xFFA6BABA);
  static const cloth = Color(0xFFD3D6CB);
  static const muscle = Color(0xFFFF7A3D);
  static const prop = Color(0xFF7FA3AA);
  static const band = Color(0xFF5FD0B2);
}

class FigureFrame {
  final int move, hold;
  final Map<String, List<double>> v;
  FigureFrame(this.move, this.hold, this.v);
}

class FigureSpec {
  final String id, view;
  final List<String> highlight;
  final List<Map<String, dynamic>> props;
  final List<FigureFrame> frames;
  final List<double>? cam;
  late final int totalMs = frames.fold(0, (a, f) => a + f.move + f.hold);
  late final Rect bounds = _bounds();

  FigureSpec(this.id, this.view, this.highlight, this.props, this.frames, this.cam);

  factory FigureSpec.fromJson(String id, Map<String, dynamic> j) => FigureSpec(
    id,
    j['v'] as String,
    (j['hl'] as List).cast<String>(),
    (j['props'] as List).cast<Map<String, dynamic>>(),
    [
      for (final f in j['k'] as List)
        FigureFrame(f['m'] as int, f['h'] as int, {
          for (final e in (f['v'] as Map<String, dynamic>).entries)
            e.key: [for (final n in e.value as List) (n as num).toDouble()],
        }),
    ],
    j['cam'] == null ? null : [for (final n in j['cam'] as List) (n as num).toDouble()],
  );

  /// Поза в момент времени t (мс) с плавным разгоном и торможением.
  Map<String, List<double>> at(int ms) {
    if (frames.length == 1) return frames.first.v;
    var t = ms % totalMs;
    for (var i = 0; i < frames.length; i++) {
      final cur = frames[i];
      if (t < cur.hold) return cur.v;
      t -= cur.hold;
      final next = frames[(i + 1) % frames.length];
      if (t < next.move) {
        final k = Curves.easeInOutSine.transform(t / next.move);
        return {
          for (final key in cur.v.keys)
            key: [for (var n = 0; n < cur.v[key]!.length; n++) cur.v[key]![n] + (next.v[key]![n] - cur.v[key]![n]) * k],
        };
      }
      t -= next.move;
    }
    return frames.first.v;
  }

  Rect _bounds() {
    if (cam != null) {
      return Rect.fromLTRB(cam![0], cam![1], cam![2], cam![3]);
    }
    if (view == 'foot') return const Rect.fromLTRB(-62, -14, 78, 92);
    if (view == 'hand' || view == 'palm') return const Rect.fromLTRB(-78, -52, 72, 56);
    double l = 1e9, r = -1e9, b = 1e9, t = -1e9;
    void add(Offset o, double pad) {
      l = math.min(l, o.dx - pad);
      r = math.max(r, o.dx + pad);
      b = math.min(b, o.dy - pad);
      t = math.max(t, o.dy + pad);
    }

    for (final f in frames) {
      final j = Joints(f.v, view);
      for (final o in j.all) {
        add(o, 10);
      }
      add(j.head, 14);
    }
    for (final p in props) {
      final x = (p['x'] as num?)?.toDouble();
      final k = p['k'];
      if (k == 'chair') {
        add(Offset(x! - 20, 0), 2);
        add(Offset(x, 92), 2);
      } else if (k == 'wall') {
        add(Offset(x!, 60), 4);
      } else if (k == 'box' || k == 'table') {
        add(Offset(x!, 0), 2);
        add(Offset(x + (p['w'] as num), (p['h'] as num).toDouble()), 2);
      } else if (k == 'post') {
        add(Offset(x!, (p['h'] as num).toDouble()), 4);
      }
    }
    if (view != 'top') b = -6;
    return Rect.fromLTRB(l, b, r, t);
  }
}

double _rad(double d) => d * math.pi / 180;
Offset _dir(double deg) => Offset(math.cos(_rad(deg)), math.sin(_rad(deg)));
Offset _rot(Offset o, double deg) {
  final c = math.cos(_rad(deg)), s = math.sin(_rad(deg));
  return Offset(o.dx * c - o.dy * s, o.dx * s + o.dy * c);
}

class Joints {
  static const torso = 48.0, thigh = 43.0, shin = 41.0, upper = 29.0, fore = 25.0;
  final Map<String, List<double>> v;
  final String view;
  late Offset pelvis, neck, head, headBase, mid;
  late Offset rs, ls, rh, lh; // плечи и тазобедренные
  late Offset re, le, rw, lw; // локти и запястья
  late Offset rk, lk, ra, la; // колени и лодыжки
  late double t, rf, lf, headA;
  bool get front => view != 's';

  Joints(this.v, this.view) {
    final p = v['p'] ?? const [0, 90];
    pelvis = Offset(p[0], p[1]);
    t = _n('t', 90);
    final d = _dir(t);
    neck = pelvis + d * torso;
    final n = Offset(d.dy, -d.dx); // вперёд (вид сбоку) либо влево фигуры (спереди)
    mid = pelvis + d * (torso * .5) - n * _n('c', 0);
    final sw = _n('sw', 17);
    rs = front ? neck - n * sw - d * 3 : neck - d * 4 + n * _n('ss', 0);
    ls = front ? neck + n * sw - d * 3 : neck - d * 4 + n * _n('ss', 0);
    final hw = _n('hw', 8);
    rh = front ? pelvis - n * hw : pelvis;
    lh = front ? pelvis + n * hw : pelvis;
    headA = t - _n('h', 0);
    headBase = neck + d * 2;
    head = neck + _dir(headA) * 20 + n * _n('hs', 0);
    final a1 = _limb(rs, v['ra']!, upper, fore, front ? -1 : -1);
    final a2 = _limb(ls, v['la']!, upper, fore, front ? 1 : -1);
    re = a1.$1;
    rw = a1.$2;
    le = a2.$1;
    lw = a2.$2;
    final l1 = _limb(rh, v['rl']!, thigh, shin, front ? -1 : 1);
    final l2 = _limb(lh, v['ll']!, thigh, shin, 1);
    rk = l1.$1;
    ra = l1.$2;
    lk = l2.$1;
    la = l2.$2;
    rf = _n('rf', 0);
    lf = _n('lf', 0);
  }

  double _n(String k, double d) => v[k]?.first ?? d;

  (Offset, Offset) _limb(Offset o, List<double> s, double a, double b, int def) {
    final target = Offset(s[0], s[1]);
    if (s.length == 4) return (Offset(s[2], s[3]), target);
    final bend = s.length > 2 ? s[2] : def.toDouble();
    var d = target - o;
    var len = d.distance;
    if (len < 1e-3) {
      d = const Offset(0, -1);
      len = 1;
    }
    final u = d / len;
    final l = len.clamp((a - b).abs() + .5, a + b - .05);
    final end = o + u * l;
    final x = (a * a - b * b + l * l) / (2 * l);
    // почти выпрямленную конечность рисуем прямой
    final h = math.sqrt(math.max(0, a * a - x * x)) * math.min(1.0, (a + b - l) / (.03 * (a + b)));
    final n = Offset(-u.dy, u.dx);
    return (o + u * x + n * h * bend.sign, end);
  }

  Offset named(String s) => switch (s) {
    'rh' => rw,
    'lh' => lw,
    'rk' => rk,
    'lk' => lk,
    'ra' => ra,
    'la' => la,
    're' => re,
    'le' => le,
    'rs' => rs,
    'ls' => ls,
    'head' => head,
    _ => pelvis,
  };

  List<Offset> get all => [pelvis, neck, rs, ls, re, le, rw, lw, rk, lk, ra, la];
}

class FigurePainter extends CustomPainter {
  final FigureSpec spec;
  final int ms;
  final double pulse;
  FigurePainter(this.spec, this.ms) : pulse = .72 + .28 * math.sin(ms / 1000 * math.pi * 1.4);

  final _fill = Paint()..isAntiAlias = true;
  final _line = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  bool shouldRepaint(FigurePainter o) => o.ms != ms || o.spec != spec;

  @override
  void paint(Canvas c, Size size) {
    final b = spec.bounds;
    final w = math.max(b.width, 60.0), h = math.max(b.height, 60.0);
    final k = math.min(size.width * .92 / w, size.height * .92 / h);
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate(size.width / 2, size.height / 2);
    c.scale(k, -k);
    c.translate(-(b.left + b.width / 2), -(b.top + b.height / 2));
    final pose = spec.at(ms);
    switch (spec.view) {
      case 'foot':
        _foot(c, pose);
      case 'hand':
        _hand(c, pose);
      case 'palm':
        _palm(c, pose);
      default:
        _body(c, Joints(pose, spec.view), size.width / k);
    }
    c.restore();
  }

  void _shape(Canvas c, Path p, Color color) {
    _line
      ..color = Stage.bg
      ..strokeWidth = 1.8;
    c.drawPath(p, _line);
    _fill.color = color;
    c.drawPath(p, _fill);
  }

  /// Сужающаяся капсула между двумя точками.
  Path _taper(Offset a, Offset b, double ra, double rb) {
    final d = b - a;
    final len = d.distance;
    if (len < .5) return Path()..addOval(Rect.fromCircle(center: a, radius: math.max(ra, rb)));
    final ang = math.atan2(d.dy, d.dx);
    return Path()
      ..arcTo(Rect.fromCircle(center: a, radius: ra), ang + math.pi / 2, math.pi, true)
      ..arcTo(Rect.fromCircle(center: b, radius: rb), ang - math.pi / 2, math.pi, false)
      ..close();
  }

  /// Тело переменной толщины вдоль квадратичной кривой.
  Path _spine(Offset a, Offset m, Offset b, List<double> r) {
    final ctrl = m * 2 - (a + b) / 2;
    final left = <Offset>[], right = <Offset>[];
    const n = 16;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      final p = a * ((1 - t) * (1 - t)) + ctrl * (2 * t * (1 - t)) + b * (t * t);
      var d = (ctrl - a) * (2 * (1 - t)) + (b - ctrl) * (2 * t);
      d = d / math.max(d.distance, .01);
      final x = t * (r.length - 1);
      final i0 = x.floor().clamp(0, r.length - 2);
      final f = Curves.easeInOutSine.transform((x - i0).clamp(0, 1));
      final rad = r[i0] + (r[i0 + 1] - r[i0]) * f;
      final nn = Offset(-d.dy, d.dx);
      left.add(p + nn * rad);
      right.add(p - nn * rad);
    }
    final path = Path()..addPolygon([...left, ...right.reversed], true);
    final caps = Path()
      ..addOval(Rect.fromCircle(center: a, radius: r.first))
      ..addOval(Rect.fromCircle(center: b, radius: r.last));
    return Path.combine(PathOperation.union, path, caps);
  }

  void _leg(Canvas c, Offset hip, Offset k, Offset a, double foot, Color col, bool front, int side) {
    _footShape(c, a, foot, col, front, side);
    _shape(c, _taper(k, a, 5.6, 3.4), col);
    _shape(c, _taper(hip, k, 8.6, 5.8), col);
    // шорты
    final mid = hip + (k - hip) * .52;
    _shape(c, _taper(hip, mid, 9.3, 8.0), col == Stage.far ? const Color(0xFF9DA7A6) : Stage.cloth);
  }

  void _footShape(Canvas c, Offset a, double ang, Color col, bool front, int side) {
    if (front) {
      final o = _rot(const Offset(0, -4), ang);
      final p = Path()..addOval(Rect.fromCenter(center: a + o + Offset(side * 1.5, 0), width: 10.5, height: 10));
      _shape(c, p, col);
      return;
    }
    Offset f(double x, double y) => a + _rot(Offset(x, y), ang);
    final p = Path()..moveTo(f(-4, 2).dx, f(-4, 2).dy);
    void q(Offset m, Offset e) => p.quadraticBezierTo(m.dx, m.dy, e.dx, e.dy);
    q(f(-8, -4), f(-5.5, -7));
    p.lineTo(f(14, -7).dx, f(14, -7).dy);
    q(f(18.5, -6.6), f(15.5, -3.4));
    q(f(8, -1), f(4, 2.5));
    p.close();
    _shape(c, p, col);
  }

  void _arm(Canvas c, Offset s, Offset e, Offset w, Color col) {
    final d = w - e;
    final u = d.distance < .1 ? const Offset(0, -1) : d / d.distance;
    _shape(c, _taper(w + u * 1.5, w + u * 6, 3.2, 2.6), col);
    _shape(c, _taper(e, w, 4.0, 2.7), col);
    _shape(c, _taper(s, e, 5.4, 4.1), col);
  }

  void _body(Canvas c, Joints j, double viewW) {
    final front = j.front;
    final cx = spec.bounds.center.dx;
    if (spec.view != 'top') {
      _line
        ..color = Stage.prop.withValues(alpha: .55)
        ..strokeWidth = 1;
      c.drawLine(Offset(cx - viewW / 2, 0), Offset(cx + viewW / 2, 0), _line);
    }
    for (final p in spec.props) {
      if (p['z'] != 1) _prop(c, p, j);
    }
    final far = front ? Stage.cream : Stage.far;
    if (!front) {
      _arm(c, j.ls, j.le, j.lw, far);
      _leg(c, j.lh, j.lk, j.la, j.lf, far, false, 1);
    } else {
      _leg(c, j.lh, j.lk, j.la, j.lf, far, true, 1);
    }
    if (front) _leg(c, j.rh, j.rk, j.ra, j.rf, Stage.cream, true, -1);
    // шея
    final skull = j.head;
    _shape(c, _taper(j.headBase, skull - _dir(j.headA) * 6, 5, 4.6), Stage.cream);
    // корпус
    final torso = _spine(
      j.pelvis,
      j.mid,
      j.neck - _dir(j.t) * 4,
      front ? const [11.5, 10.8, 12.5, 15.5, 13] : const [9.2, 8.2, 9.8, 10.6, 6.4],
    );
    _shape(c, torso, Stage.cream);
    final hipCloth = _spine(
      j.pelvis - _dir(j.t) * 1,
      j.pelvis + _dir(j.t) * 4,
      j.pelvis + _dir(j.t) * 9,
      front ? const [11.8, 11.4] : const [9.4, 8.8],
    );
    _shape(c, hipCloth, Stage.cloth);
    // голова
    _head(c, skull, j.headA, front);
    if (!front) _leg(c, j.rh, j.rk, j.ra, j.rf, Stage.cream, false, -1);
    for (final h in spec.highlight.where((h) => !_armZones.contains(h.split(':').first))) {
      _zone(c, h, j);
    }
    if (front) _arm(c, j.ls, j.le, j.lw, far);
    _arm(c, j.rs, j.re, j.rw, Stage.cream);
    for (final h in spec.highlight.where((h) => _armZones.contains(h.split(':').first))) {
      _zone(c, h, j);
    }
    for (final p in spec.props) {
      if (p['z'] == 1) _prop(c, p, j);
    }
  }

  void _head(Canvas c, Offset o, double ang, bool front) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(_rad(ang - 90));
    final p = Path();
    if (front) {
      p.addOval(Rect.fromCenter(center: Offset.zero, width: 17.5, height: 22.5));
      _shape(c, p, Stage.cream);
      final hair = Path()
        ..moveTo(-8.6, 2)
        ..quadraticBezierTo(-10, 12, 0, 12.2)
        ..quadraticBezierTo(10, 12, 8.6, 2)
        ..quadraticBezierTo(6, 7.5, 0, 7)
        ..quadraticBezierTo(-6, 7.5, -8.6, 2)
        ..close();
      _fill.color = const Color(0xFF54707B);
      c.drawPath(hair, _fill);
    } else {
      p
        ..moveTo(-3, -9.5)
        ..quadraticBezierTo(-10.5, -6, -10, 2)
        ..quadraticBezierTo(-9, 12, 1, 11.6)
        ..quadraticBezierTo(9.4, 11, 9.4, 3)
        ..lineTo(11.6, -1.4)
        ..lineTo(9.3, -2.6)
        ..lineTo(9, -6.5)
        ..quadraticBezierTo(8, -11, 3, -10.4)
        ..close();
      _shape(c, p, Stage.cream);
      final hair = Path()
        ..moveTo(-6.6, -6)
        ..quadraticBezierTo(-11.4, 0, -9.8, 5)
        ..quadraticBezierTo(-7.4, 12.6, 1, 12.2)
        ..quadraticBezierTo(8, 12, 9, 6)
        ..quadraticBezierTo(4, 8, -1, 6)
        ..quadraticBezierTo(-1.6, 0, -4.6, -2)
        ..close();
      _fill.color = const Color(0xFF54707B);
      c.drawPath(hair, _fill);
    }
    c.restore();
  }

  static const _armZones = {'delt', 'cuff', 'biceps', 'tri', 'fore', 'delts'};

  /// Подсветка мышцы: овал вдоль сегмента со смещением к передней или задней стороне.
  void _zone(Canvas c, String spec, Joints j) {
    final parts = spec.split(':');
    final z = parts[0];
    final sides = parts.length > 1 ? [parts[1]] : (j.front ? ['r', 'l'] : ['r']);
    final front = j.front;
    final up = _dir(j.t);
    final fwd = Offset(up.dy, -up.dx);
    void blob(Offset a, Offset b, double r1, [double? r2]) {
      final p = _taper(a, b, r1, r2 ?? r1 * .7);
      _fill.color = Stage.muscle.withValues(alpha: pulse);
      c.drawPath(p, _fill);
      _line
        ..color = Stage.bg.withValues(alpha: .35)
        ..strokeWidth = .6;
      c.drawPath(p, _line);
    }

    Offset tor(double t, double off) {
      final a = j.pelvis, b = j.neck - up * 4, ctrl = j.mid * 2 - (a + b) / 2;
      return a * ((1 - t) * (1 - t)) + ctrl * (2 * t * (1 - t)) + b * (t * t) + fwd * off;
    }

    for (final s in sides) {
      final r = s == 'r';
      final sg = r ? -1.0 : 1.0;
      final hip = r ? j.rh : j.lh, k = r ? j.rk : j.lk, a = r ? j.ra : j.la;
      final sh = r ? j.rs : j.ls, e = r ? j.re : j.le, w = r ? j.rw : j.lw;
      Offset seg(Offset p, Offset q, double t, double off) {
        final d = q - p;
        final u = d / math.max(d.distance, .01);
        return p + d * t + Offset(-u.dy, u.dx) * (front ? off.abs() * sg * (off < 0 ? -1 : 1) : off);
      }

      switch (z) {
        case 'quad':
          blob(seg(hip, k, .28, front ? 0 : 3.6), seg(hip, k, .82, front ? 0 : 2.4), 4.2, 3);
        case 'ham':
          blob(seg(hip, k, .3, front ? 0 : -3.6), seg(hip, k, .85, front ? 0 : -2.4), 3.9, 2.6);
        case 'addu':
          blob(seg(hip, k, .2, front ? -4 : 0), seg(hip, k, .62, front ? -2.6 : 0), 3, 2.2);
        case 'glute':
          front
              ? blob(hip + up * 1, hip - up * 4, 6, 5)
              : blob(j.pelvis - fwd * 4.6 + up * 3, j.pelvis - fwd * 5 - up * 3, 4.8, 4.6);
        case 'gmed':
          front
              ? blob(j.pelvis + fwd * (sg * 9.5) + up * 7, j.pelvis + fwd * (sg * 10.5) + up * 1, 3.2, 3)
              : blob(j.pelvis + up * 7 - fwd * 1.5, j.pelvis + up * 2 - fwd * 1, 4, 3.4);
        case 'deep':
          front
              ? blob(j.pelvis + fwd * (sg * 4) + up * 1, j.pelvis + fwd * (sg * 10) - up * 2, 2.6, 2.2)
              : blob(j.pelvis - fwd * 5, j.pelvis - up * 2, 3, 2.4);
        case 'hipflex':
          front
              ? blob(j.pelvis + fwd * (sg * 5) + up * 7, hip + (k - hip) * .16, 2.8, 2.6)
              : blob(j.pelvis + fwd * 4 + up * 6, hip + (k - hip) * .2 + fwd * 1.5, 3, 2.8);
        case 'calf':
          blob(seg(k, a, .1, front ? 1 : -2.4), seg(k, a, .48, front ? .8 : -2), 3.6, 2.6);
        case 'soleus':
          blob(seg(k, a, .42, front ? 0 : -1.6), seg(k, a, .8, front ? 0 : -1), 2.8, 1.8);
        case 'tib':
          blob(seg(k, a, .14, front ? -.6 : 2), seg(k, a, .68, front ? -.4 : 1.4), 2.5, 1.5);
        case 'peron':
          blob(seg(k, a, .14, front ? 3 : 0), seg(k, a, .78, front ? 1.8 : 0), 2.2, 1.4);
        case 'tibp':
          blob(seg(k, a, .3, front ? -3 : -1), seg(k, a, .92, front ? -2 : -1.4), 2, 1.4);
        case 'foot':
          front
              ? blob(a - up * 5 - fwd * 2, a - up * 5 + fwd * 2, 2.4, 2.4)
              : blob(
                  a + _rot(const Offset(-1, -5.6), r ? j.rf : j.lf),
                  a + _rot(const Offset(10, -5.6), r ? j.rf : j.lf),
                  1.5,
                  1.5,
                );
        case 'abs':
          if (front) {
            if (r) blob(tor(.28, 0), tor(.7, 0), 5, 5.4);
          } else {
            blob(tor(.2, 5.2), tor(.68, 6.2), 3, 3.2);
          }
        case 'deepcore':
          if (r) blob(tor(.22, front ? 0 : 1), tor(.4, front ? 0 : 1), front ? 8.4 : 6, front ? 8.6 : 6.2);
        case 'obl':
          front ? blob(tor(.3, sg * 7.4), tor(.62, sg * 9.4), 3, 3.2) : blob(tor(.24, 1), tor(.6, 2), 4, 4.6);
        case 'ql':
          front ? blob(tor(.2, sg * 6), tor(.45, sg * 6), 2.6, 2.8) : blob(tor(.2, -2.6), tor(.45, -3), 3, 3);
        case 'erector':
          if (front) {
            blob(tor(.2, sg * 3.4), tor(.8, sg * 3.6), 2.3, 2.3);
          } else {
            blob(tor(.14, -5.2), tor(.62, -6.4), 2.8, 3);
          }
        case 'midback':
          front ? blob(tor(.86, sg * 3), tor(.72, sg * 9.5), 3.2, 2.8) : blob(tor(.66, -6), tor(.94, -4.4), 3.2, 3);
        case 'lowtrap':
          front ? blob(tor(.55, sg * 2), tor(.86, sg * 9), 2.2, 2.6) : blob(tor(.5, -6), tor(.82, -5.4), 2.8, 2.8);
        case 'lat':
          front ? blob(tor(.4, sg * 8), tor(.8, sg * 12.6), 3, 3.4) : blob(tor(.4, -4), tor(.82, -3.4), 3.6, 4);
        case 'serr':
          front ? blob(tor(.58, sg * 11.6), tor(.76, sg * 13), 2.4, 2.4) : blob(tor(.55, 2), tor(.78, 0), 3.4, 3);
        case 'chest':
          front ? blob(tor(.8, sg * 4.6), tor(.88, sg * 10.6), 4.6, 3.6) : blob(tor(.7, 6), tor(.92, 4), 3.6, 3);
        case 'uptrap':
          front
              ? blob(j.neck + up * 5 + fwd * (sg * 4), sh + up * 3.4 - fwd * (sg * 3), 2, 2.6)
              : blob(j.neck + up * 7 - fwd * 3.4, j.neck - up * 3 - fwd * 4.6, 2.2, 3);
        case 'neckf':
          if (r) blob(j.neck + up * 1 + fwd * 3, j.head - _dir(j.headA) * 9 + fwd * 2.6, 2, 1.8);
        case 'neckb':
          if (r) blob(j.neck + up * 1 - fwd * 3.2, j.head - _dir(j.headA) * 4 - fwd * 5.4, 2.2, 2.2);
        case 'necks':
          blob(
            j.neck + up * 1 + fwd * (front ? sg * 3 : 0),
            j.head - _dir(j.headA) * 9 + fwd * (front ? sg * 3.4 : 0),
            1.9,
            1.7,
          );
        case 'delt':
          blob(sh, seg(sh, e, .3, front ? 1.6 : 0), 4.6, 3.4);
        case 'cuff':
          blob(sh + up * 1.5 - fwd * (front ? sg * 4 : 4), sh, 2.8, 2.6);
        case 'biceps':
          blob(seg(sh, e, .34, front ? 0 : 1.6), seg(sh, e, .84, front ? 0 : 1.2), 2.9, 2.2);
        case 'tri':
          blob(seg(sh, e, .28, front ? 0 : -1.8), seg(sh, e, .8, front ? 0 : -1.2), 2.9, 2.2);
        case 'fore':
          blob(seg(e, w, .1, 0), seg(e, w, .7, 0), 2.7, 1.8);
      }
    }
  }

  Offset _pt(dynamic s, Joints j) =>
      s is String ? j.named(s) : Offset((s[0] as num).toDouble(), (s[1] as num).toDouble());

  void _prop(Canvas c, Map<String, dynamic> p, Joints j) {
    double n(String k, [double d = 0]) => (p[k] as num?)?.toDouble() ?? d;
    _line
      ..color = Stage.prop
      ..strokeWidth = 2.6;
    switch (p['k']) {
      case 'chair':
        final x = n('x'), s = n('seat', 44);
        final back = p['front'] == 1;
        if (back) {
          _shape(
            c,
            Path()..addRRect(RRect.fromLTRBR(x - 19, s - 3, x + 19, s + 2, const Radius.circular(2))),
            Stage.prop,
          );
          c.drawLine(Offset(x - 16, s - 3), Offset(x - 16, 1), _line);
          c.drawLine(Offset(x + 16, s - 3), Offset(x + 16, 1), _line);
        } else {
          c.drawLine(Offset(x - 16, s), Offset(x - 20, s + 46), _line);
          c.drawLine(Offset(x - 15, s), Offset(x - 17, 1), _line);
          c.drawLine(Offset(x + 20, s), Offset(x + 21, 1), _line);
          _shape(
            c,
            Path()..addRRect(RRect.fromLTRBR(x - 18, s - 4, x + 23, s + 1, const Radius.circular(2))),
            Stage.prop,
          );
        }
      case 'wall':
        c.drawLine(Offset(n('x'), 0), Offset(n('x'), 260), _line..strokeWidth = 3);
      case 'mat':
        _shape(
          c,
          Path()..addRRect(RRect.fromLTRBR(n('x'), -3.5, n('x') + n('w'), 0, const Radius.circular(1.6))),
          const Color(0xFF33727B),
        );
      case 'mattop':
        _shape(
          c,
          Path()..addRRect(RRect.fromLTRBR(-34, n('y0', -6), 34, n('y1', 180), const Radius.circular(4))),
          const Color(0xFF1F5661),
        );
      case 'box':
        _shape(
          c,
          Path()..addRRect(RRect.fromLTRBR(n('x'), 0, n('x') + n('w'), n('h'), const Radius.circular(2))),
          Stage.prop,
        );
      case 'table':
        final x = n('x'), w = n('w'), h = n('h');
        _shape(c, Path()..addRRect(RRect.fromLTRBR(x, h - 4, x + w, h, const Radius.circular(1.5))), Stage.prop);
        c.drawLine(Offset(x + w - 6, h - 4), Offset(x + w - 6, 1), _line);
        if (p['legs'] == 2) c.drawLine(Offset(x + 6, h - 4), Offset(x + 6, 1), _line);
      case 'post':
        c.drawLine(Offset(n('x'), 0), Offset(n('x'), n('h')), _line..strokeWidth = 3.2);
      case 'rail':
        c.drawLine(Offset(n('x') - n('w'), n('h')), Offset(n('x') + n('w'), n('h')), _line..strokeWidth = 3.4);
      case 'band':
        _line
          ..color = Stage.band
          ..strokeWidth = 2.2;
        c.drawLine(_pt(p['a'], j), _pt(p['b'], j), _line);
      case 'ball':
        final o = _pt(p['at'], j) + Offset(n('dx'), n('dy'));
        _shape(c, Path()..addOval(Rect.fromCircle(center: o, radius: n('r'))), Stage.band);
      case 'db':
        final o = _pt(p['at'], j) + Offset(n('dx'), n('dy', -4));
        _shape(
          c,
          Path()..addRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 9, height: 7), const Radius.circular(2)),
          ),
          Stage.band,
        );
      case 'towel':
        _shape(
          c,
          Path()..addOval(Rect.fromCenter(center: Offset(n('x'), n('y')), width: n('w'), height: n('h'))),
          Stage.band,
        );
      case 'arr':
        final a = _pt(p['a'], j), b = _pt(p['b'], j);
        final d = b - a;
        final u = d / math.max(d.distance, .01), q = Offset(-u.dy, u.dx);
        _line
          ..color = Stage.muscle.withValues(alpha: pulse)
          ..strokeWidth = 2;
        c.drawLine(a, b, _line);
        c.drawLine(b, b - u * 5 + q * 3.4, _line);
        c.drawLine(b, b - u * 5 - q * 3.4, _line);
    }
  }

  // Стопа крупным планом: arch — подъём свода, toe — угол пальцев, curl — сгибание пальцев.
  void _foot(Canvas c, Map<String, List<double>> v) {
    double g(String k) => v[k]?.first ?? 0;
    final arch = g('arch'), toe = g('toe'), curl = g('curl'), heel = g('heel');
    _line
      ..color = Stage.prop.withValues(alpha: .7)
      ..strokeWidth = 1.2;
    c.drawLine(const Offset(-200, 0), const Offset(200, 0), _line);
    if (spec.props.any((p) => p['k'] == 'towelflat')) {
      final shrink = curl * 16;
      final p = Path()..moveTo(18, -.5);
      final end = 112 - shrink;
      for (var i = 0; i <= 24; i++) {
        final t = i / 24;
        p.lineTo(18 + (end - 18) * t, 1.2 + (t > .25 ? curl * 3.4 * (1 + math.sin(t * 34)) : 0));
      }
      _line
        ..color = Stage.band
        ..strokeWidth = 3;
      c.drawPath(p, _line);
    }
    c.save();
    c.translate(34, 0);
    c.rotate(-_rad(heel));
    c.translate(-34, 0);
    // пальцы
    final kn = Offset(38 - arch * 2, 5.5);
    final mid = kn + _rot(Offset(12 - curl * 2, curl * 6), toe);
    final tip = mid + _rot(Offset(10 - curl * 5, -curl * 11), toe);
    _shape(c, _taper(mid, tip, 4.8, 3.8), Stage.cream);
    _shape(c, _taper(kn, mid, 6, 5), Stage.cream);
    final a = arch * 11;
    final p = Path()
      ..moveTo(-34, 92)
      ..lineTo(-34, 44)
      ..quadraticBezierTo(-46, 24, -44, 8)
      ..quadraticBezierTo(-42, 0, -32, 0)
      ..quadraticBezierTo(-20, 0, -14, 3 + a * .6)
      ..quadraticBezierTo(4, 6 + a, 20, 2 + a * .4)
      ..quadraticBezierTo(28, -.6, 38 - arch * 2, 0)
      ..quadraticBezierTo(46 - arch * 2, 3, 42 - arch * 2, 11)
      ..quadraticBezierTo(18, 24 + a * .6, 4, 34 + a * .5)
      ..quadraticBezierTo(-6, 42, -8, 54)
      ..lineTo(-8, 92)
      ..close();
    _shape(c, p, Stage.cream);
    _line
      ..color = Stage.bg.withValues(alpha: .5)
      ..strokeWidth = 1.2;
    c.drawArc(Rect.fromCircle(center: const Offset(-20, 30), radius: 6), 0, 4.2, false, _line);
    if (spec.highlight.contains('foot')) {
      final m = Path()
        ..moveTo(-26, 7)
        ..quadraticBezierTo(0, 16 + a * 1.2, 32, 7)
        ..quadraticBezierTo(4, 9 + a * 1.1, -26, 7)
        ..close();
      _fill.color = Stage.muscle.withValues(alpha: pulse);
      c.drawPath(m, _fill);
      c.drawPath(_taper(const Offset(-22, 9), Offset(26, 8), 3.4, 2.4).shift(Offset(0, a * .35)), _fill);
    }
    if (spec.highlight.contains('tib')) {
      _fill.color = Stage.muscle.withValues(alpha: pulse);
      c.drawPath(_taper(const Offset(-12, 84), const Offset(-10, 52), 3.4, 2), _fill);
    }
    c.restore();
  }

  // Кисть сбоку: предплечье на опоре, угол запястья w, сжатие curl.
  void _hand(Canvas c, Map<String, List<double>> v) {
    double g(String k) => v[k]?.first ?? 0;
    final w = g('w'), curl = g('curl');
    for (final p in spec.props) {
      if (p['k'] == 'desk') {
        _shape(c, Path()..addRRect(RRect.fromLTRBR(-90, -20, -8, -12, const Radius.circular(2))), Stage.prop);
      }
    }
    final wrist = const Offset(0, 0);
    final u = _dir(w);
    final palm = wrist + u * 24;
    final n = Offset(-u.dy, u.dx);
    final s = g('palmdown') > .5 ? -1.0 : 1.0; // куда сгибаются пальцы
    final f1 = palm + _dir(w + s * curl * 80) * 14;
    final f2 = f1 + _dir(w + s * curl * 185) * 12;
    if (spec.props.any((p) => p['k'] == 'squeeze')) {
      final r = 12 - curl * 3;
      _shape(
        c,
        Path()..addOval(Rect.fromCenter(center: palm + n * (s * 11) + u * 4, width: 26 + curl * 2, height: r * 2)),
        Stage.band,
      );
    }
    if (spec.props.any((p) => p['k'] == 'dbw')) {
      _shape(c, Path()..addOval(Rect.fromCircle(center: palm + n * (s * 7) + u * 3, radius: 9)), Stage.band);
    }
    _shape(c, _taper(f1, f2, 4.2, 3.6), Stage.cream);
    _shape(c, _taper(palm, f1, 5.2, 4.4), Stage.cream);
    _shape(c, _taper(const Offset(-86, 0), wrist, 13, 7.6), Stage.cream);
    _shape(c, _taper(wrist, palm, 7.8, 7), Stage.cream);
    final th = palm - u * 12 + n * (s * 8);
    _shape(c, _taper(palm - u * 16 + n * (s * 3), th + u * (6 - curl * 2) + n * (s * 2), 4, 3.2), Stage.cream);
    _fill.color = Stage.muscle.withValues(alpha: pulse);
    if (spec.highlight.contains('fext')) c.drawPath(_taper(Offset(-72, -6 * s), Offset(-22, -4 * s), 4.6, 2.4), _fill);
    if (spec.highlight.contains('fflex')) c.drawPath(_taper(Offset(-72, 6 * s), Offset(-22, 4 * s), 4.6, 2.4), _fill);
  }

  // Кисть сверху: веер пальцев и щипок, а также поворот предплечья (roll).
  void _palm(Canvas c, Map<String, List<double>> v) {
    double g(String k) => v[k]?.first ?? 0;
    final spread = g('spread'), pinch = g('pinch'), roll = g('roll');
    final sx = math.cos(_rad(roll)).abs() * .62 + .38;
    c.save();
    c.scale(1, sx);
    _shape(c, _taper(const Offset(-86, 0), const Offset(-10, 0), 14, 9), Stage.cream);
    const lens = [30.0, 34.0, 31.0, 24.0];
    final ends = <Offset>[];
    for (var i = 0; i < 4; i++) {
      final base = Offset(20, 11.5 - i * 7.6);
      final ang = (1.5 - i) * (3 + spread * 13) - (i == 0 ? pinch * 14 : 0);
      final len = lens[i] * (i == 0 ? 1 - pinch * .25 : 1);
      final e = base + _dir(ang) * len;
      ends.add(e);
      _shape(c, _taper(base, e, 4.3, 3.4), Stage.cream);
    }
    if (spec.props.any((p) => p['k'] == 'ringband')) {
      _line
        ..color = Stage.band
        ..strokeWidth = 2.6;
      final t = Offset(8, 22 + spread * 8);
      final p = Path()..moveTo(ends[0].dx - 5, ends[0].dy);
      for (var i = 1; i < 4; i++) {
        p.lineTo(ends[i].dx - 5, ends[i].dy);
      }
      p
        ..lineTo(t.dx, t.dy)
        ..close();
      c.drawPath(p, _line);
    }
    final palm = Path()..addRRect(RRect.fromLTRBR(-14, -15, 24, 16, const Radius.circular(8)));
    _shape(c, palm, Stage.cream);
    final tb = const Offset(-2, 12);
    final tm = tb + Offset(8 + pinch * 6, 9 + spread * 5 - pinch * 2);
    final tt = tm + Offset(12 + pinch * 6, 3 + spread * 5 - pinch * 5);
    if (spec.props.any((p) => p['k'] == 'paper')) {
      _shape(c, Path()..addRect(Rect.fromLTRB(tt.dx - 3, tt.dy - 3, tt.dx + 34, tt.dy + 22)), const Color(0xFF8FB9C4));
    }
    _shape(c, _taper(tm, tt, 4.6, 3.8), Stage.cream);
    _shape(c, _taper(tb, tm, 6.6, 4.8), Stage.cream);
    if (spec.props.any((p) => p['k'] == 'hammer')) {
      _shape(c, Path()..addRRect(RRect.fromLTRBR(4, -44, 12, 40, const Radius.circular(3))), Stage.band);
      _shape(c, Path()..addRRect(RRect.fromLTRBR(-4, 34, 20, 48, const Radius.circular(3))), Stage.band);
    }
    _fill.color = Stage.muscle.withValues(alpha: pulse);
    if (spec.highlight.contains('hand')) {
      c.drawPath(_taper(const Offset(2, 13), const Offset(8, 17), 4, 3), _fill);
      for (var i = 0; i < 3; i++) {
        c.drawPath(_taper(Offset(4, 5 - i * 7), Offset(17, 7.4 - i * 7.6), 1.7, 1.3), _fill);
      }
    }
    if (spec.highlight.contains('fore')) {
      c.drawPath(_taper(const Offset(-74, 4), const Offset(-28, 1), 5.4, 3), _fill);
    }
    c.restore();
  }
}
