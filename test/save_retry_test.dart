import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/today.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Content c;
  setUpAll(() async {
    c = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
    final f = FontLoader('Golos');
    for (final x in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      f.addFont(Future.value(ByteData.view(x.readAsBytesSync().buffer)));
    }
    await f.load();
    Stage.apply(palettes.first);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    Store.onWorkout = null;
  });

  Store fresh(Future<bool> Function(String)? writer) => Store(c, saveWriter: writer)
    ..onboarded = true
    ..seen = appVersion
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
    ..saveFailed = false;

  test('retrySave: повтор после сбоя сохраняет данные и снимает ошибку', () async {
    var ok = false;
    final written = <String>[];
    final s = Store.I = fresh((v) async {
      if (!ok) return false;
      written.add(v);
      return true;
    });
    await s.load();

    s.changed();
    await Future<void>.delayed(Duration.zero);
    expect(s.saveFailed, isTrue);

    var notified = 0;
    s.addListener(() => notified++);
    ok = true;
    expect(await s.retrySave(), isTrue);
    expect(s.saveFailed, isFalse);
    expect(notified, 1);
    expect(written, hasLength(1));
    expect(jsonDecode(written.single)['onboarded'], isTrue);

    // Повторный сбой снова включает предупреждение.
    ok = false;
    expect(await s.retrySave(), isFalse);
    expect(s.saveFailed, isTrue);
    expect(notified, 2);
  });

  test('retrySave: исключение записи не роняет приложение и возвращает false', () async {
    var fail = true;
    final s = Store.I = fresh((v) async {
      if (fail) throw StateError('disk full');
      return true;
    });
    await s.load();

    expect(await s.retrySave(), isFalse);
    expect(s.saveFailed, isTrue);

    fail = false;
    expect(await s.retrySave(), isTrue);
    expect(s.saveFailed, isFalse);
  });

  testWidgets('сегодня: повтор сохранения показывает ожидание и обрабатывает сбой и успех', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);

    var calls = 0;
    Completer<bool>? pending;
    final s = Store.I = fresh((v) async {
      calls++;
      final reply = pending;
      if (reply == null) return false;
      return reply.future;
    });
    await s.load();
    s.saveFailed = true;

    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ListenableBuilder(listenable: s, builder: (_, _) => TodayScreen()),
      ),
    );
    await settle(t);

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    const warn = 'Данные не сохраняются: хранилище недоступно. После закрытия результаты пропадут.';
    final warning = find.text(warn);
    await t.scrollUntilVisible(warning, 200, scrollable: vertical);
    await settle(t);
    expect(warning, findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, 'Повторить');
    expect(button, findsOneWidget);
    expect(t.getSize(button).height, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    pending = Completer<bool>();
    await t.tap(button);
    await t.pump();
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);

    // Повторное нажатие во время ожидания не запускает вторую запись.
    await t.tap(button, warnIfMissed: false);
    await t.pump();
    expect(calls, 1);

    pending.complete(false);
    await settle(t);
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(warn), findsOneWidget);
    expect(find.text('Сохранить не удалось. Хранилище всё ещё недоступно.'), findsOneWidget);
    expect(t.widget<OutlinedButton>(button).onPressed, isNotNull);
    expect(t.takeException(), isNull);

    // Успешный повтор убирает предупреждение.
    pending = Completer<bool>()..complete(true);
    await t.tap(button);
    await settle(t);
    expect(calls, 2);
    expect(find.text(warn), findsNothing);
    expect(find.text('Данные снова сохраняются'), findsOneWidget);
    expect(s.saveFailed, isFalse);
    expect(t.takeException(), isNull);
  });
}
