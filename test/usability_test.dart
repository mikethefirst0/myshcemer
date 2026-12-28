import 'dart:convert';
import 'dart:io';

import 'package:flutter/semantics.dart' show SemanticsAction;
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
import 'package:opora/screens/exercise.dart';
import 'package:opora/screens/knowledge.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/screens/test_run.dart';
import 'package:opora/screens/week.dart';
import 'package:opora/theme.dart';
import 'package:opora/widgets/common.dart';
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
  _EmptyPlanner(super.c, super.p, super.state, super.progress, super.swaps, super.focus, super.pinned, {super.pain});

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

  Future<void> boot(WidgetTester t, {bool onboarded = true, Store? store, double text = 1}) async {
    size(t, 360, 740, text);
    Store.I = store ?? Store(Content.I);
    await Store.I.load();
    Store.I.onboarded = onboarded;
    await t.pumpWidget(const OporaApp());
    await settle(t);
  }

  Future<void> show(WidgetTester t, Widget w) async {
    size(t, 360, 740);
    Store.I = Store(Content.I);
    await Store.I.load();
    Store.I.profile = Profile(birthYear: DateTime.now().year - 30);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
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
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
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
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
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

  testWidgets('прогресс без отметок боли предлагает отметить боль', (t) async {
    await boot(t, text: 2);
    await selectTab(t, 'Прогресс');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final log = find.widgetWithText(OutlinedButton, 'Отметить боль');
    await t.scrollUntilVisible(log, 120, scrollable: vertical);
    await t.ensureVisible(log);
    await settle(t);

    expect(find.text('Дневник боли'), findsOneWidget);
    expect(find.text('Если что-то болит, отметьте. План снизит нагрузку на эту зону'), findsOneWidget);
    expect(log, findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Отметить'), findsNothing);
    expect(t.getSize(log).height, greaterThanOrEqualTo(48));
    expect(t.getSize(log).width, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    await t.tap(log.hitTestable());
    await settle(t);
    expect(find.text('Где болит и насколько'), findsOneWidget);

    await t.ensureVisible(find.text('Сохранить'));
    await settle(t);
    await t.tap(find.text('Сохранить'));
    await settle(t);
    expect(find.text('Где болит и насколько'), findsNothing);
    expect(Store.I.pains, hasLength(1));
    expect(Store.I.pains.single.zone, 'knee');
    expect(Store.I.pains.single.level, 3);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Отметить боль'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Отметить'), findsOneWidget);

    final rule = find.textContaining('Правило взято из исследования');
    await t.scrollUntilVisible(rule, 200, scrollable: vertical);
    await settle(t);
    expect(rule, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('пустой дневник боли переведён на английский', (t) async {
    setLang('en');
    await boot(t);
    await selectTab(t, 'Progress');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final log = find.widgetWithText(OutlinedButton, 'Log pain');
    await t.scrollUntilVisible(log, 120, scrollable: vertical);
    await t.ensureVisible(log);
    await settle(t);

    expect(find.text('Pain diary'), findsOneWidget);
    expect(find.text('If something hurts, log it. The plan will ease the load on that area'), findsOneWidget);
    expect(log, findsOneWidget);
    expect(t.takeException(), isNull);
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

  testWidgets('акцент плана из статьи можно отменить', (t) async {
    final a = Content.I.articles.firstWhere((a) => a.focus.length > 1);
    await show(t, ArticleScreen(a));
    await t.ensureVisible(find.text('Добавить в программу'));
    await settle(t);

    await t.tap(find.text('Добавить в программу'));
    await settle(t);
    expect(Store.I.focus, a.focus);
    expect(find.text('План учтёт эти мышцы'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(find.text('Убрать из программы'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.focus, isEmpty);
    expect(find.text('Добавить в программу'), findsOneWidget);

    await t.tap(find.text('Добавить в программу'));
    await settle(t);
    await t.tap(find.text('Убрать из программы'));
    await settle(t);
    expect(Store.I.focus, isEmpty);
    expect(find.text('Акцент плана убран'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(find.text('Добавить в программу'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.focus, a.focus);
    expect(find.text('Убрать из программы'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('акцент плана мышцы можно отменить', (t) async {
    final id = Content.I.articles.firstWhere((a) => a.focus.isNotEmpty).focus.first;
    await show(t, MuscleScreen(id));
    await t.ensureVisible(find.text('Сделать акцентом плана'));
    await settle(t);

    await t.tap(find.text('Сделать акцентом плана'));
    await settle(t);
    expect(Store.I.focus, [id]);
    expect(find.text('План учтёт эти мышцы'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(find.text('Убрать акцент из плана'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.focus, isEmpty);
    expect(find.text('Сделать акцентом плана'), findsOneWidget);

    await t.tap(find.text('Сделать акцентом плана'));
    await settle(t);
    await t.tap(find.text('Убрать акцент из плана'));
    await settle(t);
    expect(Store.I.focus, isEmpty);
    expect(find.text('Акцент плана убран'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(find.text('Сделать акцентом плана'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.focus, [id]);
    expect(find.text('Убрать акцент из плана'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('программу на каждый день в листе «Куда добавить» можно вернуть', (t) async {
    final ex = Content.I.exercises.values.first;
    await show(t, ExerciseScreen(ex.id));
    await t.tap(find.text('Добавить'));
    await settle(t);
    expect(find.text('Куда добавить'), findsOneWidget);

    final pin = find.widgetWithText(CheckboxListTile, 'Программа на каждый день');
    await t.tap(pin);
    await settle(t);
    expect(Store.I.pinned, [ex.id]);
    expect(find.text('Добавлено в программу на каждый день'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.pinned, isEmpty);
    expect(find.text('Добавлено в программу на каждый день'), findsNothing);
    expect(find.text('Вернуть'), findsNothing);

    await t.tap(pin);
    await settle(t);
    await t.tap(pin);
    await settle(t);
    expect(Store.I.pinned, isEmpty);
    expect(find.text('Убрано из программы на каждый день'), findsOneWidget);
    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.pinned, [ex.id]);
    expect(find.text('Убрано из программы на каждый день'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('снятие галочки комплекса убирает все копии, отмена возвращает их целиком', (t) async {
    final ex = Content.I.exercises.values.first;
    final other = Content.I.exercises.values.firstWhere((e) => e.id != ex.id);
    await show(t, ExerciseScreen(ex.id));
    final r = Store.I.addRoutine('Мой комплекс', [
      RoutineItem(ex.id, 3, 12, 60, 5),
      RoutineItem(other.id, 2, 10, 45),
      RoutineItem(ex.id, 4, 8, 90, 12.5),
    ]);
    await settle(t);
    await t.tap(find.text('Добавить'));
    await settle(t);

    final tile = find.widgetWithText(CheckboxListTile, 'Мой комплекс');
    await t.tap(tile);
    await settle(t);
    expect(r.items.map((i) => i.ex), [other.id]);
    expect(find.text('Убрано из «Мой комплекс»'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.items.map((i) => (i.ex, i.sets, i.target, i.rest, i.kg)), [
      (ex.id, 3, 12, 60, 5.0),
      (other.id, 2, 10, 45, 0.0),
      (ex.id, 4, 8, 90, 12.5),
    ]);
    expect(find.text('Вернуть'), findsNothing);

    await t.tap(tile);
    await settle(t);
    await t.tap(tile);
    await settle(t);
    expect(r.items.map((i) => i.ex), [other.id, ex.id]);
    expect(find.text('Добавлено в «Мой комплекс»'), findsOneWidget);
    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.items.map((i) => i.ex), [other.id]);
    expect(t.takeException(), isNull);
  });

  testWidgets('в листе «Куда добавить» отменяется только последнее изменение', (t) async {
    final ex = Content.I.exercises.values.first;
    await show(t, ExerciseScreen(ex.id));
    final r = Store.I.addRoutine('Мой комплекс', [RoutineItem(ex.id, 3, 12, 60, 5)]);
    await settle(t);
    await t.tap(find.text('Добавить'));
    await settle(t);

    await t.tap(find.widgetWithText(CheckboxListTile, 'Программа на каждый день'));
    await settle(t);
    expect(find.text('Добавлено в программу на каждый день'), findsOneWidget);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Мой комплекс'));
    await settle(t);
    expect(find.text('Добавлено в программу на каждый день'), findsNothing);
    expect(find.text('Убрано из «Мой комплекс»'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.items.map((i) => i.ex), [ex.id]);
    expect(Store.I.pinned, [ex.id]);
    expect(find.text('Вернуть'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('отмена в листе «Куда добавить» переведена на английский', (t) async {
    setLang('en');
    final ex = Content.I.exercises.values.first;
    await show(t, ExerciseScreen(ex.id));
    await t.tap(find.text('Add'));
    await settle(t);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Everyday programme'));
    await settle(t);
    expect(find.text('Added to the everyday programme'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(Store.I.pinned, isEmpty);
  });

  testWidgets('опустевший комплекс при выходе удаляется, отмена возвращает его с упражнением', (t) async {
    final ex = Content.I.exercises.values.take(2).toList();
    await show(t, const Scaffold(body: Text('Список')));
    final r =
        Store.I.addRoutine('Мой комплекс', [RoutineItem(ex[0].id, 3, 12, 60, 5), RoutineItem(ex[1].id, 2, 10, 45, 7.5)])
          ..days = {1, 3}
          ..time = 19 * 60
          ..auto = false;
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
    await settle(t);
    expect(find.byType(RoutineScreen), findsOneWidget);

    await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.fling(find.byType(Dismissible).first, const Offset(-300, 0), 1000);
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.fling(find.byType(Dismissible).first, const Offset(-300, 0), 1000);
    await settle(t);
    expect(r.items, isEmpty);
    expect(Store.I.routines, [r]);
    expect(find.text('Упражнение убрано'), findsOneWidget);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(RoutineScreen), findsNothing);
    expect(find.text('Список'), findsOneWidget);
    expect(Store.I.routines, isEmpty);
    expect(find.text('Упражнение убрано'), findsNothing);
    expect(find.text('Комплекс «Мой комплекс» удалён'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.routines, [r]);
    expect(r.items.map((i) => (i.ex, i.sets, i.target, i.rest, i.kg)), [(ex[1].id, 2, 10, 45, 7.5)]);
    expect(r.days, {1, 3});
    expect(r.time, 19 * 60);
    expect(r.auto, isFalse);
    expect(find.text('Комплекс «Мой комплекс» удалён'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('комплекс с упражнениями после выхода остаётся, пустой черновик исчезает без отмены', (t) async {
    final e = Content.I.exercises.values.first;
    await show(t, const Scaffold(body: Text('Список')));
    final r = Store.I.addRoutine('Рабочий', [RoutineItem(e.id, 2, 10, 30), RoutineItem(e.id, 2, 10, 30)]);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
    await settle(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.fling(find.byType(Dismissible).first, const Offset(-300, 0), 1000);
    await settle(t);
    expect(r.items.length, 1);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(Store.I.routines, [r]);
    expect(find.textContaining('удалён'), findsNothing);

    final draft = Store.I.addRoutine('Черновик', []);
    await settle(t);
    nav.push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(draft)));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(Store.I.routines, [r]);
    expect(find.textContaining('удалён'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('отмена удаления опустевшего комплекса переведена на английский', (t) async {
    setLang('en');
    addTearDown(() => setLang('ru'));
    final e = Content.I.exercises.values.first;
    await show(t, const Scaffold(body: Text('List')));
    final r = Store.I.addRoutine('Мой комплекс', [RoutineItem(e.id, 2, 10, 30)]);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
    await settle(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.fling(find.byType(Dismissible).first, const Offset(-300, 0), 1000);
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(Store.I.routines, isEmpty);
    expect(find.text('Routine “My routine” deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(Store.I.routines, [r]);
    expect(r.items.length, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('замену упражнения в комплексе можно вернуть', (t) async {
    await show(t, const Scaffold(body: Text('Список')));
    final s = Store.I;
    final ex = Content.I.exercises.values.where(s.planner.allowed).take(2).toList();
    expect(ex.length, 2);
    final first = RoutineItem(ex[0].id, 4, 14, 75, 12.5);
    final second = RoutineItem(ex[1].id, 2, 10, 30);
    final r = s.addRoutine('Мой комплекс', [first, second]);
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
    await settle(t);

    // Раскрываем первое упражнение и меняем его на другое из списка.
    await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.tap(find.byType(Dismissible).first);
    await settle(t);
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.widgetWithText(TextButton, 'Заменить'), 120, scrollable: scroll);
    await settle(t);
    await t.ensureVisible(find.widgetWithText(TextButton, 'Заменить'));
    await settle(t);
    await t.tap(find.widgetWithText(TextButton, 'Заменить'));
    await settle(t);
    expect(find.byType(PickerScreen), findsOneWidget);
    expect(find.text('Чем заменить'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(PickerScreen), matching: find.byType(AppCard)).first);
    await settle(t);
    expect(find.byType(PickerScreen), findsNothing);

    final n = r.items[0];
    expect(n.ex, isNot(ex[0].id));
    expect(n.sets, 4);
    expect(r.items[1], same(second));
    expect(find.text('Упражнение заменено'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);

    // Отмена работает и после выхода из редактора в список.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(RoutineScreen), findsNothing);
    expect(find.text('Список'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.items[0], same(first));
    expect(
      (r.items[0].ex, r.items[0].sets, r.items[0].target, r.items[0].rest, r.items[0].kg),
      (ex[0].id, 4, 14, 75, 12.5),
    );
    expect(r.items[1], same(second));
    expect(s.routines, [r]);
    expect(find.text('Упражнение заменено'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('отмена замены упражнения переведена на английский', (t) async {
    setLang('en');
    addTearDown(() => setLang('ru'));
    await show(t, const Scaffold(body: Text('List')));
    final s = Store.I;
    final ex = Content.I.exercises.values.where(s.planner.allowed).take(2).toList();
    final first = RoutineItem(ex[0].id, 3, 12, 60, 5);
    final r = s.addRoutine('My routine', [first, RoutineItem(ex[1].id, 2, 10, 30)]);
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(r)));
    await settle(t);

    await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await settle(t);
    await t.ensureVisible(find.byType(Dismissible).first);
    await settle(t);
    await t.tap(find.byType(Dismissible).first);
    await settle(t);
    final scroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.widgetWithText(TextButton, 'Replace'), 120, scrollable: scroll);
    await settle(t);
    await t.ensureVisible(find.widgetWithText(TextButton, 'Replace'));
    await settle(t);
    await t.tap(find.widgetWithText(TextButton, 'Replace'));
    await settle(t);
    expect(find.text('Replace with'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(PickerScreen), matching: find.byType(AppCard)).first);
    await settle(t);
    expect(r.items[0].ex, isNot(ex[0].id));
    expect(find.text('Exercise replaced'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(r.items[0], same(first));
    expect(find.text('Exercise replaced'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('удаление всех данных можно вернуть', (t) async {
    await boot(t);
    final now = DateTime.now();
    final ex = Content.I.exercises.values.first;
    final muscle = Content.I.muscles.keys.first;
    final s = Store.I;
    s
      ..profile = Profile(birthYear: 1985, weight: 77, days: 2, minutes: 35)
      ..start = now.subtract(const Duration(days: 10))
      ..addTest(TestResult('t_dnf', now.subtract(const Duration(days: 2)), 12, 11, false))
      ..addWorkout(Workout(now.subtract(const Duration(hours: 2)), 'Утренняя', 'program', 900, 60, const []))
      ..addRoutine('Мой комплекс', [RoutineItem(ex.id, 2, 10, 45, 5)])
      ..setPain('knee', 3, now);
    s
      ..focus.add(muscle)
      ..pinned.add(ex.id)
      ..changed();
    await settle(t);
    expect(find.byType(NavigationBar), findsOneWidget);

    await t.tap(find.byTooltip('Настройки'));
    await settle(t);
    final list = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Удалить все данные'), 200, scrollable: list);
    await t.ensureVisible(find.text('Удалить все данные'));
    await settle(t);
    await t.tap(find.text('Удалить все данные'));
    await settle(t);
    expect(find.text('Удалить все данные?'), findsOneWidget);
    expect(
      find.text(
        'Тесты, тренировки, комплексы, профиль и записи в Health Connect исчезнут. '
        'Сразу после удаления можно нажать «Вернуть».',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Отменить нельзя'), findsNothing);

    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(s.onboarded, isTrue);
    expect(s.workouts.length, 1);
    expect(find.text('Все данные удалены'), findsNothing);

    await t.tap(find.text('Удалить все данные'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await settle(t);
    expect(s.onboarded, isFalse);
    expect(s.workouts, isEmpty);
    expect(s.tests, isEmpty);
    expect(s.routines, isEmpty);
    expect(s.pains, isEmpty);
    expect(s.focus, isEmpty);
    expect(s.pinned, isEmpty);
    expect(s.start, isNull);
    expect(s.profile.weight, isNot(77));
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
    expect(find.text('Все данные удалены'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(s.onboarded, isTrue);
    expect(s.profile.weight, 77);
    expect(s.profile.days, 2);
    expect(s.profile.minutes, 35);
    expect(s.start, now.subtract(const Duration(days: 10)));
    expect(s.tests.single.l, 12);
    expect(s.workouts.single.title, 'Утренняя');
    expect(s.workouts.single.kind, 'program');
    expect(s.routines.single.name, 'Мой комплекс');
    expect(s.routines.single.items.single.ex, ex.id);
    expect(s.routines.single.items.single.sets, 2);
    expect(s.routines.single.items.single.target, 10);
    expect(s.routines.single.items.single.rest, 45);
    expect(s.routines.single.items.single.kg, 5);
    expect(s.pains.single.zone, 'knee');
    expect(s.pains.single.level, 3);
    expect(s.focus, [muscle]);
    expect(s.pinned, [ex.id]);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Все данные удалены'), findsNothing);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('удаление всех данных и его отмена переведены на английский', (t) async {
    setLang('en');
    addTearDown(() => setLang('ru'));
    await boot(t);
    Store.I
      ..profile = Profile(birthYear: 1985, weight: 77, days: 2, minutes: 35)
      ..addWorkout(Workout(DateTime.now(), 'Walk', 'walk', 1800, 120, const []));
    await settle(t);

    await t.tap(find.byTooltip('Settings'));
    await settle(t);
    final list = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Delete all data'), 200, scrollable: list);
    await t.ensureVisible(find.text('Delete all data'));
    await settle(t);
    await t.tap(find.text('Delete all data'));
    await settle(t);
    expect(find.text('Delete all data?'), findsOneWidget);
    expect(
      find.text(
        'Tests, workouts, routines, the profile and Health Connect entries will be gone. '
        'You can tap Undo right after deleting.',
      ),
      findsOneWidget,
    );

    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(t);
    expect(Store.I.onboarded, isFalse);
    expect(Store.I.workouts, isEmpty);
    expect(find.text('All data deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    for (final s in const [
      'Удалить все данные',
      'Удалить все данные?',
      'Тесты, тренировки, комплексы, профиль и записи в Health Connect исчезнут. '
          'Сразу после удаления можно нажать «Вернуть».',
      'Все данные удалены',
      'Вернуть',
    ]) {
      expect(untranslated, isNot(contains(s)), reason: s);
    }

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(Store.I.onboarded, isTrue);
    expect(Store.I.workouts.single.title, 'Walk');
    expect(Store.I.profile.weight, 77);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('расписание комплекса в листе дня недели можно вернуть', (t) async {
    final ex = Content.I.exercises.values.first;
    await show(t, const WeekScreen());
    final r = Store.I.addRoutine('Мой комплекс', [RoutineItem(ex.id, 3, 12, 60, 5)])..days = {1, 3};
    await settle(t);

    await t.tap(find.text('Вт'));
    await settle(t);
    expect(find.text('Вторник'), findsOneWidget);
    final tile = find.widgetWithText(CheckboxListTile, 'Мой комплекс');
    expect(t.widget<CheckboxListTile>(tile).value, isFalse);

    await t.tap(tile);
    await settle(t);
    expect(r.days, {1, 2, 3});
    expect(find.text('Вторник: комплекс «Мой комплекс» добавлен в расписание'), findsOneWidget);
    expect(find.text('Вернуть'), findsOneWidget);
    expect(t.widget<CheckboxListTile>(tile).value, isTrue);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.days, {1, 3});
    expect(find.text('Вторник: комплекс «Мой комплекс» добавлен в расписание'), findsNothing);
    expect(find.text('Вернуть'), findsNothing);
    expect(t.widget<CheckboxListTile>(tile).value, isFalse);

    await t.tap(tile);
    await settle(t);
    await t.tap(tile);
    await settle(t);
    expect(r.days, {1, 3});
    expect(find.text('Вторник: комплекс «Мой комплекс» убран из расписания'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.days, {1, 2, 3});
    expect(find.text('Вернуть'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('в листе дня недели отменяется только последнее изменение', (t) async {
    final ex = Content.I.exercises.values.first;
    await show(t, const WeekScreen());
    final r = Store.I.addRoutine('Мой комплекс', [RoutineItem(ex.id, 3, 12, 60, 5)])..days = {1};
    await settle(t);

    await t.tap(find.text('Пн'));
    await settle(t);
    final tile = find.widgetWithText(CheckboxListTile, 'Мой комплекс');
    await t.tap(tile);
    await settle(t);
    expect(r.days, isEmpty);
    expect(find.text('Понедельник: комплекс «Мой комплекс» убран из расписания'), findsOneWidget);

    await t.tap(tile);
    await settle(t);
    expect(r.days, {1});
    expect(find.text('Понедельник: комплекс «Мой комплекс» убран из расписания'), findsNothing);
    expect(find.text('Понедельник: комплекс «Мой комплекс» добавлен в расписание'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(r.days, isEmpty);
    expect(find.text('Вернуть'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('отмена в листе дня недели переведена на английский', (t) async {
    setLang('en');
    addTearDown(() => setLang('ru'));
    final ex = Content.I.exercises.values.first;
    await show(t, const WeekScreen());
    untranslated.clear();
    final r = Store.I.addRoutine('Мой комплекс', [RoutineItem(ex.id, 3, 12, 60, 5)]);
    await settle(t);

    await t.tap(find.text('Tue'));
    await settle(t);
    expect(find.text('Tuesday'), findsOneWidget);
    final tile = find.widgetWithText(CheckboxListTile, 'My routine');
    await t.tap(tile);
    await settle(t);
    expect(r.days, {2});
    expect(find.text('Tuesday: routine “My routine” added to the schedule'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(untranslated, isNot(contains('Вторник: комплекс «Мой комплекс» добавлен в расписание')));

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(r.days, isEmpty);
    expect(find.text('Undo'), findsNothing);

    await t.tap(tile);
    await settle(t);
    await t.tap(tile);
    await settle(t);
    expect(r.days, isEmpty);
    expect(find.text('Tuesday: routine “My routine” removed from the schedule'), findsOneWidget);
    expect(untranslated, isNot(contains('Вторник: комплекс «Мой комплекс» убран из расписания')));

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(r.days, {2});
    expect(t.takeException(), isNull);
  });

  void tapSemantics(WidgetTester t, String label) {
    final node = t.getSemantics(find.bySemanticsLabel(label));
    t.binding.renderViews.first.owner!.semanticsOwner!.performAction(node.id, SemanticsAction.tap);
  }

  testWidgets('карта тела: зоны доступны экранному диктору и открывают мышцы', (t) async {
    await boot(t);
    await selectTab(t, 'Тест');
    final handle = t.ensureSemantics();

    expect(find.bySemanticsLabel('Карта мышц, Спереди'), findsOneWidget);
    expect(find.bySemanticsLabel('Карта мышц, Сзади'), findsOneWidget);
    const chest = 'Зона: Большая грудная';
    const hand = 'Зона: Межкостные и мышцы большого пальца';
    expect(find.bySemanticsLabel(chest), findsOneWidget);
    expect(find.bySemanticsLabel(hand), findsOneWidget);

    for (final label in [chest, hand]) {
      final node = t.getSemantics(find.bySemanticsLabel(label));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue, reason: label);
      final r = t.getRect(find.bySemanticsLabel(label));
      expect(r.width, greaterThanOrEqualTo(48), reason: label);
      expect(r.height, greaterThanOrEqualTo(48), reason: label);
    }

    tapSemantics(t, chest);
    await settle(t);
    expect(find.byType(MuscleScreen), findsOneWidget);
    expect(find.text('Большая грудная'), findsOneWidget);

    // Статическая карта на экране мышцы остаётся одной подписью без кнопок-зон.
    expect(find.bySemanticsLabel(RegExp(r'^Зона: ')), findsNothing);
    expect(find.bySemanticsLabel('Карта мышц, Спереди'), findsOneWidget);
    handle.dispose();
    expect(t.takeException(), isNull);
  });

  testWidgets('карта тела: зона из нескольких мышц открывает лист мышц', (t) async {
    await boot(t);
    await selectTab(t, 'Тест');
    final handle = t.ensureSemantics();

    const zone = 'Зона: Бицепс плеча, Плечевая и плечелучевая';
    expect(find.bySemanticsLabel(zone), findsOneWidget);
    tapSemantics(t, zone);
    await settle(t);
    expect(find.text('Мышцы этой зоны'), findsOneWidget);
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    final row = find.descendant(of: sheet, matching: find.text('Плечевая и плечелучевая'));
    expect(row, findsOneWidget);
    await t.tap(row);
    await settle(t);
    expect(find.byType(MuscleScreen), findsOneWidget);
    expect(find.text('Плечевая и плечелучевая'), findsOneWidget);
    handle.dispose();
    expect(t.takeException(), isNull);
  });

  testWidgets('карта тела: промах рядом с маленькой зоной попадает в её 48dp-цель', (t) async {
    await boot(t);
    await selectTab(t, 'Тест');
    final handle = t.ensureSemantics();

    const hand = 'Зона: Межкостные и мышцы большого пальца';
    final r = t.getRect(find.bySemanticsLabel(hand));
    // Точка у края 48dp-цели, за пределами маленького контура кисти.
    await t.tapAt(Offset(r.left + 4, r.bottom - 2));
    await settle(t);
    expect(find.byType(MuscleScreen), findsOneWidget);
    expect(find.text('Межкостные и мышцы большого пальца'), findsOneWidget);
    handle.dispose();
    expect(t.takeException(), isNull);
  });

  testWidgets('карта тела: при шрифте 2x зоны не меньше 48dp и без переполнений', (t) async {
    await boot(t, text: 2);
    await selectTab(t, 'Тест');
    final handle = t.ensureSemantics();

    for (final label in const [
      'Зона: Большая грудная',
      'Зона: Бицепс плеча, Плечевая и плечелучевая',
      'Зона: Икроножная, Камбаловидная, Задняя большеберцовая',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      final r = t.getRect(find.bySemanticsLabel(label));
      expect(r.width, greaterThanOrEqualTo(48), reason: label);
      expect(r.height, greaterThanOrEqualTo(48), reason: label);
    }
    handle.dispose();
    expect(t.takeException(), isNull);
  });

  testWidgets('карта тела: зоны переведены на английский', (t) async {
    final ru = Content.I;
    addTearDown(() => Content.I = ru);
    final src = File('assets/data/content.json').readAsStringSync();
    final j = jsonDecode(src) as Map<String, dynamic>;
    Content.overlay(j, jsonDecode(File('assets/data/content_en.json').readAsStringSync()));
    final eng = Content.parse(jsonEncode(j));
    setLang('en');
    Content.I = eng;
    untranslated.clear();
    await boot(t, store: Store(eng));
    await selectTab(t, 'Test');
    final handle = t.ensureSemantics();

    expect(find.bySemanticsLabel('Muscle map, Front'), findsOneWidget);
    const chest = 'Area: Pectoralis major';
    const hand = 'Area: Interossei and thumb muscles';
    expect(find.bySemanticsLabel(chest), findsOneWidget);
    expect(find.bySemanticsLabel(hand), findsOneWidget);
    expect(untranslated, isNot(contains('Зона: Pectoralis major')));

    tapSemantics(t, chest);
    await settle(t);
    expect(find.byType(MuscleScreen), findsOneWidget);
    expect(find.text('Muscle'), findsOneWidget);
    expect(find.text('Pectoralis major'), findsOneWidget);
    handle.dispose();
    expect(t.takeException(), isNull);
  });
}
