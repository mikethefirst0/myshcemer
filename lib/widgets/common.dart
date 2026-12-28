import 'dart:async';
import 'dart:math' as math;

import '../ui.dart';

import 'package:url_launcher/url_launcher.dart';

import '../logic/scoring.dart';
import '../palette.dart';
import '../theme.dart';
import 'motion.dart';

Future<T?> go<T>(BuildContext c, Widget w) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => w));

void toast(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

/// Сообщение снизу с кнопкой «Вернуть» на шесть секунд.
void undo(BuildContext c, String text, VoidCallback f) => undoMessenger(ScaffoldMessenger.of(c), text, f);

/// То же, что undo, но для мессенджера, снятого до ухода с экрана.
void undoMessenger(ScaffoldMessengerState m, String text, VoidCallback f) => m
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: tr('Вернуть'), onPressed: f),
    ),
  );

/// Строка отмены внутри модального листа: снекбар под листом не виден.
class SheetUndoBar extends StatelessWidget {
  final String text;
  final VoidCallback onUndo;
  final EdgeInsets padding;
  const SheetUndoBar({
    super.key,
    required this.text,
    required this.onUndo,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 16, 0),
  });

  @override
  Widget build(BuildContext c) => Padding(
    padding: padding,
    child: Material(
      color: c.cs.inverseSurface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Text(text, style: c.tt.bodyMedium?.copyWith(color: c.cs.onInverseSurface)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: c.cs.inversePrimary, minimumSize: const Size(48, 48)),
              onPressed: onUndo,
              child: const Text('Вернуть'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Переключатель, который ждёт ответ платформы: показывает ход ожидания и не даёт нажать дважды.
class PendingSwitchTile extends StatefulWidget {
  final Widget title;
  final Widget subtitle;
  final Widget? leading;
  final EdgeInsetsGeometry? contentPadding;
  final bool value;
  final FutureOr<void> Function(bool) onChanged;
  const PendingSwitchTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.contentPadding,
    required this.value,
    required this.onChanged,
  });

  @override
  State<PendingSwitchTile> createState() => _PendingSwitchTileState();
}

class _PendingSwitchTileState extends State<PendingSwitchTile> {
  bool _busy = false;

  Future<void> _run(bool v) async {
    if (_busy) return;
    final r = widget.onChanged(v);
    if (r is! Future) return;
    setState(() => _busy = true);
    try {
      await r;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: widget.leading,
    contentPadding: widget.contentPadding,
    title: Row(
      children: [
        Expanded(child: widget.title),
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Проверяем доступ')),
            ),
          ),
      ],
    ),
    subtitle: widget.subtitle,
    value: widget.value,
    onChanged: _busy ? null : _run,
  );
}

/// Индикатор ожидания для кнопок и строк: 18dp и подпись для озвучки.
class PendingSpinner extends StatelessWidget {
  const PendingSpinner({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Подождите…')),
  );
}

/// Строка действия, которое ждёт ответа: показывает ход ожидания и не даёт нажать дважды.
class PendingActionTile extends StatefulWidget {
  final Widget title;
  final Widget subtitle;
  final Widget? leading;
  final bool chevron;
  final FutureOr<void> Function() onTap;
  const PendingActionTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.chevron = true,
    required this.onTap,
  });

  @override
  State<PendingActionTile> createState() => _PendingActionTileState();
}

class _PendingActionTileState extends State<PendingActionTile> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    final r = widget.onTap();
    if (r is! Future) return;
    setState(() => _busy = true);
    try {
      await r;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: widget.leading,
    title: widget.title,
    subtitle: widget.subtitle,
    trailing: _busy ? const PendingSpinner() : (widget.chevron ? const Icon(Icons.chevron_right) : null),
    onTap: _busy ? null : _run,
  );
}

Future<void> openUrl(BuildContext c, String u) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && c.mounted) toast(c, 'Не удалось открыть: $u');
}

Future<bool> confirm(BuildContext c, String title, String text, String yes, {bool danger = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Отмена')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: d.cs.error, foregroundColor: d.cs.onError) : null,
            onPressed: () => Navigator.pop(d, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

extension Ctx on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get wide => MediaQuery.sizeOf(this).width >= 900;
}

/// Прокручиваемая страница с ограниченной шириной строки.
class PageBody extends StatelessWidget {
  final List<Widget> children;
  final double max;
  final EdgeInsets padding;
  const PageBody({
    super.key,
    required this.children,
    this.max = 760,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32),
  });
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: padding,
      children: [
        for (final w in children)
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: max),
              child: SizedBox(width: double.infinity, child: w),
            ),
          ),
      ],
    ),
  );
}

class AppCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;
  const AppCard({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(16)});
  @override
  State<AppCard> createState() => _AppCardState();
}

/// Под пальцем карточка сжимается, а углы скругляются сильнее.
class _AppCardState extends State<AppCard> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SpringBuilder(
      value: _down ? 1 : 0,
      builder: (context, v, w) => Transform.scale(
        scale: 1 - .025 * v,
        child: Material(
          color: widget.color ?? context.cs.surfaceContainerLowest,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular((22 + 10 * v).clamp(8, 40))),
          clipBehavior: Clip.antiAlias,
          child: w,
        ),
      ),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _down = v),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    ),
  );
}

class H extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const H(this.text, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(header: true, child: Text(text, style: context.tt.titleLarge)),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class Tag extends StatelessWidget {
  final String text;
  final Color? color, fg;
  final VoidCallback? onTap;
  const Tag(this.text, {super.key, this.color, this.fg, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
    color: color ?? context.cs.surfaceContainerHigh,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 9, vertical: onTap == null ? 4 : 8),
        child: Text(text, style: context.tt.labelMedium?.copyWith(color: fg ?? context.cs.onSurface)),
      ),
    ),
  );
}

class StatusLabel extends StatelessWidget {
  final Status s;
  const StatusLabel(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: statusColor(context, s), shape: BoxShape.circle),
      ),
      const SizedBox(width: 7),
      Flexible(child: Text(statusNames[s]!, style: context.tt.labelMedium)),
    ],
  );
}

/// Нумерованный шаг.
class StepRow extends StatelessWidget {
  final int n;
  final String text;
  const StepRow(this.n, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: context.cs.primaryContainer, borderRadius: BorderRadius.circular(8)),
          child: Text(
            '$n',
            style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: context.cs.onPrimaryContainer),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(text, style: context.tt.bodyMedium),
          ),
        ),
      ],
    ),
  );
}

class Bullet extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color? color;
  const Bullet(this.text, {super.key, this.icon = Icons.circle, this.color});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 26,
          height: 22,
          child: Icon(icon, size: icon == Icons.circle ? 7 : 19, color: color ?? context.cs.secondary),
        ),
        const SizedBox(width: 4),
        Expanded(child: Text(text, style: context.tt.bodyMedium)),
      ],
    ),
  );
}

class Warn extends StatelessWidget {
  final List<String> items;
  final String? title;
  final Widget? action;
  const Warn(this.items, {super.key, this.title, this.action});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
    decoration: BoxDecoration(color: context.cs.secondaryContainer, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(title!, style: context.tt.titleSmall?.copyWith(color: context.cs.onSecondaryContainer)),
          ),
        for (final i in items) Bullet(i[0].toUpperCase() + i.substring(1), icon: Icons.warning_amber_rounded),
        if (action != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: action),
      ],
    ),
  );
}

class Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const Meta(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 17, color: context.cs.onSurfaceVariant),
      const SizedBox(width: 5),
      Flexible(child: Text(text, style: context.tt.labelMedium)),
    ],
  );
}

class Pick<T> extends StatelessWidget {
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// Disables taps and dims the chips without losing the current selection.
  final bool enabled;
  const Pick({super.key, required this.options, required this.value, required this.onChanged, this.enabled = true});
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : 0.6,
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == value,
            onSelected: enabled
                ? (_) {
                    tick();
                    onChanged(e.key);
                  }
                : null,
          ),
      ],
    ),
  );
}

class MultiPick<T> extends StatelessWidget {
  final Map<T, String> options;
  final Set<T> value;
  final VoidCallback onChanged;
  const MultiPick({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final e in options.entries)
        FilterChip(
          label: Text(e.value),
          selected: value.contains(e.key),
          onSelected: (_) {
            tick();
            if (!value.remove(e.key)) value.add(e.key);
            onChanged();
          },
        ),
    ],
  );
}

/// Связанная группа кнопок: выбранная скругляется, соседние остаются прямее.
class Group<T> extends StatelessWidget {
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// Disables taps and shows a pending state without losing the current selection.
  final bool enabled;
  const Group({super.key, required this.options, required this.value, required this.onChanged, this.enabled = true});
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in options.entries.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: Semantics(
                selected: e.key == value,
                button: true,
                enabled: enabled,
                inMutuallyExclusiveGroup: true,
                child: SpringBuilder(
                  value: e.key == value ? 1 : 0,
                  builder: (context, v, w) {
                    final t = v.clamp(0.0, 1.0);
                    final big = Radius.circular((10 + 15 * v).clamp(4, 28));
                    final l = i == 0 ? const Radius.circular(25) : big;
                    final r = i == options.length - 1 ? const Radius.circular(25) : big;
                    return Material(
                      color: Color.lerp(context.cs.surfaceContainerHigh, context.cs.primary, t),
                      borderRadius: BorderRadius.horizontal(left: l, right: r),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: enabled
                            ? () {
                                tick();
                                onChanged(e.key);
                              }
                            : null,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 50),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              e.value,
                              textAlign: TextAlign.center,
                              style: context.tt.titleSmall?.copyWith(
                                color: Color.lerp(context.cs.onSurface, context.cs.onPrimary, t),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Страница с тёмной сценой сверху: на ней фигура, карта тела или кольцо.
class StagePage extends StatefulWidget {
  final String title;
  final Widget stage;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? leading, bottomBar;
  final PreferredSizeWidget? bottom;
  final double max;
  final Key? listKey;

  /// Продолжение страницы под children, например список с перетаскиванием.
  final List<Widget> slivers;
  const StagePage({
    super.key,
    required this.title,
    required this.stage,
    required this.children,
    this.actions,
    this.leading,
    this.bottomBar,
    this.bottom,
    this.max = 760,
    this.listKey,
    this.slivers = const [],
  });

  @override
  State<StagePage> createState() => _StagePageState();
}

class _StagePageState extends State<StagePage> {
  var _born = DateTime.now();

  @override
  void didUpdateWidget(StagePage o) {
    super.didUpdateWidget(o);
    if (o.listKey != widget.listKey) _born = DateTime.now();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: widget.bottomBar,
    body: CustomScrollView(
      key: widget.listKey,
      slivers: [
        Theme(
          data: stageTheme,
          child: SliverAppBar(
            pinned: true,
            title: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.title)),
            actions: widget.actions,
            leading: widget.leading,
            bottom: widget.bottom,
          ),
        ),
        SliverToBoxAdapter(child: StageTop(widget.stage)),
        SliverSafeArea(
          top: false,
          bottom: widget.slivers.isEmpty,
          sliver: SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, widget.slivers.isEmpty ? 32 : 0),
            sliver: SliverList.list(
              children: [
                for (final (i, w) in widget.children.indexed)
                  if (i < 8)
                    Enter(
                      i,
                      born: _born,
                      child: Narrow(max: widget.max, child: w),
                    )
                  else
                    Narrow(max: widget.max, child: w),
              ],
            ),
          ),
        ),
        for (final (i, s) in widget.slivers.indexed)
          SliverSafeArea(
            top: false,
            bottom: i == widget.slivers.length - 1,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, i == widget.slivers.length - 1 ? 32 : 0),
              sliver: s,
            ),
          ),
      ],
    ),
  );
}

class Narrow extends StatelessWidget {
  final double max;
  final Widget child;
  const Narrow({super.key, this.max = 760, required this.child});
  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// Кольцо таймера или выполнения. Волна показывает живой отсчёт, как индикаторы M3 Expressive.
class Ring extends StatefulWidget {
  final double value, size, stroke;
  final Color? color, track;
  final Widget child;
  final bool wavy, live;

  /// Плавный ход между секундами таймера.
  final Duration step;
  const Ring({
    super.key,
    required this.value,
    required this.size,
    required this.child,
    this.stroke = 8,
    this.color,
    this.track,
    this.wavy = false,
    this.live = false,
    this.step = const Duration(milliseconds: 700),
  });
  @override
  State<Ring> createState() => _RingState();
}

class _RingState extends State<Ring> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Ring o) {
    super.didUpdateWidget(o);
    _sync();
  }

  void _sync() {
    final on = widget.live && widget.wavy && !calm(context);
    if (on && !_c.isAnimating) _c.repeat();
    if (!on && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: widget.live ? null : 0, end: widget.value.clamp(0, 1)),
      duration: calm(context) ? Duration.zero : widget.step,
      curve: widget.live ? Curves.linear : effects,
      builder: (context, v, w) => CustomPaint(
        painter: _RingPainter(
          v,
          widget.stroke,
          widget.color ?? context.cs.secondary,
          widget.track ?? context.cs.surfaceContainerHighest,
          widget.wavy ? widget.stroke * .22 : 0,
          _c,
        ),
        child: w,
      ),
      child: Padding(
        padding: EdgeInsets.all(widget.stroke + 8),
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  final double v, w, wave;
  final Color c, t;
  final Animation<double> phase;
  _RingPainter(this.v, this.w, this.c, this.t, this.wave, this.phase) : super(repaint: phase);
  @override
  void paint(Canvas canvas, Size s) {
    final r = s.shortestSide / 2 - w / 2 - wave, o = s.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    const full = math.pi * 2;
    // Между дугой и дорожкой оставляем зазор.
    final gap = v <= 0 || v >= 1 ? 0.0 : (w * 1.7) / r;
    final rest = full * (1 - v) - gap * 2;
    if (v <= 0) {
      canvas.drawCircle(o, r, p..color = t);
    } else if (rest > 0) {
      canvas.drawArc(Rect.fromCircle(center: o, radius: r), -math.pi / 2 + full * v + gap, rest, false, p..color = t);
    }
    if (v <= 0) return;
    if (wave == 0) {
      canvas.drawArc(Rect.fromCircle(center: o, radius: r), -math.pi / 2, full * v, false, p..color = c);
      return;
    }
    final n = (full * r / (w * 3.6)).round(), steps = math.max(2, (260 * v).round());
    // На концах полного круга волна должна сойтись, поэтому число гребней целое.
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final a = full * v * i / steps;
      final q = r + wave * math.sin(n * a - phase.value * full * 3);
      final x = o + Offset(math.cos(a - math.pi / 2), math.sin(a - math.pi / 2)) * q;
      i == 0 ? path.moveTo(x.dx, x.dy) : path.lineTo(x.dx, x.dy);
    }
    canvas.drawPath(path, p..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.c != c || o.t != t || o.wave != wave;
}

/// Полоска из делений: пройденные, текущее, оставшиеся.
class Segments extends StatelessWidget implements PreferredSizeWidget {
  final int count, done;
  const Segments(this.count, this.done, {super.key});
  @override
  Size get preferredSize => const Size.fromHeight(12);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 7),
    child: Row(
      children: [
        for (var i = 0; i < count; i++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 5,
              margin: EdgeInsets.only(right: i == count - 1 ? 0 : (count > 24 ? 1 : 4)),
              decoration: BoxDecoration(
                color: i < done
                    ? Stage.cream
                    : i == done
                    ? Stage.muscle
                    : Stage.panelHi,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Крупное число с подписью.
class Stat extends StatelessWidget {
  final String value, label;
  const Stat(this.value, this.label, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: context.tt.titleLarge?.copyWith(fontSize: 23, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
      Text(label, style: context.tt.bodySmall),
    ],
  );
}

/// Тёмный верх страницы со скруглённым переходом к светлой части.
class StageTop extends StatelessWidget {
  final Widget child;
  const StageTop(this.child, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    color: stageTheme.scaffoldBackgroundColor,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Theme(
          data: stageTheme,
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Stage.cream),
            child: child,
          ),
        ),
        CustomPaint(size: const Size.fromHeight(22), painter: _LipPainter(context.cs.surface)),
      ],
    ),
  );
}

/// Нижний край целиком в цвете страницы, иначе на стыке видна тонкая линия.
class _LipPainter extends CustomPainter {
  final Color page;
  _LipPainter(this.page);
  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    final lip = RRect.fromRectAndCorners(r, topLeft: const Radius.circular(22), topRight: const Radius.circular(22));
    c.drawRect(r.translate(0, 1), Paint()..color = page);
    c.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTRB(-1, -1, s.width + 1, s.height)),
        Path()..addRRect(lip),
      ),
      Paint()..color = Stage.bg,
    );
  }

  @override
  bool shouldRepaint(_LipPainter o) => o.page != page;
}

/// Шапка в цвете сцены для обычного Scaffold.
PreferredSizeWidget stageBar({
  Widget? leading,
  required String title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) => PreferredSize(
  preferredSize: Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0)),
  child: Theme(
    data: stageTheme,
    child: AppBar(
      leading: leading,
      automaticallyImplyLeading: false,
      title: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(title)),
      actions: actions,
      actionsPadding: const EdgeInsets.only(right: 6),
      bottom: bottom,
    ),
  ),
);

/// Закреплённая снизу панель с главным действием.
class BottomPanel extends StatelessWidget {
  final Widget child;
  final double max;
  const BottomPanel({super.key, required this.child, this.max = 760});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: context.cs.surfaceContainerLowest,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      boxShadow: const [BoxShadow(color: Color(0x1F06222A), blurRadius: 18, offset: Offset(0, -3))],
    ),
    child: SafeArea(
      top: false,
      child: Narrow(
        max: max,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), child: child),
      ),
    ),
  );
}

/// Значок в цветном квадрате.
class IconBox extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const IconBox(this.icon, {super.key, this.color, this.size = 48});
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: .16), borderRadius: BorderRadius.circular(size * .3)),
      child: Icon(icon, color: c, size: size * .5),
    );
  }
}
