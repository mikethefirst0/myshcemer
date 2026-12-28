import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/screens/test_run.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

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

  Future<void> boot(WidgetTester t) async {
    size(t, 360, 740);
    Store.I = Store(Content.I);
    await Store.I.load();
    Store.I.onboarded = true;
    await t.pumpWidget(const OporaApp());
    await settle(t);
  }

  Finder vertical() => find.byWidgetPredicate(
    (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );

  Future<void> scrollTo(WidgetTester t, Finder f, {double delta = 200}) async {
    await t.scrollUntilVisible(f, delta, scrollable: vertical());
    await settle(t);
  }

  Future<void> openShortTest(WidgetTester t) async {
    await scrollTo(t, find.text('Короткая'));
    await t.tap(find.text('Короткая'));
    await settle(t);
    expect(find.byType(TestRun), findsOneWidget);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
  });

  testWidgets('тест без ответов закрывается без подтверждения', (t) async {
    await boot(t);
    await openShortTest(t);

    await t.binding.handlePopRoute();
    await settle(t);

    expect(find.text('Прервать тест?'), findsNothing);
    expect(find.byType(TestRun), findsNothing);
    expect(find.text('Короткая'), findsOneWidget);
  });

  testWidgets('тест с ответом просит подтверждения и не сохраняет результат', (t) async {
    await boot(t);
    await openShortTest(t);

    await scrollTo(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Прервать тест?'), findsOneWidget);
    expect(find.text('Текущий результат не сохранится. Уже сохранённые тесты останутся.'), findsOneWidget);

    await t.tap(find.text('Отмена'));
    await settle(t);
    expect(find.byType(TestRun), findsOneWidget);
    expect(find.text('Прервать тест?'), findsNothing);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);

    await t.binding.handlePopRoute();
    await settle(t);
    await t.tap(find.text('Прервать'));
    await settle(t);
    expect(find.byType(TestRun), findsNothing);
    expect(Store.I.tests, isEmpty);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('тест: пропуск с введённым ответом просит подтверждения', (t) async {
    await boot(t);
    await openShortTest(t);

    await scrollTo(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);

    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Пропустить тест?'), findsOneWidget);
    expect(find.text('Введённые ответы не сохранятся. Уже сохранённые тесты останутся.'), findsOneWidget);

    await t.tap(find.text('Отмена'));
    await settle(t);
    expect(find.text('Пропустить тест?'), findsNothing);
    expect(find.text('Тест 1 из 7'), findsOneWidget);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);

    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Тест 2 из 7'), findsOneWidget);
    expect(Store.I.tests, isEmpty);
    await scrollTo(t, find.text('Было больно'));
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);

    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Пропустить тест?'), findsNothing);
    expect(find.text('Тест 3 из 7'), findsOneWidget);
  });

  testWidgets('выбор упражнений просит подтверждения только при выборе', (t) async {
    await boot(t);
    Store.I.addRoutine('Черновик', []);
    await settle(t);
    await scrollTo(t, find.text('Черновик'));
    await t.drag(vertical(), const Offset(0, 160));
    await settle(t);
    await t.tap(find.text('Черновик').hitTestable());
    await settle(t);
    expect(find.byType(RoutineScreen), findsOneWidget);

    await t.tap(find.text('Добавить упражнения'));
    await settle(t);
    expect(find.byType(PickerScreen), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Выйти без добавления?'), findsNothing);
    expect(find.byType(PickerScreen), findsNothing);
    expect(find.byType(RoutineScreen), findsOneWidget);

    await t.tap(find.text('Добавить упражнения'));
    await settle(t);
    await t.tap(find.byIcon(Icons.add_circle_outline).hitTestable().first);
    await settle(t);
    expect(find.text('Добавить 1'), findsOneWidget);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Выйти без добавления?'), findsOneWidget);
    expect(find.text('Выбранные упражнения не будут добавлены.'), findsOneWidget);

    await t.tap(find.text('Отмена'));
    await settle(t);
    expect(find.byType(PickerScreen), findsOneWidget);
    expect(find.text('Добавить 1'), findsOneWidget);

    await t.binding.handlePopRoute();
    await settle(t);
    await t.tap(find.text('Выйти'));
    await settle(t);
    expect(find.byType(PickerScreen), findsNothing);
    expect(find.byType(RoutineScreen), findsOneWidget);
    expect(Store.I.routines.single.items, isEmpty);

    await t.tap(find.text('Добавить упражнения'));
    await settle(t);
    await t.tap(find.byIcon(Icons.add_circle_outline).hitTestable().first);
    await settle(t);
    await t.tap(find.text('Добавить 1'));
    await settle(t);
    expect(find.text('Выйти без добавления?'), findsNothing);
    expect(find.byType(RoutineScreen), findsOneWidget);
    expect(Store.I.routines.single.items.length, 1);
  });

  testWidgets('редактор инвентаря просит подтверждения только при изменениях', (t) async {
    await boot(t);
    await t.tap(find.byTooltip('Настройки'));
    await settle(t);
    await t.tap(find.text('Инвентарь и ограничения'));
    await settle(t);
    expect(find.text('Инвентарь и ограничения'), findsOneWidget);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Выйти без сохранения?'), findsNothing);
    expect(find.text('Настройки'), findsOneWidget);

    await t.tap(find.text('Инвентарь и ограничения'));
    await settle(t);
    await scrollTo(t, find.text('Гантели'));
    await t.tap(find.text('Гантели'));
    await settle(t);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Гантели')).selected, isTrue);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Выйти без сохранения?'), findsOneWidget);
    expect(find.text('Изменения не сохранятся.'), findsOneWidget);

    await t.tap(find.text('Отмена'));
    await settle(t);
    expect(find.text('Инвентарь и ограничения'), findsOneWidget);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Гантели')).selected, isTrue);

    await t.binding.handlePopRoute();
    await settle(t);
    await t.tap(find.text('Выйти'));
    await settle(t);
    expect(find.text('Настройки'), findsOneWidget);
    expect(Store.I.profile.equipment.contains('db'), isFalse);

    await t.tap(find.text('Инвентарь и ограничения'));
    await settle(t);
    await scrollTo(t, find.text('Гантели'));
    await t.tap(find.text('Гантели'));
    await settle(t);
    await scrollTo(t, find.text('Сохранить'));
    await t.tap(find.text('Сохранить'));
    await settle(t);
    expect(find.text('Выйти без сохранения?'), findsNothing);
    expect(find.text('Настройки'), findsOneWidget);
    expect(Store.I.profile.equipment.contains('db'), isTrue);
  });
}
