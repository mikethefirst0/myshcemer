import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/active.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/reminders.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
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

  Store fresh() {
    SharedPreferences.setMockInitialValues({});
    return Store.I = Store(c)
      ..saveFailed = false
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
  }

  ActiveWorkout draft(Store s, DateTime at) {
    final plan = s.todaySession.take(2).toList();
    return ActiveWorkout(
      started: at.subtract(const Duration(minutes: 9)),
      at: at,
      title: 'Тренировка, неделя 1',
      kind: 'program',
      items: ActiveWorkout.itemsOf(plan, null),
      index: 1,
      done: [DoneExercise(plan.first.ex.id, plan.first.sets, plan.first.target, 'easy')],
      rows: const [0],
      elapsed: 200,
      seconds: 180,
      kcal: 12,
    );
  }

  group('слот @plan', () {
    test('выключенное напоминание не попадает в расписание', () {
      final s = fresh();
      final now = DateTime.now();
      expect(s.planRemind, isFalse);
      expect(s.planTime, defaultPlanTime);
      expect(s.remindersAt(now).where((e) => e['id'] == '@plan'), isEmpty);
    });

    test('включённое напоминание приходит каждый день в выбранное время', () {
      final s = fresh()
        ..planRemind = true
        ..planTime = 19 * 60 + 30;
      final now = DateTime.now();
      final items = s.todaySession;
      final min = (items.fold(0, (a, i) => a + i.seconds) / 60).round();
      final slot = s.remindersAt(now).singleWhere((e) => e['id'] == '@plan');
      expect(slot['n'], 'Пора тренироваться');
      expect(slot['s'], 'Тренировка дня: $min мин, ${plural(items.length, 'упражнение', 'упражнения', 'упражнений')}');
      expect(slot['t'], 19 * 60 + 30);
      expect(slot['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(slot.containsKey('done'), isFalse);
      expect(slot.containsKey('x'), isFalse);
    });

    test('текст напоминания переводится на английский', () {
      final s = fresh()..planRemind = true;
      setLang('en');
      final slot = s.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@plan');
      expect(slot['n'], 'Time to work out');
      expect(slot['s'], startsWith('Workout of the day: '));
      expect(slot['s'], contains(' min, '));
      setLang('ru');
    });

    test('сделанная тренировка дня пропускает только сегодняшний день', () {
      final s = fresh()..planRemind = true;
      final now = DateTime.now();
      s.workouts.add(Workout(now, 'Тренировка, неделя 1', 'program', 900, 60, [DoneExercise('march', 1, 10, 'ok')]));
      final slot = s.remindersAt(now).singleWhere((e) => e['id'] == '@plan');
      expect(slot['done'], '${now.year}-${now.month}-${now.day}');
      expect(slot['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(slot['t'], defaultPlanTime);
    });

    test('красные флаги, черновик и пустой план отключают напоминание', () {
      final s = fresh()..planRemind = true;
      final now = DateTime.now();
      s.redFlags = true;
      expect(s.remindersAt(now).where((e) => e['id'] == '@plan'), isEmpty);
      s.redFlags = false;
      s.keepActive(draft(s, now));
      expect(s.remindersAt(now).where((e) => e['id'] == '@plan'), isEmpty);
      s.active = null;
      final until = now.add(const Duration(days: 7));
      s.progress = {for (final id in c.exercises.keys) id: Progress(10, blocked: until)};
      expect(s.todaySession, isEmpty);
      expect(s.remindersAt(now).where((e) => e['id'] == '@plan'), isEmpty);
    });

    test('настройка хранится в данных и копии, сбрасывается и чинит неверное время', () {
      final s = fresh()
        ..planRemind = true
        ..planTime = 7 * 60 + 15;
      final raw = jsonEncode(s.toJson());
      final t = fresh();
      t.importJson(raw);
      expect(t.planRemind, isTrue);
      expect(t.planTime, 7 * 60 + 15);
      t.reset();
      expect(t.planRemind, isFalse);
      expect(t.planTime, defaultPlanTime);
      // Некорректное время из старой копии заменяется временем по умолчанию.
      final j = jsonDecode(raw) as Map<String, dynamic>..['planTime'] = 5000;
      final u = fresh();
      u.importJson(jsonEncode(j));
      expect(u.planTime, defaultPlanTime);
    });

    test('прогулка, короткое своё занятие и вчерашняя тренировка не отмечают сегодняшний день', () {
      final s = fresh()..planRemind = true;
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
      s.workouts.addAll([
        Workout(now, 'Прогулка', 'walk', 900, 60, const []),
        Workout(now, 'Своё', 'own', 300, 20, [DoneExercise('march', 1, 10, 'ok')]),
        Workout(yesterday, 'Тренировка, неделя 1', 'program', 900, 60, [DoneExercise('march', 1, 10, 'ok')]),
      ]);
      final slot = s.remindersAt(now).singleWhere((e) => e['id'] == '@plan');
      expect(slot.containsKey('done'), isFalse);
      // Своё занятие от десяти минут уже считается тренировкой дня.
      s.workouts.add(Workout(now, 'Своё', 'own', 600, 40, [DoneExercise('march', 1, 10, 'ok')]));
      final done = s.remindersAt(now).singleWhere((e) => e['id'] == '@plan');
      expect(done['done'], '${now.year}-${now.month}-${now.day}');
    });

    test('границы времени: 00:00 и 23:59 допустимы, остальное чинится', () {
      final s = fresh()..planRemind = true;
      final now = DateTime.now();
      final raw = jsonEncode(s.toJson());
      for (final m in [0, 1439]) {
        final j = jsonDecode(raw) as Map<String, dynamic>..['planTime'] = m;
        final u = fresh()..importJson(jsonEncode(j));
        expect(u.planTime, m);
        expect(u.remindersAt(now).singleWhere((e) => e['id'] == '@plan')['t'], m);
      }
      for (final bad in [-1, 1440, '420']) {
        final j = jsonDecode(raw) as Map<String, dynamic>..['planTime'] = bad;
        final u = fresh()..importJson(jsonEncode(j));
        expect(u.planTime, defaultPlanTime, reason: '$bad');
      }
    });
  });

  group('экран «Напоминания»', () {
    const ch = MethodChannel('opora/host');

    setUp(() {
      setLang('ru');
      SharedPreferences.setMockInitialValues({});
    });

    Finder vertical() =>
        find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

    Future<void> open(WidgetTester t, {bool allowed = true, void Function(Store s)? setup}) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
        if (m.method == 'askNotify') return allowed;
        if (m.method == 'notify') return true;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
      Store.I = Store(c)
        ..saveFailed = false
        ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
        ..onboarded = true;
      setup?.call(Store.I);
      await Store.I.load();
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: const RemindersScreen()));
      await settle(t);
    }

    testWidgets('переключатель включает напоминание и показывает выбор времени', (t) async {
      await open(t);
      final tile = find.widgetWithText(SwitchListTile, 'Напоминать о тренировке дня');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Каждый день в выбранное время'), findsOneWidget);
      expect(find.text('Время напоминания'), findsNothing);
      await t.tap(tile);
      await settle(t);
      expect(Store.I.planRemind, isTrue);
      expect(find.text('Каждый день в 18:00'), findsOneWidget);
      expect(find.text('Время напоминания'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('без разрешения на уведомления переключатель остаётся выключенным', (t) async {
      await open(t, allowed: false);
      final tile = find.widgetWithText(SwitchListTile, 'Напоминать о тренировке дня');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      await t.tap(tile);
      await settle(t);
      expect(Store.I.planRemind, isFalse);
      expect(find.text('Время напоминания'), findsNothing);
      expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('тексты напоминания о тренировке дня переводятся на английский', (t) async {
      setLang('en');
      await open(t);
      final title = find.text('Daily workout reminder');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(title, findsOneWidget);
      expect(find.text('Every day at a time you choose'), findsOneWidget);
      await t.tap(title);
      await settle(t);
      expect(Store.I.planRemind, isTrue);
      expect(find.text('Every day at 18:00'), findsOneWidget);
      expect(find.text('Reminder time'), findsOneWidget);
      final hint = find.text(
        'There is no reminder if the workout of the day is already done, red flags are set, or no exercises fit '
        "today's restrictions. While an unfinished workout exists, it reminds instead. Tap to open the Today tab.",
      );
      await t.scrollUntilVisible(hint, 200, scrollable: vertical());
      await settle(t);
      expect(hint, findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('подзаголовок объясняет паузу, пустой план и сделанную тренировку', (t) async {
      await open(
        t,
        setup: (s) => s
          ..planRemind = true
          ..redFlags = true,
      );
      final tile = find.widgetWithText(SwitchListTile, 'Напоминать о тренировке дня');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Напоминания на паузе: отмечены красные флаги'), findsOneWidget);

      final until = DateTime.now().add(const Duration(days: 7));
      Store.I
        ..redFlags = false
        ..progress = {for (final id in c.exercises.keys) id: Progress(10, blocked: until)}
        ..changed();
      await settle(t);
      expect(Store.I.todaySession, isEmpty);
      expect(find.text('Сегодня упражнений нет — проверьте ограничения'), findsOneWidget);

      Store.I
        ..progress = {}
        ..workouts.add(Workout(DateTime.now(), 'Тренировка, неделя 1', 'program', 900, 60, const []))
        ..changed();
      await settle(t);
      expect(find.text('Сегодня уже сделано. Следующее напоминание завтра в 18:00'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('раздел тренировки дня — заголовок и пояснение при шрифте 2x', (t) async {
      await open(t);
      final heading = find.text('Тренировка дня');
      await t.scrollUntilVisible(heading, 200, scrollable: vertical());
      await settle(t);
      expect(
        find.ancestor(
          of: heading,
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Напоминание не придёт, если тренировка дня уже сделана, включены красные флаги или на сегодня '
          'нет упражнений по ограничениям. Пока есть незаконченная тренировка, напоминает она. Нажатие '
          'откроет вкладку «Сегодня».',
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('выбор времени меняет время напоминания, подзаголовок и слот', (t) async {
      await open(t, setup: (s) => s..planRemind = true);
      final tile = find.text('Время напоминания');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      await t.tap(tile);
      await settle(t);
      // В открытом диалоге подсказка повторяет название строки.
      expect(find.text('Время напоминания'), findsNWidgets(2));
      await t.tap(find.byTooltip('Switch to text input mode'));
      await settle(t);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await t.enterText(fields.at(0), '07');
      await t.enterText(fields.at(1), '15');
      await settle(t);
      await t.tap(find.text('Готово'));
      await settle(t);
      expect(Store.I.planTime, 7 * 60 + 15);
      expect(find.text('Время напоминания'), findsOneWidget);
      expect(find.text('Каждый день в 07:15'), findsOneWidget);
      expect(find.text('07:15'), findsOneWidget);
      final slot = Store.I.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@plan');
      expect(slot['t'], 7 * 60 + 15);
      expect(t.takeException(), isNull);
    });

    testWidgets('отмена в выборе времени оставляет время прежним', (t) async {
      await open(
        t,
        setup: (s) => s
          ..planRemind = true
          ..planTime = 9 * 60,
      );
      final tile = find.text('Время напоминания');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Каждый день в 09:00'), findsOneWidget);
      await t.tap(tile);
      await settle(t);
      expect(find.text('09:00'), findsWidgets);
      await t.tap(find.text('Отмена'));
      await settle(t);
      expect(Store.I.planTime, 9 * 60);
      expect(find.text('Каждый день в 09:00'), findsOneWidget);
      expect(find.text('Готово'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('строка «Напоминания» в настройках', () {
    const ch = MethodChannel('opora/host');

    setUp(() {
      setLang('ru');
      SharedPreferences.setMockInitialValues({});
    });

    Finder vertical() =>
        find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

    Future<void> open(WidgetTester t, {void Function(Store s)? setup}) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async => null);
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
      Store.I = Store(c)
        ..saveFailed = false
        ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
        ..onboarded = true;
      setup?.call(Store.I);
      await Store.I.load();
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: const SettingsScreen()));
      await settle(t);
    }

    testWidgets('включённое напоминание показывает время тренировки дня в сводке', (t) async {
      await open(
        t,
        setup: (s) => s
          ..planRemind = true
          ..planTime = 7 * 60 + 15,
      );
      final title = find.text('Перерывы, тренировка дня и проверка мышц');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Перерывы выключены, тренировка дня в 07:15'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('выключенное напоминание не упоминается в сводке', (t) async {
      await open(t);
      final title = find.text('Перерывы, тренировка дня и проверка мышц');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Перерывы выключены'), findsOneWidget);
      expect(find.textContaining('тренировка дня в'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('сводка переводится на английский', (t) async {
      setLang('en');
      await open(
        t,
        setup: (s) => s
          ..planRemind = true
          ..planTime = 7 * 60 + 15,
      );
      final title = find.text('Breaks, daily workout and muscle check');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Breaks are off, daily workout at 07:15'), findsOneWidget);
      setLang('ru');
      await t.pumpWidget(const SizedBox());
    });
  });

  group('ссылка @plan', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      setLang('ru');
    });

    testWidgets('открывает вкладку «Сегодня»', (t) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = fresh();
      await s.load();
      await t.pumpWidget(const OporaApp());
      await settle(t);
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Прогресс')));
      await settle(t);
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);
      openLink('@plan');
      await settle(t);
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(find.text('Сегодня'), findsWidgets);
      await t.pumpWidget(const SizedBox());
    });
  });
}
