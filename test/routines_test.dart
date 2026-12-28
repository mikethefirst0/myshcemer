import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/routines.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/catalog.dart';
import 'package:opora/screens/exercise.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/reminders.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/screens/week.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  late Content c;
  setUpAll(() async {
    c = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
    Future<void> font(String n, String p) async {
      final b = File(p).readAsBytesSync();
      await (FontLoader(n)..addFont(Future.value(ByteData.view(b.buffer)))).load();
    }

    await font('Golos', 'assets/fonts/Golos.ttf');
    final root = File(Platform.resolvedExecutable).path
        .split('${Platform.pathSeparator}cache${Platform.pathSeparator}')
        .first;
    final icons = '$root/cache/artifacts/material_fonts/materialicons-regular.otf';
    if (File(icons).existsSync()) await font('MaterialIcons', icons);
  });

  Store fresh() {
    SharedPreferences.setMockInitialValues({});
    return Store.I = Store(c)
      ..saveFailed = false
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
  }

  group('логика', () {
    test('черновик под каждую цель укладывается во время и не повторяется', () {
      final s = fresh();
      for (final g in goals) {
        for (final m in [5, 10, 20, 30]) {
          for (final seed in [0, 1, 2]) {
            final l = s.planner.build(g, m, seed: seed);
            expect(l, isNotEmpty, reason: '${g.id} $m');
            expect(l.map((i) => i.ex.id).toSet().length, l.length, reason: '${g.id} $m');
            expect(secondsOf(l), lessThanOrEqualTo(m * 60 + 75), reason: '${g.id} $m');
            expect(l.every((i) => s.planner.allowed(i.ex, ctx: g.ctx)), isTrue);
          }
          if (m >= 20 && g.ctx == null) {
            // ignore: avoid_print
            print('${g.id} $m: ${(secondsOf(s.planner.build(g, m)) / 60).toStringAsFixed(1)}');
          }
        }
      }
    });

    test('копия данных хранит комплексы, старая копия читается', () {
      final s = fresh();
      final r = s.addRoutine('Утро', s.planner.build(goals[1], 20).map(routineItem).toList())
        ..days = {1, 4}
        ..auto = false;
      r.items.first.rest = 0;
      s
        ..palette = 'indigo'
        ..black = true
        ..name = 'myo';
      final j = jsonEncode(s.toJson());
      final n = fresh()..importJson(j);
      expect(jsonEncode(n.toJson()), j);
      final old = jsonDecode(j) as Map<String, dynamic>
        ..remove('routines')
        ..remove('palette')
        ..remove('black')
        ..remove('name');
      n.importJson(jsonEncode(old));
      expect(n.routines, isEmpty);
      expect(n.palette, 'petrol');
      final bad = jsonDecode(j) as Map<String, dynamic>;
      (bad['routines'][0]['i'] as List).add({'id': 'нет такого', 's': 1, 't': 1, 'r': 1});
      n.importJson(jsonEncode(bad));
      expect(n.routines.single.items.length, r.items.length);
    });

    test('отзыв меняет дозу внутри комплекса, а программа не трогается', () {
      final s = fresh();
      final e = c.exercises.values.firstWhere((e) => e.type == 'str' && !e.dose.sec && e.dose.hold == 0);
      final r = s.addRoutine('А', [RoutineItem(e.id, 3, e.dose.lo, 60), RoutineItem(e.id, 3, 50, 60)]);
      Workout w(String f, [int sec = 700]) =>
          Workout(DateTime.now(), 'А', 'own', sec, 50, [DoneExercise(e.id, 3, e.dose.lo, f)]);
      s.addWorkout(w('easy'), routine: r, own: [r.items[0]]);
      expect(r.items[0].target, e.dose.lo + 2);
      expect(r.items[1].target, 50);
      expect(s.progress, isEmpty);
      expect(s.weekProgramDone, 1);
      expect(s.doneToday, isTrue);
      s.addWorkout(w('ok'), routine: r, own: [r.items[1]]);
      expect(r.items[1].target, 50);
      r.auto = false;
      s.addWorkout(w('hard'), routine: r, own: [r.items[0]]);
      expect(r.items[0].target, e.dose.lo + 2);
      s.addWorkout(w('pain', 60), routine: r, own: [r.items[0]]);
      expect(s.planner.stopped(e), isNotNull);
      expect(s.weekProgramDone, 3);
    });

    test('готовый черновик не получает замечаний', () {
      final s = fresh();
      final bad = <String>[];
      for (final g in goals) {
        for (final m in [5, 10, 20, 30]) {
          for (final seed in [0, 1, 2]) {
            final r = Routine('t', g.name, s.planner.build(g, m, seed: seed).map(routineItem).toList());
            bad.addAll(routineHints(s.planner, r).map((h) => '${g.id} $m $seed: ${h.text}'));
          }
        }
      }
      expect(bad, isEmpty);
    });

    test('неделя: недостающее собирается и закрывает пробелы', () {
      final s = fresh();
      expect(weekLoad(s.planner, s.routines).every((g) => g.days == 0), isTrue);
      expect(freeDays(const []).length, 2);
      final r = s.addRoutine('Всё тело', fillWeek(s.planner, weekLoad(s.planner, s.routines)));
      r.days = freeDays(const []);
      final low = weekLoad(s.planner, s.routines).where((g) => g.days < 2).toList();
      expect(low.length, lessThanOrEqualTo(2), reason: low.map((g) => g.name).join(', '));
      final free = freeDays(s.routines);
      expect(free.intersection(r.days), isEmpty);
      if (low.isNotEmpty) {
        s.addRoutine('Ещё', fillWeek(s.planner, low)).days = free;
        expect(weekLoad(s.planner, s.routines).where((g) => g.days < 2), isEmpty);
      }
    });

    test('напоминания: только с днём и временем, сделанное сегодня молчит', () {
      final s = fresh();
      final r = s.addRoutine('Утро', s.planner.build(goals[1], 10).map(routineItem).toList())..time = 7 * 60 + 5;
      expect(s.reminders, isEmpty);
      r.days = {DateTime.now().weekday};
      expect(s.reminders.single['t'], 425);
      expect(clock(425), '07:05');
      expect(s.reminders.single.containsKey('done'), isFalse);
      expect(Routine.fromJson(jsonDecode(jsonEncode(r.toJson()))).time, 425);
    });

    test('перерывы и повторная проверка попадают в расписание и в копию', () {
      final s = fresh();
      s.breaks
        ..on = true
        ..every = 60
        ..from = 9 * 60
        ..to = 12 * 60;
      expect(s.reminders.map((e) => e['t']), [600, 660, 720]);
      expect(s.reminders.every((e) => e['id'] == '@desk' && e['x'] == 60 && !e.containsKey('q')), isTrue);
      s.workouts.add(Workout(DateTime.now(), 'Прогулка', 'walk', 600, 10, []));
      expect(s.reminders.first['q'], greaterThan(DateTime.now().millisecondsSinceEpoch));
      s.breaks.days.clear();
      expect(s.reminders, isEmpty);
      s
        ..breaks.on = false
        ..retest = true;
      expect(s.reminders, isEmpty);
      final day = DateTime.now().subtract(const Duration(days: 3));
      s.tests.add(TestResult(c.tests.values.firstWhere((t) => t.quick).id, day, 1, 1, false));
      final due = DateTime(day.year, day.month, day.day + 28);
      final slot = s.reminders.single;
      expect(slot['id'], '@test');
      expect(slot, containsPair('from', '${due.year}-${due.month}-${due.day}'));
      expect(slot['t'], defaultRetestTime);
      expect(slot['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(slot.containsKey('on'), isFalse);
      s.breaks
        ..on = true
        ..every = 90
        ..days = {6};
      final copy = Store(c)..importJson(jsonEncode(s.toJson()));
      expect((copy.breaks.on, copy.breaks.every, copy.retest), (true, 90, true));
      expect(copy.breaks.days, {6});
      expect((Store(c)..importJson(jsonEncode((s.toJson()..remove('breaks'))))).breaks.every, 45);
    });

    test('подсказки чинят то, о чём говорят', () {
      final s = fresh();
      final str = c.exercises.values.where((e) => e.type == 'str' && s.planner.allowed(e)).take(12);
      final r = s.addRoutine('Б', [for (final e in str) routineItem(s.planner.item(e, '', sets: 1))]);
      for (final i in r.items) {
        i.rest = 120;
      }
      for (var k = 0; k < 4; k++) {
        for (final h in routineHints(s.planner, r)) {
          h.fix?.call();
        }
      }
      expect(routineHints(s.planner, r).where((h) => h.fix != null), isEmpty);
    });

    test('контраст текста во всех палитрах не ниже 4,5', () {
      for (final p in [
        ...palettes,
        for (final h in [0, 60, 120, 200, 300]) Pal.wallpaper(HSLColor.fromAHSL(1, h * 1.0, .6, .45).toColor()),
      ]) {
        for (final black in [false, true]) {
          Stage.apply(p, black: black);
          for (final b in Brightness.values) {
            final s = buildTheme(b).colorScheme;
            for (final (n, x, y) in [
              ('surface', s.onSurface, s.surface),
              ('variant', s.onSurfaceVariant, s.surface),
              ('variantHigh', s.onSurfaceVariant, s.surfaceContainerLowest),
              ('primary', s.onPrimary, s.primary),
              ('primaryOnCard', s.primary, s.surfaceContainerLowest),
              ('primaryC', s.onPrimaryContainer, s.primaryContainer),
              ('variantOnPrimaryC', s.onSurfaceVariant, s.primaryContainer),
              ('secondaryC', s.onSecondaryContainer, s.secondaryContainer),
              ('secondaryOnCard', s.secondary, s.surfaceContainerLowest),
              ('stage', Stage.cream, Stage.bg),
              ('stageSoft', Stage.soft, Stage.bg),
              ('stageSoftPanel', Stage.soft, Stage.panelHi),
            ]) {
              expect(contrast(x, y), greaterThanOrEqualTo(4.5), reason: '${p.id} $b black=$black $n');
            }
            expect(contrast(Stage.muscle, Stage.bg), greaterThanOrEqualTo(3), reason: p.id);
          }
        }
      }
      Stage.apply(palettes.first);
    });
  });

  void size(WidgetTester t, double w, double h, double text) {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  final shots = Platform.environment['OPORA_SHOTS'];
  final boundary = GlobalKey();
  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final b = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await b.toImage(pixelRatio: 1.4)).toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester t, Widget w) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(RepaintBoundary(key: boundary, child: _Host(w)));
    await settle(t);
  }

  for (final (w, h, k) in [(360.0, 740.0, 1.0), (360.0, 740.0, 1.4), (386.0, 835.0, 1.25), (1280.0, 800.0, 1.0)]) {
    testWidgets('редактор и выбор: ${w.toInt()} × $k', (t) async {
      size(t, w, h, k);
      final s = fresh();
      s
        ..palette = k == 1.25 ? 'graphite' : 'petrol'
        ..theme = k == 1.4 ? 'dark' : 'light';
      final tag = '${w.toInt()}_$k';
      await open(t, const CreateRoutineScreen());
      await shot(t, 'create_$tag');
      await t.drag(find.byType(CustomScrollView), const Offset(0, -420));
      await settle(t);
      await shot(t, 'create2_$tag');
      await t.tap(find.text('Создать'));
      await settle(t);
      final r = s.routines.single;
      expect(find.byType(RoutineScreen), findsOneWidget);
      await shot(t, 'edit_$tag');
      await t.drag(find.byType(Scrollable).first, const Offset(0, -460));
      await settle(t);
      await t.tap(find.byIcon(Icons.expand_more).hitTestable().first);
      await settle(t);
      await shot(t, 'edit2_$tag');
      final before = r.items.map((i) => i.sets).toList();
      await t.tap(find.bySemanticsLabel('Подходы: больше').hitTestable().first);
      await settle(t);
      expect(r.items.map((i) => i.sets).toList(), isNot(before));
      final n = r.items.length;
      await t.tap(find.byTooltip('Добавить упражнения').last);
      await settle(t);
      await t.tap(find.byIcon(Icons.add_circle_outline).hitTestable().first);
      await settle(t);
      await shot(t, 'pick_$tag');
      await t.tap(find.text('Добавить 1'));
      await settle(t);
      expect(r.items.length, n + 1);
      await t.tap(find.text('Начать'));
      await settle(t);
      expect(find.byType(Player), findsOneWidget);
      await shot(t, 'play_$tag');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('настройки, сегодня, лист: ${w.toInt()} × $k', (t) async {
      size(t, w, h, k);
      final s = fresh()
        ..palette = k == 1.25 ? 'indigo' : 'petrol'
        ..wall = const Color(0xFF8A5A2B)
        ..theme = k == 1.4 ? 'dark' : 'light';
      final tag = '${w.toInt()}_$k';
      final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList());
      r.days = {DateTime.now().weekday};
      await open(t, const SettingsScreen());
      await shot(t, 'set_$tag');
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
      await settle(t);
      await shot(t, 'today_$tag');
      await t.scrollUntilVisible(
        find.text('Осанка и шея'),
        200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
      );
      await settle(t);
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -260));
      await settle(t);
      await shot(t, 'today2_$tag');
      await open(t, ExerciseScreen(r.items.first.ex));
      await t.tap(find.text('Добавить'));
      await settle(t);
      await shot(t, 'sheet_$tag');
      expect(find.text('Новый комплекс'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final (w, h, k) in [(360.0, 740.0, 1.0), (360.0, 740.0, 1.4), (386.0, 835.0, 1.25), (1280.0, 800.0, 1.0)]) {
    testWidgets('неделя и напоминание: ${w.toInt()} × $k', (t) async {
      size(t, w, h, k);
      const ch = MethodChannel('opora/host');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async => c.method == 'askNotify' ? true : null);
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
      final s = fresh()
        ..palette = k == 1.25 ? 'graphite' : 'petrol'
        ..theme = k == 1.4 ? 'dark' : 'light';
      final tag = '${w.toInt()}_$k';
      final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList())..days = {1, 4};
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);

      await open(
        t,
        const Scaffold(
          body: SingleChildScrollView(padding: EdgeInsets.all(16), child: WeekCard()),
        ),
      );
      await shot(t, 'wcard_$tag');
      await open(t, const WeekScreen());
      await shot(t, 'week_$tag');
      await t.scrollUntilVisible(find.text('Отдых').first, 150, scrollable: down.first);
      await settle(t);
      await t.tap(find.text('Отдых').hitTestable().first);
      await settle(t);
      await shot(t, 'wday_$tag');
      await t.tap(find.byType(CheckboxListTile));
      await settle(t);
      expect(r.days.length, 3);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.scrollUntilVisible(find.textContaining('ACSM'), 250, scrollable: down.first);
      await settle(t);
      await shot(t, 'week2_$tag');
      await t.tap(find.text('Собрать недостающее'));
      await settle(t);
      expect(s.routines.length, 2);
      expect(s.routines.last.days.length, 2);
      expect(find.byType(RoutineScreen), findsOneWidget);

      await open(t, RoutineScreen(r));
      await t.scrollUntilVisible(find.text('Напоминать'), 120, scrollable: down.first);
      await settle(t);
      await t.ensureVisible(find.text('Напоминать'));
      await settle(t);
      await t.tap(find.text('Напоминать'));
      await settle(t);
      await shot(t, 'time_$tag');
      await t.tap(find.text('Готово'));
      await settle(t);
      expect(r.time, 19 * 60);
      expect(find.text('Напомним в 19:00'), findsOneWidget);
      await shot(t, 'remind_$tag');
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('без рук: таймер сам ведёт стороны, отдых и подходы, голос называет каждый шаг', (t) async {
    size(t, 360, 740, 1.4);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Player.now = () => t.binding.clock.now();
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('opora/host'), (c) async {
      if (c.method == 'say') expect((c.arguments as List)[1], 'ru-RU');
      if (c.method == 'say' || c.method == 'beep') {
        calls.add('${c.method} ${c.method == 'say' ? (c.arguments as List)[0] : c.arguments}');
      }
      return c.method == 'voice' ? true : null;
    });
    try {
      final s = fresh()..voice = true;
      final e = c.exercises.values.firstWhere((e) => e.dose.sec && e.dose.two && s.planner.allowed(e));
      final r = s.addRoutine('Бок', [RoutineItem(e.id, 2, 30, 10)]);
      final it = s.planner.plan(r).single;
      await open(t, RoutineScreen(r));
      await t.tap(find.text('Начать'));
      await settle(t);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      await shot(t, 'voice_idle');
      await t.tap(find.text('Таймер'));
      await settle(t, 2);
      await shot(t, 'voice_lead');
      for (var i = 0; i < 1200 && find.text('Как прошло?').evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 200));
        if (i == 60) await shot(t, 'voice_work');
      }
      expect(find.text('Как прошло?'), findsOneWidget);
      final say = [
        for (final x in calls)
          if (x.startsWith('say ')) x.substring(4),
      ];
      final half = it.target >= 30 ? ['Половина'] : <String>[];
      expect(say, [
        '${e.name}. 2 подхода, ${plural(it.target, 'секунда', 'секунды', 'секунд')} на каждую сторону',
        'Левая сторона. Приготовьтесь',
        ...half,
        'Правая сторона. Приготовьтесь',
        ...half,
        'Отдых, ${plural(it.rest, 'секунда', 'секунды', 'секунд')}',
        'Подход 2. Левая сторона. Приготовьтесь',
        ...half,
        'Правая сторона. Приготовьтесь',
        ...half,
        'Упражнение сделано',
      ]);
      // Девять отрезков: четыре отсчёта, четыре удержания и отдых. В каждом три коротких и длинный.
      expect(calls.where((x) => x == 'beep true').length, 9);
      expect(calls.where((x) => x == 'beep false').length, 27);
      // «Сбросить» выключает автопереход: после отдыха таймер сам не стартует.
      s.beeps = false;
      calls.clear();
      await open(t, RoutineScreen(r));
      await t.tap(find.text('Начать'));
      await settle(t);
      await t.tap(find.text('Таймер'));
      await settle(t, 2);
      await t.tap(find.text('Сбросить'));
      await settle(t);
      await t.tap(find.text('Готово'));
      await settle(t);
      await t.tap(find.text('Готово'));
      await settle(t);
      await t.tap(find.text('Продолжить'));
      await settle(t);
      expect(find.text('Таймер'), findsOneWidget);
      expect(calls.where((x) => x.startsWith('beep')), isEmpty);
      await t.pumpWidget(const SizedBox());
    } finally {
      Player.now = DateTime.now;
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (w, h, k) in [(360.0, 740.0, 1.0), (360.0, 740.0, 1.4), (1280.0, 800.0, 1.0)]) {
    testWidgets('напоминания и настройки тренировки: ${w.toInt()} × $k', (t) async {
      size(t, w, h, k);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('opora/host'),
        (c) async => c.method == 'askNotify' || c.method == 'voice' ? true : null,
      );
      try {
        final s = fresh()..theme = k == 1.4 ? 'dark' : 'light';
        final tag = '${w.toInt()}_$k';
        final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList());
        r
          ..days = {1, 3, 5}
          ..time = 19 * 60;
        await open(t, const RemindersScreen());
        await shot(t, 'rem0_$tag');
        await t.tap(find.text('Перерывы от сидения'));
        await settle(t);
        expect(s.breaks.on, isTrue);
        expect(find.textContaining('первое в 09:45'), findsOneWidget);
        await shot(t, 'rem1_$tag');
        await t.tap(find.text('1 час'));
        await settle(t);
        expect(s.reminders.where((e) => e['id'] == '@desk').length, 9);
        await t.drag(find.byType(Scrollable).first, const Offset(0, -520));
        await settle(t);
        await shot(t, 'rem2_$tag');
        await t.dragUntilVisible(
          find.text('Напомнить о повторной проверке'),
          find.byType(Scrollable).first,
          const Offset(0, -200),
        );
        await settle(t);
        await t.tap(find.text('Напомнить о повторной проверке'));
        await settle(t);
        expect(s.retest, isTrue);
        await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
        await settle(t);
        await shot(t, 'rem3_$tag');
        expect(find.text('Осанка и шея'), findsOneWidget);
        await open(t, const SettingsScreen());
        await t.dragUntilVisible(find.text('Без рук'), find.byType(Scrollable).first, const Offset(0, -200));
        await settle(t);
        await t.ensureVisible(find.text('Голосовые подсказки'));
        await settle(t);
        await t.tap(find.text('Голосовые подсказки'));
        await settle(t);
        expect(s.voice, isTrue);
        await t.dragUntilVisible(
          find.textContaining('Перерыв каждые 60 мин'),
          find.byType(Scrollable).first,
          const Offset(0, -120),
        );
        await settle(t);
        await shot(t, 'set_train_$tag');
        expect(find.textContaining('Перерыв каждые 60 мин'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('фильтры убирают клавиатуру поиска', (t) async {
    size(t, 386, 835, 1.25);
    fresh();
    await open(t, const Scaffold(body: CatalogScreen()));
    await t.tap(find.byType(EditableText).first);
    await settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.byIcon(Icons.tune).first);
    await settle(t);
    expect(t.testTextInput.isVisible, isFalse);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(t.testTextInput.isVisible, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('чистый пропуск упражнения в тренировке не просит подтверждения', (t) async {
    size(t, 386, 835, 1.25);
    final s = fresh();
    final ex = c.exercises.values
        .where(
          (e) =>
              e.type == 'str' &&
              !e.dose.sec &&
              !e.dose.two &&
              e.dose.hi >= 12 &&
              e.dose.lo <= 10 &&
              s.planner.allowed(e),
        )
        .take(2)
        .toList();
    expect(ex.length, 2);
    final r = s.addRoutine('Мини', [
      RoutineItem(ex[0].id, 2, 10, 0),
      RoutineItem(ex[1].id, 2, 10, 0),
    ]);
    await open(t, RoutineScreen(r));
    await t.tap(find.text('Начать'));
    await settle(t);
    expect(find.text('1 из 2'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Пропустить упражнение?'), findsNothing);
    expect(find.text('2 из 2'), findsOneWidget);
    expect(s.workouts, isEmpty);
  });

  testWidgets('пропуск частично выполненного упражнения просит подтверждения', (t) async {
    size(t, 386, 835, 1.25);
    final s = fresh();
    final ex = c.exercises.values
        .where(
          (e) =>
              e.type == 'str' &&
              !e.dose.sec &&
              !e.dose.two &&
              e.dose.hi >= 12 &&
              e.dose.lo <= 10 &&
              s.planner.allowed(e),
        )
        .take(2)
        .toList();
    expect(ex.length, 2);
    final r = s.addRoutine('Мини', [
      RoutineItem(ex[0].id, 1, 10, 0),
      RoutineItem(ex[1].id, 2, 10, 30),
    ]);
    await open(t, RoutineScreen(r));
    await t.tap(find.text('Начать'));
    await settle(t);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await t.tap(find.text('Легко'));
    await settle(t);
    expect(find.text('2 из 2'), findsOneWidget);
    expect(s.workouts, isEmpty);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    expect(find.text('Продолжить'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Пропустить упражнение?'), findsOneWidget);
    expect(find.text('Упражнение не попадёт в запись. Уже выполненные упражнения останутся.'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(find.text('Пропустить упражнение?'), findsNothing);
    expect(find.text('Продолжить'), findsOneWidget);
    expect(find.text('2 из 2'), findsOneWidget);
    expect(s.workouts, isEmpty);
    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Пропустить'));
    await settle(t, 12);
    expect(find.text('Пропустить упражнение?'), findsNothing);
    expect(find.text('Тренировка записана'), findsOneWidget);
    expect(s.workouts.length, 1);
    expect(s.workouts.single.items.single.id, ex[0].id);
  });

  testWidgets('выход с запущенным таймером первого упражнения просит подтверждения', (t) async {
    size(t, 386, 835, 1.25);
    final s = fresh();
    final e = c.exercises.values.firstWhere(
      (e) => e.type == 'str' && e.dose.sec && !e.dose.two && s.planner.allowed(e),
    );
    final r = s.addRoutine('Мини', [RoutineItem(e.id, 1, e.dose.hi, 0)]);
    await open(t, RoutineScreen(r));
    await t.tap(find.text('Начать'));
    await settle(t);
    await t.tap(find.text('Таймер'));
    await settle(t, 2);
    expect(find.text('Сбросить'), findsOneWidget);
    expect(find.text('Готово'), findsOneWidget);
    await t.tap(find.byTooltip('Закончить'));
    await settle(t);
    expect(find.text('Закончить сейчас?'), findsOneWidget);
    expect(find.text('Ни одно упражнение не завершено, запись не сохранится.'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Отмена'));
    await settle(t);
    expect(find.text('Закончить сейчас?'), findsNothing);
    expect(find.text('Сбросить'), findsOneWidget);
    expect(find.text('1 из 1'), findsOneWidget);
    expect(s.workouts, isEmpty);
    await t.tap(find.byTooltip('Закончить'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Закончить'));
    await settle(t);
    expect(find.text('Закончить сейчас?'), findsNothing);
    expect(find.text('Таймер'), findsNothing);
    expect(find.text('Начать'), findsOneWidget);
    expect(s.workouts, isEmpty);
  });

  testWidgets('чистый выход после пропуска упражнения не просит подтверждения', (t) async {
    size(t, 386, 835, 1.25);
    final s = fresh();
    final ex = c.exercises.values
        .where(
          (e) =>
              e.type == 'str' &&
              !e.dose.sec &&
              !e.dose.two &&
              e.dose.hi >= 12 &&
              e.dose.lo <= 10 &&
              s.planner.allowed(e),
        )
        .take(2)
        .toList();
    expect(ex.length, 2);
    final r = s.addRoutine('Мини', [
      RoutineItem(ex[0].id, 2, 10, 0),
      RoutineItem(ex[1].id, 2, 10, 0),
    ]);
    await open(t, RoutineScreen(r));
    await t.tap(find.text('Начать'));
    await settle(t);
    await t.tap(find.widgetWithText(TextButton, 'Пропустить'));
    await settle(t);
    expect(find.text('Пропустить упражнение?'), findsNothing);
    expect(find.text('2 из 2'), findsOneWidget);
    expect(s.workouts, isEmpty);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Закончить сейчас?'), findsNothing);
    expect(find.text('Начать'), findsOneWidget);
    expect(s.workouts, isEmpty);
  });

  testWidgets('комплекс проходится до конца, пустой черновик исчезает', (t) async {
    size(t, 386, 835, 1.25);
    final s = fresh()..palette = 'forest';
    final e = c.exercises.values.firstWhere(
      (e) =>
          e.type == 'str' && !e.dose.sec && !e.dose.two && e.dose.hi >= 12 && e.dose.lo <= 10 && s.planner.allowed(e),
    );
    final r = s.addRoutine('Мини', [RoutineItem(e.id, 2, 10, 30), RoutineItem(e.id, 2, 10, 0)]);
    await open(t, RoutineScreen(r));
    await t.tap(find.text('Начать'));
    await settle(t);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await shot(t, 'rest');
    await t.tap(find.text('Продолжить'));
    await settle(t);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await shot(t, 'rate');
    await t.tap(find.text('Легко'));
    await settle(t);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await t.tap(find.text('Тяжело'));
    await settle(t, 12);
    expect(find.text('Тренировка записана'), findsOneWidget);
    await shot(t, 'done');
    expect(s.workouts.single.kind, 'own');
    expect(r.items.map((i) => i.target), [12, 8]);
    await t.dragUntilVisible(find.text('Готово'), find.byType(Scrollable).first, const Offset(0, -200));
    await settle(t);
    await t.tap(find.text('Готово'));
    await settle(t);
    final empty = s.addRoutine('Пусто', []);
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => RoutineScreen(empty)));
    await settle(t);
    await shot(t, 'empty');
    await t.binding.handlePopRoute();
    await settle(t);
    expect(s.routines, [r]);
  });

  testWidgets('палитры на экране дня', (t) async {
    size(t, 386, 835, 1.25);
    for (final (p, dark, black) in [
      for (final p in palettes) (p.id, false, false),
      ('graphite', true, false),
      ('indigo', true, true),
      ('clay', true, false),
      ('wall', false, false),
    ]) {
      final s = fresh()
        ..palette = p
        ..black = black
        ..wall = const Color(0xFF8A5A2B)
        ..theme = dark ? 'dark' : 'light';
      s.addRoutine('Утренний', s.planner.build(goals[1], 10).map(routineItem).toList());
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
      await settle(t);
      await shot(t, 'pal_${p}_${dark ? 'd' : 'l'}${black ? 'b' : ''}');
    }
  }, skip: shots == null);
}

class _Host extends StatelessWidget {
  final Widget home;
  const _Host(this.home);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (_, _) {
      Stage.apply(palOf(Store.I.palette, Store.I.wall), black: Store.I.black);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: Store.I.theme == 'dark' ? ThemeMode.dark : ThemeMode.light,
        home: home,
      );
    },
  );
}
