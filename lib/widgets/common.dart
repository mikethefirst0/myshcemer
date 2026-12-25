import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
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
  const PageBody(
      {super.key, required this.children, this.max = 760, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32)});
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: ListView(
          padding: padding,
          children: [
            for (final w in children)
              Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: SizedBox(width: double.infinity, child: w))),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: color == null ? BorderSide(color: context.cs.outlineVariant) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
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
        padding: const EdgeInsets.only(top: 16, bottom: 10),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text, style: context.tt.titleLarge))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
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
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: statusColor(context, s), shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Flexible(child: Text(statusNames[s]!, style: context.tt.labelMedium)),
      ]);
}

/// Нумерованный шаг.
class StepRow extends StatelessWidget {
  final int n;
  final String text;
  const StepRow(this.n, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: context.cs.primaryContainer, borderRadius: BorderRadius.circular(8)),
            child: Text('$n', style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: context.cs.onPrimaryContainer)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(text, style: context.tt.bodyMedium))),
        ]),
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
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 26,
            height: 22,
            child: Icon(icon, size: icon == Icons.circle ? 7 : 19, color: color ?? context.cs.secondary),
          ),
          const SizedBox(width: 4),
          Expanded(child: Text(text, style: context.tt.bodyMedium)),
        ]),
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(title!, style: context.tt.titleSmall?.copyWith(color: context.cs.onSecondaryContainer)),
            ),
          for (final i in items) Bullet(i[0].toUpperCase() + i.substring(1), icon: Icons.warning_amber_rounded),
        ]),
      );
}

class Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const Meta(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 17, color: context.cs.onSurfaceVariant),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: context.tt.labelMedium)),
      ]);
}

class Pick<T> extends StatelessWidget {
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  const Pick({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in options.entries)
          ChoiceChip(label: Text(e.value), selected: e.key == value, onSelected: (_) => onChanged(e.key)),
      ]);
}

class MultiPick<T> extends StatelessWidget {
  final Map<T, String> options;
  final Set<T> value;
  final VoidCallback onChanged;
  const MultiPick({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in options.entries)
          FilterChip(
            label: Text(e.value),
            selected: value.contains(e.key),
            onSelected: (_) {
              if (!value.remove(e.key)) value.add(e.key);
              onChanged();
            },
          ),
      ]);
}
