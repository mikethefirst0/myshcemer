import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../anim/figure.dart';
import '../logic/scoring.dart';
import '../theme.dart';

Future<T?> go<T>(BuildContext c, Widget w) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => w));

void toast(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

Future<void> openUrl(BuildContext c, String u) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && c.mounted) toast(c, 'Не удалось открыть: $u');
}

Future<bool> confirm(BuildContext c, String title, String text, String yes) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(yes)),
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

class AppCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;
  const AppCard({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: color ?? context.cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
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
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: context.tt.titleLarge)),
        ),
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
  const Warn(this.items, {super.key, this.title});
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
  const Pick({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final e in options.entries)
        ChoiceChip(label: Text(e.value), selected: e.key == value, onSelected: (_) => onChanged(e.key)),
    ],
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
            if (!value.remove(e.key)) value.add(e.key);
            onChanged();
          },
        ),
    ],
  );
}

/// Страница с тёмной сценой сверху: на ней фигура, карта тела или кольцо.
class StagePage extends StatelessWidget {
  final String title;
  final Widget stage;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? leading, bottomBar;
  final PreferredSizeWidget? bottom;
  final double max;
  final Key? listKey;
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
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: bottomBar,
    body: CustomScrollView(
      key: listKey,
      slivers: [
        Theme(
          data: stageTheme,
          child: SliverAppBar(pinned: true, title: Text(title), actions: actions, leading: leading, bottom: bottom),
        ),
        SliverToBoxAdapter(child: StageTop(stage)),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList.list(
              children: [for (final w in children) Narrow(max: max, child: w)],
            ),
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

/// Кольцо таймера или выполнения.
class Ring extends StatelessWidget {
  final double value, size, stroke;
  final Color? color, track;
  final Widget child;
  const Ring({
    super.key,
    required this.value,
    required this.size,
    required this.child,
    this.stroke = 8,
    this.color,
    this.track,
  });
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 220),
      builder: (_, v, w) => CustomPaint(
        painter: _RingPainter(v, stroke, color ?? context.cs.secondary, track ?? context.cs.surfaceContainerHighest),
        child: w,
      ),
      child: Padding(
        padding: EdgeInsets.all(stroke + 6),
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  final double v, w;
  final Color c, t;
  _RingPainter(this.v, this.w, this.c, this.t);
  @override
  void paint(Canvas canvas, Size s) {
    final r = (Offset.zero & s).deflate(w / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = t);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.c != c || o.t != t;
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
                    : const Color(0xFF2C6470),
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
    color: Stage.bg,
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
      title: Text(title),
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
