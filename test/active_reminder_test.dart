import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/active.dart';
import 'package:opora/logic/active_reminder.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/reminders.dart';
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

  /// Draft of two exercises with [done] finished ones, the last mark at [at].
  ActiveWorkout draft(Store s, DateTime at, {int done = 1}) {
    final plan = s.todaySession.take(2).toList();
    return ActiveWorkout(
      started: at.subtract(const Duration(minutes: 9)),
      at: at,
      title: 'Тренировка, неделя 1',
      kind: 'program',
      items: ActiveWorkout.itemsOf(plan, null),
      index: done,
      done: [for (final i in plan.take(done)) DoneExercise(i.ex.id, i.sets, i.target, 'easy')],
      rows: [for (var i = 0; i < done; i++) i],
      elapsed: 200,
      seconds: 180,
      kcal: 12,
    );
  }

  /// Draft without a single mark: nothing to remind about.
  ActiveWorkout blank(Store s, DateTime at) => ActiveWorkout(
    started: at.subtract(const Duration(minutes: 9)),
    at: at,
    title: 'Тренировка, неделя 1',
    kind: 'program',
    items: ActiveWorkout.itemsOf(s.todaySession.take(2).toList(), null),
  );

  group('логика', () {
    test('напоминание приходит через 30 минут и живёт до конца окна возобновления', () {
      final s = fresh();
      final at = DateTime(2026, 3, 2, 10, 0);
      final a = draft(s, at);
      final r = activeReminderFor(a, DateTime(2026, 3, 2, 10, 10))!;
      expect(r.at, DateTime(2026, 3, 2, 10, 30));
      expect(r.until, DateTime(2026, 3, 2, 16, 0));
      s.keepActive(a);
      final list = s.remindersAt(DateTime(2026, 3, 2, 10, 10));
      final slot = list.singleWhere((e) => e['id'] == '@active');
      expect(slot['n'], 'Незаконченная тренировка');
      expect(slot['s'], 'Сделано 1 из 2. Вернитесь и продолжите занятие');
      expect(slot['t'], 10 * 60 + 30);
      expect(slot['d'], isEmpty);
      expect(slot['on'], '2026-3-2');
      expect(slot['x'], 330);
      // The host gets this reminder only in the background; other reminders are always passed on.
      expect(remindersForHost(list, foreground: false), list);
      expect(remindersForHost(list, foreground: true).where((e) => e['id'] == '@active'), isEmpty);
      final other = [
        {'id': '@desk', 't': 600},
      ];
      expect(remindersForHost([...other, slot], foreground: true), other);
    });

    test('напоминание не ставится для пустого, истёкшего или уже наступившего срока', () {
      final s = fresh();
      final at = DateTime(2026, 3, 2, 10, 0);
      final b = blank(s, at);
      expect(b.blank, isTrue);
      expect(activeReminderFor(b, DateTime(2026, 3, 2, 10, 10)), isNull);
      s.keepActive(b);
      expect(s.remindersAt(DateTime(2026, 3, 2, 10, 10)).where((e) => e['id'] == '@active'), isEmpty);
      final a = draft(s, at);
      expect(activeReminderFor(a, DateTime(2026, 3, 2, 10, 30)), isNull);
      expect(activeReminderFor(a, DateTime(2026, 3, 2, 16, 0)), isNull);
      // Clock moved back: the last mark is in the future, so the draft is not resumable either.
      expect(activeReminderFor(a, DateTime(2026, 3, 2, 9, 0)), isNull);
      s.keepActive(a);
      expect(s.remindersAt(DateTime(2026, 3, 2, 16, 0)).where((e) => e['id'] == '@active'), isEmpty);
    });

    test('в тихие часы напоминание переносится на 8 утра, если окно ещё открыто', () {
      final s = fresh();
      final early = draft(s, DateTime(2026, 3, 2, 6, 45));
      final r = activeReminderFor(early, DateTime(2026, 3, 2, 6, 50))!;
      expect(r.at, DateTime(2026, 3, 2, 8, 0));
      expect(r.until, DateTime(2026, 3, 2, 12, 45));
      s.keepActive(early);
      final slot = s.remindersAt(DateTime(2026, 3, 2, 6, 50)).singleWhere((e) => e['id'] == '@active');
      expect(slot['t'], 8 * 60);
      expect(slot['on'], '2026-3-2');
      expect(slot['x'], 285);
      // Before 22:00 the reminder stays where it is.
      final evening = draft(s, DateTime(2026, 3, 2, 21, 0));
      expect(activeReminderFor(evening, DateTime(2026, 3, 2, 21, 5))!.at, DateTime(2026, 3, 2, 21, 30));
      // At 21:30 it would move to 08:00, past the draft window that ends at 03:30, so there is no reminder.
      expect(activeReminderFor(draft(s, DateTime(2026, 3, 2, 21, 30)), DateTime(2026, 3, 2, 21, 35)), isNull);
      expect(activeReminderFor(draft(s, DateTime(2026, 3, 2, 23, 30)), DateTime(2026, 3, 2, 23, 35)), isNull);
      // Five in the morning: 08:00 is still inside the window that ends at 11:00.
      final dawn = activeReminderFor(draft(s, DateTime(2026, 3, 2, 5, 0)), DateTime(2026, 3, 2, 5, 10))!;
      expect(dawn.at, DateTime(2026, 3, 2, 8, 0));
      expect(dawn.until, DateTime(2026, 3, 2, 11, 0));
    });

    test('текст напоминания переводится на английский', () {
      final s = fresh();
      s.keepActive(draft(s, DateTime(2026, 3, 2, 10, 0)));
      setLang('en');
      final slot = s.remindersAt(DateTime(2026, 3, 2, 10, 10)).singleWhere((e) => e['id'] == '@active');
      expect(slot['n'], 'Unfinished workout');
      expect(slot['s'], 'Done 1 of 2. Come back and continue the workout');
      setLang('ru');
    });

    test('границы тихих часов и окна возобновления', () {
      final s = fresh();
      // 07:30 + 30 минут = ровно 08:00: переносить некуда, напоминание на месте.
      final morning = activeReminderFor(draft(s, DateTime(2026, 3, 2, 7, 30)), DateTime(2026, 3, 2, 7, 40))!;
      expect(morning.at, DateTime(2026, 3, 2, 8, 0));
      expect(morning.until, DateTime(2026, 3, 2, 13, 30));
      // 02:00: перенос на 08:00 совпадает с концом окна (08:00) — напоминания нет.
      expect(activeReminderFor(draft(s, DateTime(2026, 3, 2, 2, 0)), DateTime(2026, 3, 2, 2, 10)), isNull);
      s.keepActive(draft(s, DateTime(2026, 3, 2, 2, 0)));
      expect(s.remindersAt(DateTime(2026, 3, 2, 2, 10)).where((e) => e['id'] == '@active'), isEmpty);
      // 02:01: до конца окна остаётся одна минута, напоминание в 08:00 ещё живо.
      s.keepActive(draft(s, DateTime(2026, 3, 2, 2, 1)));
      final slot = s.remindersAt(DateTime(2026, 3, 2, 2, 10)).singleWhere((e) => e['id'] == '@active');
      expect(slot['t'], 8 * 60);
      expect(slot['on'], '2026-3-2');
      expect(slot['x'], 1);
      expect(slot['s'], 'Сделано 1 из 2. Вернитесь и продолжите занятие');
    });

    test('черновик без завершённых упражнений, но с отметкой подхода, тоже напоминает', () {
      final s = fresh();
      final at = DateTime(2026, 3, 2, 10, 0);
      final a = ActiveWorkout(
        started: at.subtract(const Duration(minutes: 9)),
        at: at,
        title: 'Тренировка, неделя 1',
        kind: 'program',
        items: ActiveWorkout.itemsOf(s.todaySession.take(2).toList(), null),
        set: 2,
      );
      expect(a.blank, isFalse);
      expect(activeReminderFor(a, DateTime(2026, 3, 2, 10, 10))!.at, DateTime(2026, 3, 2, 10, 30));
      s.keepActive(a);
      final slot = s.remindersAt(DateTime(2026, 3, 2, 10, 10)).singleWhere((e) => e['id'] == '@active');
      expect(slot['s'], 'Сделано 0 из 2. Вернитесь и продолжите занятие');
      setLang('en');
      final en = s.remindersAt(DateTime(2026, 3, 2, 10, 10)).singleWhere((e) => e['id'] == '@active');
      expect(en['s'], 'Done 0 of 2. Come back and continue the workout');
      setLang('ru');
    });

    test('remindersForHost не меняет исходный список и возвращает его же в фоне', () {
      final other = {'id': '@desk', 't': 600};
      final slot = {'id': '@active', 't': 630};
      final last = {'id': 'r1', 't': 720};
      final list = [other, slot, last];
      final foreground = remindersForHost(list, foreground: true);
      expect(foreground, [other, last]);
      expect(list, [other, slot, last]);
      expect(identical(remindersForHost(list, foreground: false), list), isTrue);
      expect(foreground.first, same(other));
      expect(foreground.last, same(last));
    });
  });

  group('ссылка @active', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      setLang('ru');
    });

    void phoneSize(WidgetTester t) {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    Future<void> progressTab(WidgetTester t) async {
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Прогресс')));
      await settle(t);
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);
    }

    testWidgets('открывает незаконченную тренировку с того же места', (t) async {
      phoneSize(t);
      final s = fresh();
      await s.load();
      final at = DateTime.now().subtract(const Duration(minutes: 10));
      s.keepActive(draft(s, at));
      await t.pumpWidget(const OporaApp());
      await settle(t);
      await progressTab(t);
      openLink('@active');
      await settle(t);
      expect(find.byType(Player), findsOneWidget);
      expect(find.text('2 из 2'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('без черновика открывает вкладку «Сегодня»', (t) async {
      phoneSize(t);
      final s = fresh();
      await s.load();
      await t.pumpWidget(const OporaApp());
      await settle(t);
      await progressTab(t);
      openLink('@active');
      await settle(t);
      expect(find.byType(Player), findsNothing);
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(find.text('Сегодня'), findsWidgets);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('истёкший черновик открывает «Сегодня» с записью сделанного', (t) async {
      phoneSize(t);
      final s = fresh();
      await s.load();
      await t.pumpWidget(const OporaApp());
      await settle(t);
      await progressTab(t);
      s
        ..keepActive(draft(s, DateTime.now().subtract(const Duration(hours: 7))))
        ..changed();
      await settle(t);
      openLink('@active');
      await settle(t);
      expect(find.byType(Player), findsNothing);
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(find.text('Записать сделанное'), findsOneWidget);
      expect(find.text('Сделано 1 из 2'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('экран «Напоминания»', () {
    const explanation =
        'Если уйти из приложения посреди занятия, через 30 минут придёт напоминание продолжить — '
        'пока занятие можно возобновить (6 часов после последней отметки). С 22:00 до 8:00 напоминание '
        'ждёт утра. Нажатие на него сразу откроет тренировку с того же места.';
    const footer =
        'Если напоминания не приходят, разрешите приложению автозапуск и снимите ограничения батареи '
        'в настройках телефона.';

    setUp(() => setLang('ru'));

    Future<void> open(WidgetTester t, {double height = 740, double text = 2}) async {
      t.view.physicalSize = Size(360, height);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: const RemindersScreen()));
      await settle(t);
    }

    Finder vertical() =>
        find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

    testWidgets('объяснение о незаконченной тренировке — заголовок раздела и текст при шрифте 2x', (t) async {
      final s = fresh();
      await s.load();
      await open(t);

      final heading = find.text('Незаконченная тренировка');
      await t.scrollUntilVisible(heading, 200, scrollable: vertical());
      await settle(t);
      expect(heading, findsOneWidget);
      // Заголовок объявлен для чтения с экрана как заголовок раздела.
      expect(
        find.ancestor(
          of: heading,
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true),
        ),
        findsOneWidget,
      );
      expect(find.text(explanation), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('раздел стоит среди пояснений о напоминаниях, общая подсказка остаётся внизу', (t) async {
      final s = fresh();
      await s.load();
      await open(t, height: 2600, text: 1);

      final heading = find.text('Незаконченная тренировка');
      final notes = find.text(explanation);
      final known = find.text('Что известно');
      final own = find.text('Свои комплексы');
      final tip = find.text(footer);
      for (final f in [heading, notes, known, own, tip]) {
        expect(f, findsOneWidget);
      }
      expect(t.getTopLeft(heading).dy, lessThan(t.getTopLeft(notes).dy));
      expect(t.getTopLeft(notes).dy, lessThan(t.getTopLeft(known).dy));
      expect(t.getTopLeft(known).dy, lessThan(t.getTopLeft(own).dy));
      expect(t.getTopLeft(own).dy, lessThan(t.getTopLeft(tip).dy));
      expect(t.takeException(), isNull);
    });

    testWidgets('объяснение переводится на английский', (t) async {
      setLang('en');
      final s = fresh();
      await s.load();
      await open(t);

      final heading = find.text('Unfinished workout');
      await t.scrollUntilVisible(heading, 200, scrollable: vertical());
      await settle(t);
      expect(heading, findsOneWidget);
      expect(
        find.text(
          'If you leave the app during a workout, in 30 minutes a reminder will offer to continue while '
          'the workout can still be resumed (6 hours after the last mark). Between 22:00 and 8:00 the '
          'reminder waits until morning. Tap it to reopen the workout at the same place.',
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  });

  group('фон и возврат в приложение', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      setLang('ru');
    });

    testWidgets('напоминание о незаконченной тренировке уходит системе только в фоне', (t) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const ch = MethodChannel('opora/host');
      final sent = <List<dynamic>>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
        if (m.method == 'remind') sent.add(jsonDecode(m.arguments as String) as List<dynamic>);
        if (m.method == 'notify') return true;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
      bool hasActive(List<dynamic> list) => list.any((e) => (e as Map)['id'] == '@active');

      // Настоящая загрузка приложения подключает слежение за жизненным циклом (_wire).
      await t.pumpWidget(const Bootstrap());
      // Ресурсы и настройки читаются настоящими асинхронными вызовами: даём им завершиться.
      for (var i = 0; i < 20 && find.byType(OporaApp).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump(const Duration(milliseconds: 120));
      }
      await settle(t);
      expect(find.byType(OporaApp), findsOneWidget);
      expect(sent, isNotEmpty);
      expect(hasActive(sent.last), isFalse);

      final s = Store.I;
      s.keepActive(draft(s, DateTime.now().subtract(const Duration(minutes: 10))));
      await settle(t);
      // На переднем плане напоминание о тренировке системе не передаётся: черновик виден на «Сегодня».
      expect(sent.every(hasActive), isFalse);

      final expected = activeReminderFor(s.active!, DateTime.now());
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(t);
      if (expected != null) {
        // Уход в фон: слот @active уходит системе вместе с остальными напоминаниями.
        expect(hasActive(sent.last), isTrue);
        final slot = sent.last.cast<Map>().singleWhere((e) => e['id'] == '@active');
        expect(slot['n'], tr('Незаконченная тренировка'));
        expect(slot['s'], tr('Сделано 1 из 2. Вернитесь и продолжите занятие'));
        expect(slot['t'], expected.at.hour * 60 + expected.at.minute);
        expect(slot['on'], '${expected.at.year}-${expected.at.month}-${expected.at.day}');
        expect(slot['x'], (expected.until.difference(expected.at).inSeconds / 60).ceil());
      } else {
        // Поздним вечером и до двух часов ночи окно закрывается раньше восьми утра — слота нет.
        expect(hasActive(sent.last), isFalse);
      }

      // Возврат в приложение снимает напоминание: система получает список без @active.
      final calls = sent.length;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(hasActive(sent.last), isFalse);
      expect(sent.length, expected == null ? calls : calls + 1);
      await t.pumpWidget(const SizedBox());
    });
  });
}
