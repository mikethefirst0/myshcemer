import 'package:material_ui/material_ui.dart' as m;

import 'l10n.dart';

export 'package:material_ui/material_ui.dart' hide Text;

export 'l10n.dart' show tr;

/// Текст интерфейса. Заменяет обычный Text и переводит строку на выбранный язык.
class Text extends m.StatelessWidget {
  final String data;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final int? maxLines;
  final m.TextOverflow? overflow;
  final bool? softWrap;
  final String? semanticsLabel;
  final m.TextScaler? textScaler;
  const Text(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.semanticsLabel,
    this.textScaler,
  });

  @override
  m.Widget build(m.BuildContext context) => m.Text(
    tr(data),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel == null ? null : tr(semanticsLabel!),
    textScaler: textScaler,
  );
}
