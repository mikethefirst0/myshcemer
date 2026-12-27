import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/test_run.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

const bannerText = 'Тесты и тренировки отключены, пока вы не покажетесь врачу.';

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

  Future<void> boot(WidgetTester t, {bool onboarded = true}) async {
    size(t, 360, 740);
    Store.I = Store(Content.I);
    await Store.I.load();
    Store.I.onboarded = onboarded;
    await t.pumpWidget(const OporaApp());
    await settle(t);
  }

  int tab(WidgetTester t) => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  Future<void> selectTab(WidgetTester t, String name) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
    await settle(t);
  }

  Finder vertical() => find.byWidgetPredicate(
    (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );

  Future<void> scrollTo(WidgetTester t, Finder f, {double delta = 200}) async {
    await t.scrollUntilVisible(f, delta, scrollable: vertical());
    await settle(t);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
  });

  testWidgets('redFlags сохраняется в хранилище и сбрасывается', (t) async {
    Store.I = Store(Content.I);
    await Store.I.load();
    expect(Store.I.redFlags, isFalse);

    Store.I.redFlags = true;
    Store.I.changed();
    await t.pump(const Duration(milliseconds: 50));

    final sp = await SharedPreferences.getInstance();
    expect((jsonDecode(sp.getString('opora_v1')!) as Map<String, dynamic>)['redFlags'], isTrue);
    expect(Store.I.toJson()['redFlags'], isTrue);

    final restored = Store(Content.I);
    await restored.load();
    expect(restored.redFlags, isTrue);

    Store.I.reset();
    expect(Store.I.redFlags, isFalse);
    await t.pump(const Duration(milliseconds: 50));
    final cleared = Store(Content.I);
    await cleared.load();
    expect(cleared.redFlags, isFalse);
  });

  testWidgets('старые данные загружаются без ограничения, копия возвращает его', (t) async {
    final old = Store(Content.I).toJson()..remove('redFlags');
    SharedPreferences.setMockInitialValues({'opora_v1': jsonEncode(old)});

    Store.I = Store(Content.I);
    await Store.I.load();
    expect(Store.I.redFlags, isFalse);

    Store.I.importJson(jsonEncode({...old, 'redFlags': true}));
    expect(Store.I.redFlags, isTrue);
  });

  testWidgets('знакомство с красными флагами включает ограничение', (t) async {
    await boot(t, onboarded: false);
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable));
    await t.scrollUntilVisible(find.text('Да, что-то есть'), 200, scrollable: scroll);
    await t.drag(scroll, const Offset(0, -240));
    await settle(t);
    await t.tap(find.text('Да, что-то есть'));
    await settle(t);
    await t.scrollUntilVisible(find.widgetWithText(FilledButton, 'Открыть «Знания»'), 200, scrollable: scroll);
    await t.drag(scroll, const Offset(0, -240));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Открыть «Знания»'));
    await settle(t);

    expect(Store.I.redFlags, isTrue);
    expect(Store.I.onboarded, isTrue);
    expect(tab(t), 4);
  });

  testWidgets('сегодня: баннер, отключённый старт и проверки, переход в знания', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);

    final hero = find.widgetWithText(FilledButton, 'Начать тренировку');
    expect(hero, findsOneWidget);
    expect(t.widget<FilledButton>(hero).onPressed, isNull);
    await t.tap(hero, warnIfMissed: false);
    await settle(t);
    expect(find.byType(Player), findsNothing);

    await scrollTo(t, find.text(bannerText));
    expect(find.text(bannerText), findsOneWidget);
    final toKnowledge = find.widgetWithText(OutlinedButton, 'Открыть «Знания»');
    expect(toKnowledge, findsOneWidget);
    await t.tap(toKnowledge);
    await settle(t);
    expect(tab(t), 4);
    expect(find.text('Решить проблему'), findsOneWidget);

    await selectTab(t, 'Сегодня');
    await scrollTo(t, find.widgetWithText(FilledButton, 'Короткая'));
    final short = find.widgetWithText(FilledButton, 'Короткая');
    final full = find.widgetWithText(OutlinedButton, 'Полная');
    expect(t.widget<FilledButton>(short).onPressed, isNull);
    expect(t.widget<OutlinedButton>(full).onPressed, isNull);
    await t.tap(short, warnIfMissed: false);
    await settle(t);
    expect(find.byType(TestRun), findsNothing);
    expect(find.text('Сначала к врачу'), findsNothing);
  });

  testWidgets('быстрый комплекс: диалог врача, отмена и снятие ограничения', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);

    await scrollTo(t, find.text('За рабочим столом'));
    await t.tap(find.text('За рабочим столом'));
    await settle(t);

    final start = find.widgetWithText(FilledButton, 'Начать');
    expect(start, findsOneWidget);
    await t.tap(start);
    await settle(t);
    expect(find.text('Сначала к врачу'), findsOneWidget);
    expect(find.byType(Player), findsNothing);

    await t.tap(find.widgetWithText(FilledButton, 'Я был у врача'));
    await settle(t);
    expect(find.text('Снять ограничение?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(Store.I.redFlags, isTrue);
    expect(find.byType(Player), findsNothing);

    await t.tap(start);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Я был у врача'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Снять'));
    await settle(t);
    expect(Store.I.redFlags, isFalse);
    expect(find.byType(Player), findsOneWidget);
  });

  testWidgets('упражнение из каталога: диалог ведёт в знания и не запускает плеер', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);
    await selectTab(t, 'Каталог');

    final name = Content.I.exercises.values.first.name;
    await scrollTo(t, find.text(name));
    await t.tap(find.text(name).first);
    await settle(t);

    final doIt = find.widgetWithText(FilledButton, 'Делать');
    expect(doIt, findsOneWidget);
    await t.tap(doIt);
    await settle(t);
    expect(find.text('Сначала к врачу'), findsOneWidget);
    expect(find.byType(Player), findsNothing);

    await t.tap(find.widgetWithText(TextButton, 'Открыть «Знания»'));
    await settle(t);
    expect(Store.I.redFlags, isTrue);
    expect(find.byType(Player), findsNothing);
    expect(tab(t), 4);
    expect(find.text('Решить проблему'), findsOneWidget);
  });

  testWidgets('вкладка теста: зоны и проверки отключены, знания и каталог открыты', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);
    await selectTab(t, 'Тест');

    await scrollTo(t, find.text(bannerText));
    expect(find.text(bannerText), findsOneWidget);

    await scrollTo(t, find.widgetWithText(FilledButton, 'Короткая'));
    final short = find.widgetWithText(FilledButton, 'Короткая');
    final full = find.widgetWithText(OutlinedButton, 'Полная');
    expect(t.widget<FilledButton>(short).onPressed, isNull);
    expect(t.widget<OutlinedButton>(full).onPressed, isNull);
    await t.tap(short, warnIfMissed: false);
    await settle(t);
    expect(find.byType(TestRun), findsNothing);

    for (var i = 0; i < 3; i++) {
      await t.drag(vertical(), const Offset(0, -900));
      await settle(t);
    }
    expect(find.widgetWithText(TextButton, 'Тесты зоны'), findsNothing);

    await selectTab(t, 'Знания');
    expect(find.text('Решить проблему'), findsOneWidget);
    await selectTab(t, 'Каталог');
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Найдено: ${Content.I.exercises.length}'), findsOneWidget);
  });

  testWidgets('настройки: отмена и подтверждение снятия ограничения', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);

    await t.tap(find.byTooltip('Настройки'));
    await settle(t);
    await scrollTo(t, find.text('Ограничение по здоровью'));
    final tile = find.widgetWithText(SwitchListTile, 'Ограничение по здоровью');
    expect(t.widget<SwitchListTile>(tile).value, isTrue);

    await t.tap(tile);
    await settle(t);
    expect(find.text('Снять ограничение?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(Store.I.redFlags, isTrue);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);

    await t.tap(tile);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Снять'));
    await settle(t);
    expect(Store.I.redFlags, isFalse);
    expect(t.widget<SwitchListTile>(tile).value, isFalse);

    final sp = await SharedPreferences.getInstance();
    expect((jsonDecode(sp.getString('opora_v1')!) as Map<String, dynamic>)['redFlags'], isFalse);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.widgetWithText(FilledButton, 'Начать тренировку'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Начать тренировку')).onPressed, isNotNull);

    await t.tap(find.byTooltip('Настройки'));
    await settle(t);
    await scrollTo(t, find.text('Ограничение по здоровью'));
    await t.tap(find.widgetWithText(SwitchListTile, 'Ограничение по здоровью'));
    await settle(t);
    expect(Store.I.redFlags, isTrue);
    expect(find.text('Снять ограничение?'), findsNothing);
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Ограничение по здоровью')).value, isTrue);
  });

  testWidgets('режим ограничения на английском', (t) async {
    setLang('en');
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);
    await scrollTo(t, find.text('Tests and workouts are off until you see a doctor.'));
    expect(find.text('Tests and workouts are off until you see a doctor.'), findsOneWidget);
  });

  testWidgets('прогресс при ограничении показывает баннер и не предлагает старт', (t) async {
    await boot(t);
    Store.I
      ..redFlags = true
      ..changed();
    await settle(t);
    await selectTab(t, 'Прогресс');

    await scrollTo(t, find.text(bannerText));
    expect(find.text(bannerText), findsOneWidget);
    expect(find.text('Здесь появятся тренировки и результаты тестов.'), findsOneWidget);
    expect(find.text('Короткая'), findsNothing);
    expect(find.text('Полная'), findsNothing);
    expect(find.text('К тренировке на сегодня'), findsNothing);

    final open = find.widgetWithText(OutlinedButton, 'Открыть «Знания»');
    await scrollTo(t, open);
    expect(open, findsOneWidget);
    await t.tap(open);
    await settle(t);
    expect(tab(t), 4);
    expect(find.text('Решить проблему'), findsOneWidget);
  });
}
