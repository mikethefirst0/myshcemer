import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Кривые M3 Expressive там, где нужна обычная анимация по времени.
const spatial = Cubic(.38, 1.21, .22, 1), spatialFast = Cubic(.42, 1.67, .21, .9), effects = Cubic(.34, .8, .34, 1);

bool calm(BuildContext c) => MediaQuery.disableAnimationsOf(c);
void tick() => HapticFeedback.selectionClick();

/// Значение догоняет цель пружиной и сохраняет скорость, если цель сменилась на ходу.
class SpringBuilder extends StatefulWidget {
  final double value;
  final double? from;
  final SpringDescription spring;
  final Widget Function(BuildContext, double, Widget?) builder;
  final Widget? child;
  const SpringBuilder({
    super.key,
    required this.value,
    required this.builder,
    this.from,
    this.child,
    this.spring = Springs.expressiveFastSpatial,
  });
  @override
  State<SpringBuilder> createState() => _SpringBuilderState();
}

class _SpringBuilderState extends State<SpringBuilder> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: widget.from ?? widget.value);
  bool _first = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first) {
      _first = false;
      if (widget.from != null) _go();
    }
  }

  @override
  void didUpdateWidget(SpringBuilder o) {
    super.didUpdateWidget(o);
    if (o.value != widget.value) _go();
  }

  void _go() {
    if (calm(context)) {
      _c.value = widget.value;
    } else {
      _c.animateWith(SpringSimulation(widget.spring, _c.value, widget.value, _c.velocity));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _c, builder: (c, w) => widget.builder(c, _c.value, w), child: widget.child);
}

/// Появляется с отскоком: значок выбранной вкладки, галочка.
class Pop extends StatelessWidget {
  final Widget child;
  final double from;
  const Pop({super.key, required this.child, this.from = .6});
  @override
  Widget build(BuildContext context) => SpringBuilder(
    value: 1,
    from: from,
    builder: (_, v, w) => Transform.scale(scale: v, child: w),
    child: child,
  );
}

/// Въезд блоков страницы по очереди. Работает только при открытии, не при прокрутке назад.
class Enter extends StatefulWidget {
  final int order;
  final DateTime? born;
  final Widget child;
  const Enter(this.order, {super.key, this.born, required this.child});
  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final late = widget.born != null && DateTime.now().difference(widget.born!).inMilliseconds > 500;
    final delay = widget.order * 45;
    _c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: delay + 480),
    );
    _start = delay / (delay + 480);
    if (late || calm(context)) {
      _c!.value = 1;
    } else {
      _c!.forward();
    }
  }

  double _start = 0;

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c!,
    builder: (_, w) {
      final done = _c!.isCompleted;
      final t = done ? 1.0 : Interval(_start, 1).transform(_c!.value);
      return Opacity(
        opacity: done ? 1 : effects.transform(math.min(1, t * 2)),
        child: Transform.translate(offset: Offset(0, done ? 0 : 26 * (1 - spatial.transform(t))), child: w),
      );
    },
    child: widget.child,
  );
}

/// Смена вкладки: содержимое проявляется и чуть вырастает.
class TabReveal extends StatefulWidget {
  final bool active;
  final Widget child;
  const TabReveal({super.key, required this.active, required this.child});
  @override
  State<TabReveal> createState() => _TabRevealState();
}

class _TabRevealState extends State<TabReveal> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);

  @override
  void didUpdateWidget(TabReveal o) {
    super.didUpdateWidget(o);
    if (widget.active && !o.active && !calm(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, w) => Opacity(
      opacity: effects.transform(math.min(1, _c.value * 1.6)),
      child: Transform.scale(scale: .965 + .035 * spatial.transform(_c.value), child: w),
    ),
    child: widget.child,
  );
}

/// Смена экрана внутри страницы: старый гаснет, новый проявляется.
class FadeThrough extends StatelessWidget {
  final Widget child;
  const FadeThrough({super.key, required this.child});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: calm(context) ? Duration.zero : const Duration(milliseconds: 360),
    switchInCurve: const Interval(.3, 1, curve: effects),
    switchOutCurve: const Interval(.7, 1, curve: Curves.easeIn),
    layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
    transitionBuilder: (w, a) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: w),
    ),
    child: child,
  );
}

/// Число или короткая строка, которая перелистывается при изменении.
class Roll extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const Roll(this.text, {super.key, this.style});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: calm(context) ? Duration.zero : const Duration(milliseconds: 260),
    switchInCurve: spatial,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (cur, prev) => Stack(alignment: Alignment.center, children: [...prev, ?cur]),
    transitionBuilder: (w, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: Offset(0, w.key == ValueKey(text) ? .5 : -.5), end: Offset.zero).animate(a),
        child: w,
      ),
    ),
    child: Text(text, key: ValueKey(text), style: style),
  );
}

/// Кнопка с повтором, пока её держат.
class HoldButton extends StatefulWidget {
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  const HoldButton(this.icon, this.tip, this.onTap, {super.key});
  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  Timer? _t;
  void _stop() {
    _t?.cancel();
    _t = null;
  }

  void _hit() {
    if (widget.onTap == null) return _stop();
    tick();
    widget.onTap!();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPressStart: (_) => _t = Timer.periodic(const Duration(milliseconds: 110), (_) => _hit()),
    onLongPressEnd: (_) => _stop(),
    onLongPressCancel: _stop,
    child: Semantics(
      label: widget.tip,
      button: true,
      child: ExcludeSemantics(
        child: IconButton.filledTonal(
          onPressed: widget.onTap == null ? null : _hit,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          style: IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          icon: Icon(widget.icon),
        ),
      ),
    ),
  );
}
