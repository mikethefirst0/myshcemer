import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../anim/figure.dart';
import '../data/content.dart';
import '../palette.dart';
import 'motion.dart';

/// Большая анимация с паузой и замедлением.
class AnimView extends StatefulWidget {
  final String anim, label;
  final double height;
  final bool controls;
  final double radius;
  const AnimView(this.anim, {super.key, required this.label, this.height = 260, this.controls = true, this.radius = 0});
  @override
  State<AnimView> createState() => _AnimViewState();
}

class _AnimViewState extends State<AnimView> with SingleTickerProviderStateMixin {
  late final Ticker _t;
  final _ms = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  double _speed = 1;
  bool _play = true, _init = false;

  @override
  void initState() {
    super.initState();
    _t = createTicker((d) {
      if (_play) _ms.value += (d - _last).inMicroseconds / 1000 * _speed;
      _last = d;
    })..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      if (MediaQuery.disableAnimationsOf(context)) _play = false;
    }
  }

  @override
  void didUpdateWidget(AnimView o) {
    super.didUpdateWidget(o);
    if (o.anim != widget.anim) _ms.value = 0;
  }

  @override
  void dispose() {
    _t.dispose();
    _ms.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Анимация: ${widget.label}',
    image: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Container(
        height: widget.height,
        color: Stage.bg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              // Под кнопками оставляем полосу, чтобы они не закрывали фигуру.
              padding: EdgeInsets.fromLTRB(0, 2, 0, widget.controls ? 52 : 6),
              child: ValueListenableBuilder(
                valueListenable: _ms,
                builder: (_, ms, _) => _Frame(widget.anim, ms.round()),
              ),
            ),
            if (widget.controls)
              Positioned(
                right: 14,
                bottom: 4,
                child: Row(
                  children: [
                    _btn(
                      _speed == 1 ? '1×' : '½×',
                      null,
                      'Скорость',
                      () => setState(() => _speed = _speed == 1 ? .5 : 1),
                    ),
                    const SizedBox(width: 6),
                    _btn(
                      null,
                      _play ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      _play ? 'Пауза' : 'Пуск',
                      () => setState(() => _play = !_play),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _btn(String? t, IconData? i, String tip, VoidCallback f) => Tooltip(
    message: tip,
    child: Material(
      color: Stage.panel.withValues(alpha: .9),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          tick();
          f();
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: t != null
                ? Text(
                    t,
                    style: const TextStyle(color: Stage.cream, fontWeight: FontWeight.w600),
                  )
                : Icon(i, color: Stage.cream),
          ),
        ),
      ),
    ),
  );
}

class _Frame extends StatelessWidget {
  final String anim;
  final int ms;
  const _Frame(this.anim, this.ms);
  @override
  Widget build(BuildContext context) {
    Theme.of(context); // перерисовка при смене палитры
    final id = anim.substring(2);
    if (anim.startsWith('f:')) {
      return RepaintBoundary(
        child: CustomPaint(painter: FigurePainter(Content.I.figs[id]!, ms), size: Size.infinite),
      );
    }
    final n = id == '3645' ? 2 : 3;
    final seq = n == 2 ? const [0, 1] : const [0, 1, 2, 1];
    // Крайние положения держим дольше.
    final durs = n == 2 ? const [900, 900] : const [800, 450, 900, 450];
    var t = ms % durs.reduce((a, b) => a + b), f = 0;
    for (var i = 0; i < seq.length; i++) {
      if (t < durs[i]) {
        f = seq[i];
        break;
      }
      t -= durs[i];
    }
    return Stack(
      fit: StackFit.expand,
      children: [for (var i = 0; i < n; i++) Visibility.maintain(visible: i == f, child: _svg(id, i))],
    );
  }
}

Widget _svg(String id, int f) => SvgPicture.asset('assets/svg/${id}_$f.svg', fit: BoxFit.contain);

/// Неподвижная миниатюра для списков.
class AnimThumb extends StatelessWidget {
  final String anim;
  final double size;
  final double? width;
  final double radius;
  const AnimThumb(this.anim, {super.key, this.size = 76, this.width, this.radius = 16});
  @override
  Widget build(BuildContext context) {
    Theme.of(context); // перерисовка при смене палитры
    final id = anim.substring(2);
    Widget w;
    if (anim.startsWith('f:')) {
      final s = Content.I.figs[id]!;
      final ms = s.frames.length > 1 ? s.frames[0].hold + s.frames[1].move + 1 : 0;
      w = CustomPaint(painter: FigurePainter(s, ms), size: Size.infinite);
    } else {
      w = _svg(id, id == '3645' ? 1 : 2);
    }
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Container(
            width: width ?? size,
            height: size,
            color: Stage.bg,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: w,
          ),
        ),
      ),
    );
  }
}

/// Секундный тик для таймеров без дрейфа.
class Ticking {
  Timer? _t;
  void start(VoidCallback f) => _t ??= Timer.periodic(const Duration(milliseconds: 200), (_) => f());
  void stop() {
    _t?.cancel();
    _t = null;
  }
}
