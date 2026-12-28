import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/health.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/pain.dart';
import 'package:opora/logic/planner.dart';
import 'package:opora/logic/routines.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/exercise.dart';
import 'package:opora/screens/knowledge.dart';
import 'package:opora/screens/pain.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/reminders.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/screens/runner.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/screens/test_run.dart';
import 'package:opora/screens/today.dart';
import 'package:opora/screens/week.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

final cyr = RegExp('[А-Яа-яЁё]');

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  late Content ru, eng;
  setUpAll(() async {
    final src = File('assets/data/content.json').readAsStringSync();
    ru = Content.I = Content.parse(src);
    final j = jsonDecode(src) as Map<String, dynamic>;
    Content.overlay(j, jsonDecode(File('assets/data/content_en.json').readAsStringSync()));
    eng = Content.parse(jsonEncode(j));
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    Content.I = ru;
    Store.onWorkout = null;
  });

  Store fresh([Content? c]) => Store.I = Store(c ?? ru)
    ..saveFailed = false
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
    ..onboarded = true;

  group('дневник боли', () {
    final now = DateTime(2026, 12, 25, 12);
    PainNote n(int ago, int level, [String z = 'knee']) => PainNote(now.subtract(Duration(days: ago)), z, level);
    ZonePain knee(List<PainNote> l) => painNow(l, now)['knee']!;

    test('пороги 0–2, 3–5, от 6 и срок действия отметки', () {
      expect(knee([n(0, 0)]).state, PainState.none);
      expect(knee([n(0, 2)]).state, PainState.mild);
      expect(knee([n(0, 3)]).state, PainState.reduce);
      expect(knee([n(0, 5)]).state, PainState.reduce);
      expect(knee([n(0, 6)]).state, PainState.stop);
      expect(knee([n(2, 4)]).state, PainState.reduce);
      expect(knee([n(3, 4)]).state, PainState.none);
      expect(knee([n(3, 4)]).active, isFalse);
      expect(knee([n(6, 7)]).state, PainState.stop);
      expect(knee([n(7, 7)]).state, PainState.none);
      expect(painNow([n(0, 6, 'back')], now).keys, ['back']);
    });

    test('рост от недели к неделе убирает нагрузку, ровная боль нет', () {
      final p = knee([n(9, 3), n(8, 3), n(1, 4), n(0, 4)]);
      expect(p.rising, isTrue);
      expect(p.state, PainState.stop);
      expect(p.days, 4);
      expect(knee([n(9, 4), n(0, 4)]).rising, isFalse);
      expect(knee([n(9, 4), n(0, 4)]).state, PainState.reduce);
      expect(knee([n(9, 1), n(0, 2)]).rising, isFalse);
      expect(knee([n(13, 3), n(0, 3)]).days, 2);
      expect(knee([n(14, 3), n(0, 3)]).days, 1);
    });

    test('вопрос о боли задаётся, пока нет свежей отметки', () {
      expect(painAsk([n(2, 4)], now), ['knee']);
      expect(painAsk([n(2, 4), n(0, 1)], now), isEmpty);
      expect(painAsk([n(20, 5)], now), isEmpty);
      expect(painAsk([n(2, 2)], now), isEmpty);
    });

    test('тексты есть для каждого состояния', () {
      for (final l in [
        [n(0, 0)],
        [n(0, 2)],
        [n(0, 4)],
        [n(0, 8)],
        [n(9, 3), n(0, 4)],
        [n(5, 4)],
      ]) {
        expect(painText(knee(l)), isNotEmpty);
      }
      expect(painText(knee([n(9, 3), n(0, 4)])), contains('растёт'));
      expect(painText(knee([n(5, 4)])), contains('устарела'));
    });

    test('план: от 6 упражнения зоны уходят, при 3–5 доза меньше, одна отметка в день', () {
      final s = fresh();
      List<PlanItem> all() => [
        for (var w = 1; w <= 12; w += 3)
          for (var i = 0; i < 3; i++) ...s.planner.session(w, i),
      ];
      final base = all().where((i) => i.ex.caut.contains('knee')).toList();
      expect(base, isNotEmpty);
      expect(base.any((i) => i.eased != null), isFalse);

      s.setPain('knee', 7);
      expect(all().where((i) => i.ex.caut.contains('knee')), isEmpty);
      expect(s.planner.runSet('prerun', 10).where((i) => i.ex.caut.contains('knee')), isEmpty);
      expect(s.planner.fits(ru.exercises[base.first.ex.id]!), isFalse);

      s.setPain('knee', 4);
      expect(s.pains.length, 1);
      final eased = all().where((i) => i.ex.caut.contains('knee')).toList();
      expect(eased, isNotEmpty);
      for (final i in eased) {
        expect(i.eased, 'knee');
        expect(i.target, lessThanOrEqualTo(i.ex.dose.lo));
        expect(i.sets, greaterThanOrEqualTo(1));
      }
      expect(eased.fold<int>(0, (a, i) => a + i.sets), lessThan(base.fold<int>(0, (a, i) => a + i.sets)));

      s.setPain('knee', 1);
      expect(all().any((i) => i.eased != null), isFalse);

      final copy = Store(ru)..importJson(jsonEncode(s.toJson()));
      expect(copy.pains.single.level, 1);
      expect(copy.pains.single.zone, 'knee');
    });
  });

  group('бегуну', () {
    test('наборы до и после пробежки: упражнения есть в базе, до бега без растяжек, время соблюдается', () {
      final s = fresh();
      for (final k in runSets.keys) {
        for (final id in runSets[k]!) {
          expect(ru.exercises, contains(id), reason: '$k: $id');
        }
        for (final m in [5, 10]) {
          final l = s.planner.runSet(k, m);
          expect(l, isNotEmpty);
          expect(secondsOf(l), lessThanOrEqualTo(m * 60 + 45), reason: '$k $m');
          expect(l.map((i) => i.ex.id), everyElement(isIn(runSets[k]!)));
          expect(s.planner.quick(k, m, 3).map((i) => i.ex.id), l.map((i) => i.ex.id));
        }
        expect(s.planner.runSet(k, 10).length, greaterThanOrEqualTo(s.planner.runSet(k, 5).length));
      }
      expect(runSets['prerun']!.where((id) => id.contains('stretch')), isEmpty);
      expect(ru.articles.map((a) => a.id), containsAll(['runner', 'painscale']));
    });
  });

  test('история упражнения: от старых к новым и только это упражнение', () {
    final s = fresh();
    final d = DateTime(2026, 12, 1, 10);
    Workout w(int day, int target, [String id = 'squat']) =>
        Workout(d.add(Duration(days: day)), 'Тест', 'program', 600, 50, [DoneExercise(id, 2, target, 'ok')]);
    s
      ..addWorkout(w(5, 12))
      ..addWorkout(w(1, 8))
      ..addWorkout(w(3, 10))
      ..addWorkout(w(4, 20, 'bridge'));
    expect(s.historyOf('squat').map((x) => x.$2.target), [8, 10, 12]);
    expect(s.historyOf('squat').map((x) => x.$1.day), [2, 4, 6]);
    expect(s.historyOf('bridge').single.$2.target, 20);
    expect(s.historyOf('nordic'), isEmpty);
  });

  group('Health Connect и виджет', () {
    test('запись тренировки: активные калории, тип, время', () {
      final d = DateTime(2026, 12, 25, 18);
      final r = healthRecord(Workout(d, 'Тренировка дня', 'program', 1200, 100, []), 75);
      expect(r['id'], 'w${d.millisecondsSinceEpoch}');
      expect(r['type'], 'gym');
      expect(r['manual'], isFalse);
      expect(r['end'], d.millisecondsSinceEpoch);
      expect(r['end'] - r['start'], 1200 * 1000);
      expect(r['kcal'], closeTo(75, 1e-9));
      expect(r['title'], 'Тренировка дня');

      for (final k in walkKinds.keys) {
        final x = healthRecord(Workout(d, k, 'walk', 1800, walkKinds[k]! * 70 / 2, []), 70);
        expect(x['type'], k.toLowerCase().contains('бег') ? 'run' : 'walk', reason: k);
        expect(x['manual'], isTrue);
        expect(x['kcal'], closeTo((walkKinds[k]! - 1) * 35, 1e-9), reason: k);
      }
      expect(walkKinds.keys.where((k) => k.toLowerCase().contains('бег')).length, 2);

      final short = healthRecord(Workout(d, 'Тест', 'single', 10, 0.2, []), 75);
      expect(short['end'] - short['start'], 60 * 1000);
      expect(short['kcal'], 0);

      setLang('en');
      expect(healthRecord(Workout(d, 'Тренировка дня', 'program', 1200, 100, []), 75)['title'], 'Workout of the day');
      expect(healthRecord(Workout(d, 'Бег, 9–10 км/ч', 'walk', 1200, 100, []), 75)['type'], 'run');
    });

    test('добавление и удаление тренировки сообщаются наружу', () {
      final s = fresh();
      final log = <String>[];
      Store.onWorkout = (w, added) => log.add('${added ? '+' : '-'}${healthId(w)}');
      final w = Workout(DateTime(2026, 12, 25, 9), 'Тест', 'program', 600, 40, []);
      s.addWorkout(w);
      s.deleteWorkout(w);
      expect(log, ['+${healthId(w)}', '-${healthId(w)}']);
    });

    test('полное удаление убирает записи Health Connect и напоминания', () {
      final s = fresh()
        ..health = true
        ..breaks.on = true
        ..retest = true;
      final log = <String>[];
      Store.onWorkout = (w, added) => log.add('${added ? '+' : '-'}${healthId(w)}');
      final w = Workout(DateTime(2026, 12, 25, 9), 'Тест', 'program', 600, 40, []);
      s.addWorkout(w);
      log.clear();
      s.reset();
      expect(log, ['-${healthId(w)}']);
      expect(s.health, isFalse);
      expect(s.workouts, isEmpty);
      expect(s.reminders, isEmpty);
    });

    test('полное удаление не трогает Health Connect, если запись выключена', () {
      final s = fresh();
      final log = <String>[];
      Store.onWorkout = (w, added) => log.add('${added ? '+' : '-'}${healthId(w)}');
      final w = Workout(DateTime(2026, 12, 25, 9), 'Тест', 'program', 600, 40, []);
      s.addWorkout(w);
      s.reset();
      expect(log.where((e) => e.startsWith('-')), isEmpty);
      expect(s.health, isFalse);
      expect(s.workouts, isEmpty);
    });

    test('виджет: приглашение, план дня, сделано', () {
      final a = Store(ru);
      expect(a.homeWidget['text'], 'Откройте, чтобы начать');
      expect(a.homeWidget['sub'], '');

      final s = fresh();
      final t = DateTime.now();
      var h = s.homeWidget;
      expect(h['day'], '${t.year}-${t.month}-${t.day}');
      expect(h['title'], 'Тренировка дня');
      expect(h['text'], matches(r'^\d+ мин, \d+ упражнени[еяй]$'));
      expect(h['sub']!.split(', ').length, 3);
      expect(h['rest'], 'Перерыв 3 мин');
      expect(h.keys, containsAll(['staleTitle', 'stale']));

      s.addWorkout(Workout(t, 'Тренировка дня', 'program', 900, 60, []));
      h = s.homeWidget;
      expect(h['title'], 'Сегодня сделано');
      expect(h['sub'], '');

      setLang('en');
      for (final x in [Store(ru), fresh(), s]) {
        final m = Map.of(x.homeWidget)
          ..remove('sub')
          ..remove('days');
        expect(m.values.cast<String>().where(cyr.hasMatch), isEmpty, reason: '$m');
      }
      expect(fresh().homeWidget['text'], matches(r'^\d+ min, \d+ exercises?$'));
    });
  });

  group('английский', () {
    test('база: те же записи и столько же шагов, кириллицы нет', () {
      expect(eng.exercises.keys, ru.exercises.keys);
      expect(eng.tests.keys, ru.tests.keys);
      expect(eng.muscles.keys, ru.muscles.keys);
      for (final e in ru.exercises.values) {
        final x = eng.exercises[e.id]!;
        expect(x.steps.length, e.steps.length, reason: e.id);
        expect(x.errors.length, e.errors.length, reason: e.id);
        expect(x.primary, e.primary);
        expect(x.caut, e.caut);
        expect(cyr.hasMatch('${x.name} ${x.steps} ${x.errors} ${x.note}'), isFalse, reason: e.id);
      }
      for (final t in ru.tests.values) {
        final x = eng.tests[t.id]!;
        expect(x.steps.length, t.steps.length, reason: t.id);
        expect(cyr.hasMatch('${x.name} ${x.steps}'), isFalse, reason: t.id);
      }
      for (final m in ru.muscles.values) {
        expect(eng.muscles[m.id]!.region, m.region);
        expect(cyr.hasMatch(eng.muscles[m.id]!.name), isFalse, reason: m.id);
      }
      expect(eng.articles.map((a) => a.id), ru.articles.map((a) => a.id));
      expect(eng.articles.where((a) => cyr.hasMatch('${a.title} ${a.sub}')), isEmpty);
      expect(eng.refs.length, ru.refs.length);
    });

    test('числа, даты и составные строки', () {
      setLang('en');
      expect(plural(1, 'подход', 'подхода', 'подходов'), '1 set');
      expect(plural(3, 'подход', 'подхода', 'подходов'), '3 sets');
      expect(plural(1, 'упражнение', 'упражнения', 'упражнений'), '1 exercise');
      expect(ruDate(DateTime(DateTime.now().year, 12, 25)), 'Dec 25');
      expect(tr('Тренировка дня'), 'Workout of the day');
      expect(tr('Squat'), 'Squat');
      expect(speechTag, 'en-US');
      setLang('ru');
      expect(tr('Тренировка дня'), 'Тренировка дня');
      expect(plural(3, 'подход', 'подхода', 'подходов'), '3 подхода');
      expect(speechTag, 'ru-RU');
    });

    test('отчёт, напоминания и тексты боли на английском', () {
      setLang('en');
      Content.I = eng;
      final s = fresh(eng);
      final now = DateTime.now();
      s
        ..addTest(TestResult('t_dnf', now, 25, null, false))
        ..addTest(TestResult(eng.tests.keys.elementAt(5), now, 3, 2, true))
        ..addWorkout(Workout(now, 'Тренировка дня', 'program', 900, 80, [DoneExercise('chin_tuck', 2, 8, 'ok')]))
        ..setPain('knee', 4)
        ..setPain('back', 7, now.subtract(const Duration(days: 2)));
      final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList())
        ..days = {1, 2, 3, 4, 5, 6, 7}
        ..time = 19 * 60;
      expect(r.name, isNot(matches(cyr)));
      untranslated.clear();
      final texts = <String>[
        s.report(),
        jsonEncode(s.reminders),
        for (final p in s.pain.values) tr(painText(p)),
        for (var l = 0; l <= 10; l++) tr(painLevelText(l)),
        for (final g in goals) '${tr(g.name)} ${tr(g.about)}',
        for (final n in cautionNames.values) tr(n),
        for (final n in contextNames.values) tr(n),
        for (final n in feedbackNames.values) tr(n),
        for (final k in walkKinds.keys) tr(k),
      ];
      final bad = [
        for (final x in texts)
          for (final l in x.split('\n'))
            if (cyr.hasMatch(l)) l,
      ];
      expect(bad, isEmpty, reason: bad.join('\n'));
      expect(untranslated, isEmpty, reason: untranslated.join('\n'));
    });

    final shots = Platform.environment['OPORA_SHOTS'];
    final boundary = GlobalKey();

    testWidgets('все экраны на английском без русских строк', (t) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const ch = MethodChannel('opora/host');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ch,
        (c) async => switch (c.method) {
          'askNotify' => true,
          'health' => 'off',
          _ => null,
        },
      );
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

      setLang('en');
      Content.I = eng;
      untranslated.clear();
      final found = <String>{};
      void scan(String where) {
        for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
          final s = (e.widget as RichText).text.toPlainText();
          if (cyr.hasMatch(s)) found.add('$where: $s');
        }
        for (final e in find.byType(Tooltip, skipOffstage: false).evaluate()) {
          final s = (e.widget as Tooltip).message ?? '';
          if (cyr.hasMatch(s)) found.add('$where tooltip: $s');
        }
        for (final e in find.byType(Semantics, skipOffstage: false).evaluate()) {
          final s = (e.widget as Semantics).properties.label ?? '';
          if (cyr.hasMatch(s)) found.add('$where semantics: $s');
        }
      }

      Future<void> shot(String name) async {
        if (shots == null) return;
        await t.runAsync(() async {
          final b = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final d = await (await b.toImage(pixelRatio: 1.4)).toByteData(format: ui.ImageByteFormat.png);
          File('$shots/en_$name.png').writeAsBytesSync(d!.buffer.asUint8List());
        });
      }

      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      Future<void> walk(String where, {int pages = 10}) async {
        scan(where);
        for (var i = 0; i < pages && down.evaluate().isNotEmpty; i++) {
          await t.drag(down.first, const Offset(0, -560), warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 60));
          scan(where);
        }
        expect(t.takeException(), isNull, reason: where);
      }

      Future<void> open(String where, Widget w, {bool snap = false, int pages = 10}) async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(RepaintBoundary(key: boundary, child: _Host(w)));
        await settle(t, 5);
        if (snap) await shot(where);
        await walk(where, pages: pages);
      }

      // Знакомство.
      SharedPreferences.setMockInitialValues({});
      Store.I = Store(eng)..saveFailed = false;
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
      await settle(t);
      await shot('onb1');
      for (var i = 0; i < 6 && !Store.I.onboarded; i++) {
        await walk('onboarding $i', pages: 4);
        final next = find.text('Next').hitTestable();
        final start = find.text('Start').hitTestable();
        final none = find.text('No, none').hitTestable();
        if (none.evaluate().isNotEmpty) {
          await t.tap(none.first);
          await settle(t, 3);
        }
        final b = start.evaluate().isNotEmpty ? start : next;
        expect(b, findsWidgets, reason: 'шаг знакомства $i');
        await t.ensureVisible(b.first);
        await t.tap(b.first);
        await settle(t);
      }
      expect(Store.I.onboarded, isTrue);

      // Данные, чтобы на экранах появились все состояния.
      final s = Store.I;
      final now = DateTime.now();
      var k = 0;
      for (final id in eng.tests.keys) {
        final ago = now.subtract(Duration(days: 40 - (k % 5) * 9));
        s.addTest(TestResult(id, ago, 2.0 + k % 7, 4.0 + k % 5, k % 9 == 0));
        if (k % 3 == 0) s.addTest(TestResult(id, now, 30.0 + k % 11, 28.0 + k % 13, false));
        k++;
      }
      for (var d = 20; d >= 1; d -= 2) {
        s.addWorkout(
          Workout(now.subtract(Duration(days: d)), 'Тренировка дня', 'program', 900, 80, [
            DoneExercise('chin_tuck', 2, 8 + d % 3, const ['easy', 'ok', 'hard', 'pain'][d % 4]),
            DoneExercise('squat', 3, 10 + d % 4, 'ok'),
            DoneExercise('0426', 2, 10, 'ok', 4.0 + d % 3),
          ]),
        );
      }
      s
        ..addWorkout(Workout(now.subtract(const Duration(days: 1)), 'Бег, 9–10 км/ч', 'walk', 1800, 300, []))
        ..setPain('knee', 4)
        ..setPain('knee', 3, now.subtract(const Duration(days: 8)))
        ..setPain('back', 7, now.subtract(const Duration(days: 1)))
        ..setPain('neck', 2)
        ..setPain('heel', 5, now.subtract(const Duration(days: 5)))
        ..togglePin('bridge')
        ..toggleFocus(['tibpost']);
      final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList())
        ..days = {now.weekday, now.weekday % 7 + 1}
        ..time = 19 * 60;
      s.addRoutine('My set', s.planner.build(goals[0], 10).map(routineItem).toList());
      s.changed();
      await settle(t);

      // Главные вкладки.
      for (final (i, name) in ['Today', 'Test', 'Catalogue', 'Progress', 'Knowledge'].indexed) {
        final tab = find.descendant(of: find.byType(NavigationBar), matching: find.byType(NavigationDestination));
        expect(tab, findsNWidgets(5));
        await t.tap(tab.at(i));
        await settle(t);
        await shot('tab_$name');
        await walk('tab $name', pages: 14);
      }

      await open('settings', const SettingsScreen(), snap: true);
      await open('health', const HealthInfoScreen(), snap: true);
      await open('reminders', const RemindersScreen(), snap: true);
      await open('week', const WeekScreen(), snap: true);
      await open('runner', const RunnerScreen(), snap: true);
      await open('create', const CreateRoutineScreen(), snap: true);
      await open('routine', RoutineScreen(r), snap: true);
      await open('picker', const PickerScreen());
      for (final (c, name) in [
        ('desk', 'За рабочим столом'),
        ('bus', 'В транспорте'),
        ('walk', 'На ходу'),
        ('prerun', 'Перед пробежкой'),
        ('postrun', 'После пробежки'),
      ]) {
        await open('quick $c', QuickScreen(c, name, 5), snap: c == 'prerun');
      }

      // Листы: боль и ходьба.
      await open(
        'pain card',
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Column(children: [PainCard(), PainSection()]),
          ),
        ),
        snap: true,
      );
      await open('sheets', const Scaffold(body: SizedBox()));
      final ctx = t.element(find.byType(Scaffold));
      showPainSheet(ctx, zone: 'knee');
      await settle(t);
      await shot('pain_sheet');
      scan('pain sheet');
      await t.binding.handlePopRoute();
      await settle(t);
      showWalkSheet(ctx);
      await settle(t);
      scan('walk sheet');
      await t.binding.handlePopRoute();
      await settle(t);

      // Плеер: первые шаги тренировки.
      await open(
        'player',
        Player(items: s.todaySession, title: 'Тренировка дня', kind: 'program'),
        snap: true,
        pages: 0,
      );
      for (var i = 0; i < 14; i++) {
        final b = find.byType(FilledButton).hitTestable();
        if (b.evaluate().isEmpty) break;
        await t.tap(b.first, warnIfMissed: false);
        await settle(t, 4);
        scan('player $i');
      }
      await shot('player2');
      await t.pumpWidget(const SizedBox());

      // Карточки базы.
      for (final e in eng.exercises.keys) {
        await open('exercise $e', ExerciseScreen(e), snap: e == 'squat', pages: 6);
      }
      for (final e in eng.tests.keys) {
        await open('test $e', TestRun([e]), snap: e == 't_dnf', pages: 6);
      }
      for (final a in eng.articles) {
        await open('article ${a.id}', ArticleScreen(a), snap: a.id == 'runner', pages: 8);
      }
      for (final m in eng.muscles.keys) {
        await open('muscle $m', MuscleScreen(m), pages: 6);
      }
      await t.pumpWidget(const SizedBox());

      // Название языка и русское имя приложения остаются как есть.
      const keep = {'Русский', 'Мышцемер'};
      final lines = [
        ...found.where((x) => !keep.contains(x.substring(x.indexOf(': ') + 2))),
        for (final u in untranslated)
          if (!keep.contains(u)) 'tr: $u',
      ];
      if (shots != null) File('$shots/en_untranslated.txt').writeAsStringSync(lines.join('\n'));
      expect(lines, isEmpty, reason: lines.take(60).join('\n'));
    }, timeout: const Timeout(Duration(minutes: 15)));
  });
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
