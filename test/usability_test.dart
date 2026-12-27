import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/planner.dart';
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

class _EmptyPlanStore extends Store {
  _EmptyPlanStore(super.c);

  @override
  Planner get planner => _EmptyPlanner(
    c,
    profile,
    state,
    progress,
    swaps,
    focus,
    pinned,
    pain: {for (final e in pain.entries) e.key: e.value.state},
  );
}

class _EmptyPlanner extends Planner {
  _EmptyPlanner(
    super.c,
    super.p,
    super.state,
    super.progress,
    super.swaps,
    super.focus,
    super.pinned, {
    super.pain,
  });

  @override
  List<PlanItem> session(int week, int index) => const [];

  @override
  List<PlanItem> quick(String ctx, int minutes, int seed, {int sets = 1}) => const [];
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

  Future<void> boot(WidgetTester t, {bool onboarded = true, Store? store}) async {
    size(t, 360, 740);
    Store.I = store ?? Store(Content.I);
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
  });

  testWidgets('системная кнопка «Назад» с вкладки возвращает на «Сегодня»', (t) async {
    await boot(t);
    await selectTab(t, 'Каталог');
    expect(tab(t), 2);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(tab(t), 0);
  });

  testWidgets('системная кнопка «Назад» в знакомстве возвращает на шаг назад', (t) async {
    await boot(t, onboarded: false);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable));
    await t.scrollUntilVisible(find.text('Нет, ничего'), 200, scrollable: scroll);
    await t.drag(scroll, const Offset(0, -240));
    await settle(t);
    await t.tap(find.text('Нет, ничего'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Дальше'), 200, scrollable: scroll);
    await t.drag(scroll, const Offset(0, -240));
    await settle(t);
    await t.tap(find.text('Дальше'));
    await settle(t);
    expect(find.text('О вас'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
  });

  testWidgets('знакомство с красными флагами ведёт только в «Знания»', (t) async {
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
    expect(find.widgetWithText(FilledButton, 'Открыть «Знания»'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Дальше'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Открыть «Знания»'));
    await settle(t);
    expect(Store.I.onboarded, isTrue);
    expect(tab(t), 4);
    expect(find.text('Решить проблему'), findsOneWidget);
  });

  testWidgets('каталог: пустая выдача сбрасывается одной кнопкой', (t) async {
    await boot(t);
    await selectTab(t, 'Каталог');
    final field = find.byType(TextField);
    await t.enterText(field, 'щщщщ');
    await settle(t);
    expect(find.text('Ничего не нашлось. Уберите часть фильтров.'), findsOneWidget);
    await t.tap(find.text('Сбросить фильтры'));
    await settle(t);
    expect(find.text('Найдено: ${Content.I.exercises.length}'), findsOneWidget);
    expect(t.widget<TextField>(field).controller?.text, isEmpty);
    expect(find.text('Ничего не нашлось. Уберите часть фильтров.'), findsNothing);
  });

  testWidgets('каталог: клавиатура поиска прячется при прокрутке', (t) async {
    await boot(t);
    await selectTab(t, 'Каталог');
    await t.tap(find.byType(TextField));
    await settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -260));
    await settle(t);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('каталог: клавиатура поиска прячется по кнопке поиска', (t) async {
    await boot(t);
    await selectTab(t, 'Каталог');
    await t.tap(find.byType(TextField));
    await settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle(t);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('знания: поиск фильтрует статьи и сбрасывается', (t) async {
    await boot(t);
    await selectTab(t, 'Знания');
    final field = find.byType(TextField);
    await t.enterText(field, 'щщщщ');
    await settle(t);
    expect(find.text('Ничего не нашлось. Попробуйте другой запрос.'), findsOneWidget);
    expect(find.text('Литература'), findsNothing);
    await t.tap(find.widgetWithText(OutlinedButton, 'Очистить'));
    await settle(t);
    expect(t.widget<TextField>(field).controller?.text, isEmpty);
    expect(find.text('Поясница ноет или быстро устаёт'), findsOneWidget);

    await t.enterText(field, 'Сутулость');
    await settle(t);
    expect(find.text('Сутулость и голова вперёд'), findsOneWidget);
    expect(find.text('Поясница ноет или быстро устаёт'), findsNothing);
    expect(find.text('Найдено: 1'), findsOneWidget);
  });

  testWidgets('повторный тап вкладки возвращает её наверх', (t) async {
    await boot(t);
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    for (final name in ['Сегодня', 'Тест', 'Каталог', 'Прогресс', 'Знания']) {
      await selectTab(t, name);
      await t.drag(vertical, const Offset(0, -400));
      await settle(t);
      expect(t.state<ScrollableState>(vertical).position.pixels, greaterThan(0), reason: name);
      await selectTab(t, name);
      expect(t.state<ScrollableState>(vertical).position.pixels, 0, reason: name);
    }
  });

  testWidgets('удаление записи тренировки можно отменить', (t) async {
    await boot(t);
    Store.I.addWorkout(Workout(DateTime.now(), 'Пробная тренировка', 'quick', 600, 40, const []));
    await settle(t);
    await selectTab(t, 'Прогресс');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Пробная тренировка'), 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, -300));
    await settle(t);
    await t.tap(find.byIcon(Icons.delete_outline));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await settle(t);
    expect(Store.I.workouts, isEmpty);
    expect(find.text('Запись удалена'), findsOneWidget);
    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.workouts.length, 1);
  });

  testWidgets('удаление результата теста можно отменить', (t) async {
    await boot(t);
    final now = DateTime.now();
    final old = TestResult('t_dnf', now.subtract(const Duration(days: 7)), 10, null, false);
    final recent = TestResult('t_dnf', now, 25, null, false);
    Store.I
      ..addTest(old)
      ..addTest(recent);
    await settle(t);
    await selectTab(t, 'Прогресс');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Удержание кивка лёжа'), 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, -160));
    await settle(t);

    final del = find.byTooltip('Удалить результат');
    expect(del, findsOneWidget);
    await t.tap(del);
    await settle(t);
    expect(find.text('Удалить результат теста?'), findsOneWidget);
    expect(
      find.text('Удержание кивка лёжа, ${ruDate(recent.date)}. План пересчитается по оставшимся замерам.'),
      findsOneWidget,
    );
    expect(find.byType(TestRun), findsNothing);

    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(find.text('Удалить результат теста?'), findsNothing);
    expect(Store.I.tests.length, 2);
    expect(find.text('25 с'), findsOneWidget);

    await t.tap(find.byTooltip('Удалить результат'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await settle(t);
    expect(Store.I.tests.length, 1);
    expect(Store.I.tests.single, same(old));
    expect(Store.I.latest['t_dnf'], same(old));
    expect(find.text('10 с'), findsOneWidget);
    expect(find.text('Результат удалён'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.tests.length, 2);
    expect(Store.I.tests, [old, recent]);
    expect(Store.I.latest['t_dnf'], same(recent));
    expect(find.text('25 с'), findsOneWidget);
  });

  testWidgets('сохранение отметки боли можно отменить', (t) async {
    await boot(t);
    final now = DateTime.now();
    Store.I.setPain('knee', 4, now);
    final old = Store.I.pains.single;
    await settle(t);
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Дневник боли'), 200, scrollable: vertical);
    await settle(t);
    await t.tap(find.text('Дневник боли'));
    await settle(t);
    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(find.text('4 из 10'), findsOneWidget);

    await t.drag(find.byType(Slider), const Offset(400, 0));
    await settle(t);
    expect(find.text('10 из 10'), findsOneWidget);

    await t.tap(find.text('Сохранить'));
    await settle(t);
    expect(find.text('Где болит и насколько'), findsNothing);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(Store.I.pains.single.level, 10);
    expect(Store.I.pains.single, isNot(same(old)));
    expect(Store.I.pain['knee']!.level, 10);
    expect(t.takeException(), isNull);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.pains.single, same(old));
    expect(Store.I.pains.single.level, 4);
    expect(Store.I.pain['knee']!.level, 4);
    expect(Store.I.pain['knee']!.date, old.date);
    expect(find.textContaining('4 из 10'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('прогресс без записей предлагает проверку и тренировку', (t) async {
    await boot(t);
    await selectTab(t, 'Прогресс');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final toToday = find.widgetWithText(TextButton, 'К тренировке на сегодня');
    final short = find.widgetWithText(FilledButton, 'Короткая');
    await t.scrollUntilVisible(toToday, 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, 160));
    await settle(t);

    expect(
      find.text('Здесь появятся тренировки и результаты тестов. Начните с проверки мышц или первой тренировки.'),
      findsOneWidget,
    );
    expect(short, findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Полная'), findsOneWidget);
    expect(toToday, findsOneWidget);

    await t.tap(short.hitTestable());
    await settle(t);
    expect(find.byType(TestRun), findsOneWidget);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(TestRun), findsNothing);
    await t.scrollUntilVisible(toToday, 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, 160));
    await settle(t);
    await t.tap(toToday.hitTestable());
    await settle(t);
    expect(tab(t), 0);
    expect(find.text('Проверьте мышцы'), findsOneWidget);
  });

  testWidgets('сегодня без упражнений не начинает тренировку и ведёт к настройкам', (t) async {
    await boot(t, store: _EmptyPlanStore(Content.I));
    final start = find.widgetWithText(FilledButton, 'Начать тренировку');
    expect(start, findsOneWidget);
    expect(t.widget<FilledButton>(start).onPressed, isNull);
    await t.tap(start, warnIfMissed: false);
    await settle(t);
    expect(find.byType(Player), findsNothing);

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final open = find.widgetWithText(TextButton, 'Открыть настройки');
    await t.scrollUntilVisible(open, 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, 160));
    await settle(t);
    await t.tap(open.hitTestable());
    await settle(t);
    expect(find.text('Инвентарь и ограничения'), findsOneWidget);
  });

  testWidgets('короткая подборка без упражнений ведёт к настройкам', (t) async {
    await boot(t, store: _EmptyPlanStore(Content.I));
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final tile = find.text('За рабочим столом');
    await t.scrollUntilVisible(tile, 200, scrollable: vertical);
    await t.drag(vertical, const Offset(0, -160));
    await settle(t);
    await t.tap(tile.hitTestable());
    await settle(t);

    expect(find.text('По вашим ограничениям ничего не нашлось.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Начать'), findsNothing);
    final open = find.widgetWithText(TextButton, 'Открыть настройки');
    expect(open, findsOneWidget);
    await t.scrollUntilVisible(open, 200, scrollable: vertical);
    await settle(t);
    await t.tap(open.hitTestable());
    await settle(t);
    expect(find.text('Инвентарь и ограничения'), findsOneWidget);
  });
}
