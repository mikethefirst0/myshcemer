import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/anim/figure.dart';
import 'package:opora/palette.dart';

/// Контактный лист всех фигур: OPORA_SHEET=путь flutter test test/figs_sheet_test.dart
void main() {
  final out = Platform.environment['OPORA_SHEET'];
  testWidgets('sheet', (t) async {
    final j = jsonDecode(File(Platform.environment['OPORA_FIGS']!).readAsStringSync()) as Map<String, dynamic>;
    final ids = j.keys.toList();
    await t.runAsync(() async {
      const per = 28, w = 160.0, h = 150.0;
      for (var pg = 0; pg * per < ids.length; pg++) {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.drawColor(Stage.bg, BlendMode.src);
        final part = ids.skip(pg * per).take(per).toList();
        for (var i = 0; i < part.length; i++) {
          final f = FigureSpec.fromJson(part[i], j[part[i]] as Map<String, dynamic>);
          var ms = 0;
          final times = <int>[];
          for (final fr in f.frames) {
            times.add(ms + 1);
            ms += fr.hold + (f.frames[(f.frames.indexOf(fr) + 1) % f.frames.length].move);
          }
          final show = [times.first, times[times.length > 1 ? 1 : 0]];
          for (var s = 0; s < 2; s++) {
            c.save();
            c.translate((i % 4) * w * 2.05 + s * w, (i ~/ 4) * (h + 6));
            FigurePainter(f, show[s]).paint(c, const Size(w, h));
            c.drawRect(
              const Rect.fromLTWH(0, 0, w, h),
              Paint()
                ..style = PaintingStyle.stroke
                ..color = const Color(0x44FFFFFF),
            );
            c.restore();
          }
        }
        final img = await rec.endRecording().toImage((w * 8.2).toInt(), ((h + 6) * 7).toInt());
        final b = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out$pg.png').writeAsBytesSync(b!.buffer.asUint8List());
        // ignore: avoid_print
        print('$pg: ${part.join(' ')}');
      }
    });
  }, skip: out == null);
}
