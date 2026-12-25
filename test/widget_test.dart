import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/exercise.dart';
import 'package:opora/screens/knowledge.dart';
import 'package:opora/screens/test_run.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> tapText(WidgetTester t, String s) async {
  final f = find.text(s).hitTestable();
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(find.text(s), 250, scrollable: find.byType(Scrollable).hitTestable().first);
    await settle(t);
  }
  await t.tap(find.text(s).hitTestable().first);
  await settle(t);
}

final page = find.byWidgetPredicate((w) => w is ScrollView && w.scrollDirection == Axis.vertical);

void main() {
  setUpAll(() async {
    Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
    final f = FontLoader('Golos');
    for (final x in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      f.addFont(Future.value(ByteData.view(x.readAsBytesSync().buffer)));
    }
    await f.load();
    Stage.apply(palettes.first);
  });

  void size(WidgetTester t, double w, double h, [double text = 1]) {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  testWidgets('путь: знакомство, тест, тренировка, запись', (t) async {
    size(t, 360, 740);
    SharedPreferences.setMockInitialValues({});
    Store.I = Store(Content.I);
    await Store.I.load();
    await t.pumpWidget(const OporaApp());
    await settle(t);
    await tapText(t, 'Нет, ничего');
    await tapText(t, 'Дальше');
    await tapText(t, 'Дальше');
    await tapText(t, 'Начать');
    expect(Store.I.onboarded, isTrue);
    expect(find.text('Тренировка дня'), findsOneWidget);

    for (final x in ['Тест', 'Каталог', 'Прогресс', 'Знания', 'Сегодня']) {
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(x)));
      await settle(t);
    }
    await tapText(t, 'Начать тренировку');
    var n = 0;
    while (find.text('Готово').evaluate().isEmpty || find.text('Тренировка записана').evaluate().isEmpty) {
      expect(n++, lessThan(200));
      if (find.text('Подход сделан').evaluate().isNotEmpty) {
        await tapText(t, 'Подход сделан');
      } else if (find.text('Продолжить').evaluate().isNotEmpty) {
        await tapText(t, 'Продолжить');
      } else if (find.text('Как прошло?').evaluate().isNotEmpty) {
        await tapText(t, 'Нормально');
      } else {
        await tapText(t, 'Готово');
      }
    }
    expect(Store.I.workouts.single.kind, 'program');
    await tapText(t, 'Готово');
    await t.drag(page.first, const Offset(0, 3000));
    await settle(t);
    expect(find.text('Следующая тренировка'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final (w, h, text) in const [(360.0, 740.0, 1.0), (360.0, 740.0, 1.4), (1280.0, 800.0, 1.0)]) {
    testWidgets('все упражнения, тесты и статьи без переполнения: $w, шрифт $text', (t) async {
      size(t, w, h, text);
      SharedPreferences.setMockInitialValues({});
      Store.I = Store(Content.I);
      Future<void> show(Widget x) async {
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            home: KeyedSubtree(key: UniqueKey(), child: x),
          ),
        );
        await t.pump(const Duration(milliseconds: 50));
        for (var i = 0; i < 12; i++) {
          final s = find.byType(Scrollable).evaluate().length;
          if (s == 0) break;
          await t.drag(page.first, const Offset(0, -600), warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 20));
        }
        final e = t.takeException();
        expect(e, isNull, reason: '$x');
      }

      for (final e in Content.I.exercises.keys) {
        await show(ExerciseScreen(e));
      }
      for (final e in Content.I.tests.keys) {
        await show(TestRun([e]));
      }
      for (final a in Content.I.articles) {
        await show(ArticleScreen(a));
      }
      for (final m in Content.I.muscles.keys) {
        await show(MuscleScreen(m));
      }
      await t.pumpWidget(const SizedBox());
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
