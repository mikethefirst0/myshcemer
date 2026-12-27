import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/dynamics.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/test_run.dart';
import 'package:opora/theme.dart';
import 'package:opora/widgets/dynamics.dart';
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
    Stage.apply(palettes.first);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    Content.I = ru;
    Store.onWorkout = null;
    untranslated.clear();
  });

  final now = DateTime(2026, 12, 25, 12);
  TestResult res(String id, int daysAgo, double? l, [double? r, bool pain = false]) =>
      TestResult(id, now.subtract(Duration(days: daysAgo)), l, r, pain);

  MuscleTest testOf(String id) => Content.I.tests[id]!;

  String? cmp(String testId, TestResult cur, TestResult? prev) {
    final t = testOf(testId);
    return dynamicsText(t, compareResults(t, cur, prev));
  }

  void size(WidgetTester t, double text) {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  Store storeWith(List<TestResult> rs, [Content? c]) {
    final s = Store(c ?? Content.I)
      ..saveFailed = false
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
    s.tests.addAll(rs);
    Store.I = s;
    return s;
  }

  Future<void> pumpCards(WidgetTester t, List<TestResult> rs, {double text = 2}) async {
    size(t, text);
    storeWith(rs);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [for (final r in rs) TestResultCard(r)]),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Future<void> pumpApp(WidgetTester t, List<TestResult> rs, {double text = 2}) async {
    size(t, text);
    storeWith(rs);
    await Store.I.load();
    await t.pumpWidget(const OporaApp());
    await settle(t);
  }

  group('previousResult', () {
    test('находит прошлый замер того же теста по дате и месту в списке', () {
      final a = res('t_dnf', 0, 10);
      final b = res('t_dnf', 0, 20);
      final old = res('t_dnf', 28, 15);
      final other = res('t_rectus', 14, 30);
      final cur = res('t_dnf', 1, 25);
      expect(previousResult([], a), isNull);
      expect(previousResult([a], a), isNull);
      expect(previousResult([other], a), isNull);
      expect(previousResult([old, cur], cur), same(old));
      expect(previousResult([cur, old], cur), same(old));
      expect(previousResult([old, other], cur), same(old));
      expect(previousResult([old], cur), same(old));
      // Равная дата: раньше по списку считается прошлым, позже — нет.
      expect(previousResult([a, b], b), same(a));
      expect(previousResult([a, b], a), isNull);
      expect(previousResult([b], a), isNull);
    });

    test('равная дата без текущего замера в списке не считается прошлым', () {
      final a = res('t_dnf', 0, 10);
      final cur = res('t_dnf', 0, 25);
      final old = res('t_dnf', 28, 15);
      expect(previousResult([a], cur), isNull);
      expect(previousResult([old, a], cur), same(old));
      expect(previousResult([a, old], cur), same(old));
    });
  });

  group('compareResults', () {
    test('без прошлого замера и при текущей боли сравнения нет', () {
      final t = testOf('t_dnf');
      final old = res('t_dnf', 28, 20);
      final cur = res('t_dnf', 0, 26);
      final pain = res('t_dnf', 0, null, null, true);
      expect(compareResults(t, cur, null), isNull);
      expect(compareResults(t, pain, old), isNull);
      expect(compareResults(t, pain, res('t_dnf', 28, null, null, true)), isNull);
    });

    test('односторонний замер: лучше, хуже, без изменений', () {
      final old = res('t_dnf', 28, 20);
      for (final (cur, delta) in [(26.0, 6.0), (18.0, -2.0), (20.0, 0.0)]) {
        final d = compareResults(testOf('t_dnf'), res('t_dnf', 0, cur), old)!;
        expect(d.previous, same(old));
        expect(d.painCleared, isFalse);
        expect(d.sides, hasLength(1));
        expect(d.sides.single.side, isNull);
        expect(d.sides.single.before, 20);
        expect(d.sides.single.after, cur);
        expect(d.sides.single.delta, delta);
      }
    });

    test('две стороны сравниваются отдельно, отсутствующая сторона пропускается', () {
      final old = res('t_obliq', 28, 30, 30);
      final d = compareResults(testOf('t_obliq'), res('t_obliq', 0, 35, 28), old)!;
      expect([for (final s in d.sides) (s.side, s.delta)], [('l', 5.0), ('r', -2.0)]);
      final part = compareResults(testOf('t_obliq'), res('t_obliq', 0, 35, null), old)!;
      expect([for (final s in part.sides) (s.side, s.delta)], [('l', 5.0)]);
      expect(compareResults(testOf('t_obliq'), res('t_obliq', 0, null, null), old), isNull);
    });

    test('только правая сторона и несовпадающие стороны', () {
      final prev = res('t_obliq', 28, null, 30);
      final cur = res('t_obliq', 0, null, 35);
      final d = compareResults(testOf('t_obliq'), cur, prev)!;
      expect([for (final s in d.sides) (s.side, s.delta)], [('r', 5.0)]);
      expect(dynamicsText(testOf('t_obliq'), d), 'К прошлому замеру: лучше на 5 с');
      final prevLeft = res('t_obliq', 28, 30, null);
      expect(compareResults(testOf('t_obliq'), cur, prevLeft), isNull);
    });

    test('односторонний тест игнорирует второе значение', () {
      final old = res('t_dnf', 28, 15, 15);
      final d = compareResults(testOf('t_dnf'), res('t_dnf', 0, 20, 25), old)!;
      expect([for (final s in d.sides) (s.side, s.delta)], [(null, 5.0)]);
    });

    test('ушедшая боль: сравнения сторон нет, но прогресс показан', () {
      final old = res('t_obliq', 28, null, null, true);
      final cur = res('t_obliq', 0, 25, 24);
      final d = compareResults(testOf('t_obliq'), cur, old)!;
      expect(d.painCleared, isTrue);
      expect(d.sides, isEmpty);
      expect(dynamicsText(testOf('t_obliq'), d), 'В прошлый раз была боль, сейчас без боли');
    });
  });

  group('dynamicsText', () {
    test('русские фразы для всех метрик', () {
      expect(cmp('t_dnf', res('t_dnf', 0, 26), res('t_dnf', 28, 20)), 'К прошлому замеру: лучше на 6 с');
      expect(cmp('t_dnf', res('t_dnf', 0, 18), res('t_dnf', 28, 20)), 'К прошлому замеру: хуже на 2 с');
      expect(cmp('t_dnf', res('t_dnf', 0, 20), res('t_dnf', 28, 20)), 'К прошлому замеру: без изменений');
      expect(cmp('t_dnf', res('t_dnf', 0, 21.5), res('t_dnf', 28, 20)), 'К прошлому замеру: лучше на 1,5 с');
      expect(cmp('t_dnf', res('t_dnf', 0, 26), null), isNull);
      expect(
        cmp('t_obliq', res('t_obliq', 0, 35, 28), res('t_obliq', 28, 30, 30)),
        'Лево: лучше на 5 с. Право: хуже на 2 с',
      );
      expect(
        cmp('t_obliq', res('t_obliq', 0, 35, 30), res('t_obliq', 28, 30, 30)),
        'Лево: лучше на 5 с. Право: без изменений',
      );
      expect(cmp('t_obliq', res('t_obliq', 0, 30, 30), res('t_obliq', 28, 30, 30)), 'К прошлому замеру: без изменений');
      expect(
        cmp('t_obliq', res('t_obliq', 0, 30, null), res('t_obliq', 28, 30, 30)),
        'К прошлому замеру: без изменений',
      );
      expect(cmp('t_pec', res('t_pec', 0, 12), res('t_pec', 28, 10)), 'К прошлому замеру: лучше на 2 повтора');
      expect(cmp('t_pec', res('t_pec', 0, 13), res('t_pec', 28, 10)), 'К прошлому замеру: лучше на 3 повтора');
      expect(cmp('t_pec', res('t_pec', 0, 15), res('t_pec', 28, 10)), 'К прошлому замеру: лучше на 5 повторов');
      expect(cmp('t_pec', res('t_pec', 0, 9), res('t_pec', 28, 10)), 'К прошлому замеру: хуже на 1 повтор');
      expect(
        cmp('t_scm', res('t_scm', 0, 2, 3), res('t_scm', 28, 1, 2)),
        'Лево: лучше на 1 ступень. Право: лучше на 1 ступень',
      );
      expect(
        cmp('t_scm', res('t_scm', 0, 3, 3), res('t_scm', 28, 1, 2)),
        'Лево: лучше на 2 ступени. Право: лучше на 1 ступень',
      );
      expect(
        cmp('f_ankle', res('f_ankle', 0, 9.5, 10), res('f_ankle', 28, 8, 10)),
        'Лево: лучше на 1,5 см. Право: без изменений',
      );
      expect(
        cmp('t_dnf', res('t_dnf', 0, 26), res('t_dnf', 28, null, null, true)),
        'В прошлый раз была боль, сейчас без боли',
      );
    });

    test('английские фразы без кириллицы и без пропущенных переводов', () {
      setLang('en');
      Content.I = eng;
      expect(cmp('t_dnf', res('t_dnf', 0, 26), res('t_dnf', 28, 20)), 'Since the last measurement: better by 6 s');
      expect(cmp('t_dnf', res('t_dnf', 0, 18), res('t_dnf', 28, 20)), 'Since the last measurement: worse by 2 s');
      expect(cmp('t_dnf', res('t_dnf', 0, 21.5), res('t_dnf', 28, 20)), 'Since the last measurement: better by 1.5 s');
      expect(cmp('t_dnf', res('t_dnf', 0, 20), res('t_dnf', 28, 20)), 'Unchanged since the last measurement');
      expect(cmp('t_pec', res('t_pec', 0, 13), res('t_pec', 28, 10)), 'Since the last measurement: better by 3 reps');
      expect(cmp('t_pec', res('t_pec', 0, 15), res('t_pec', 28, 10)), 'Since the last measurement: better by 5 reps');
      expect(cmp('t_pec', res('t_pec', 0, 9), res('t_pec', 28, 10)), 'Since the last measurement: worse by 1 rep');
      expect(
        cmp('t_obliq', res('t_obliq', 0, 35, 28), res('t_obliq', 28, 30, 30)),
        'Left: better by 5 s. Right: worse by 2 s',
      );
      expect(
        cmp('t_obliq', res('t_obliq', 0, 33, 30), res('t_obliq', 28, 30, 30)),
        'Left: better by 3 s. Right: no change',
      );
      expect(
        cmp('t_scm', res('t_scm', 0, 3, 3), res('t_scm', 28, 1, 2)),
        'Left: better by 2 steps. Right: better by 1 step',
      );
      expect(
        cmp('f_ankle', res('f_ankle', 0, 9.5, 10), res('f_ankle', 28, 8, 10)),
        'Left: better by 1.5 cm. Right: no change',
      );
      expect(
        cmp('t_dnf', res('t_dnf', 0, 26), res('t_dnf', 28, null, null, true)),
        'It hurt last time, it does not now',
      );
      expect(untranslated, isEmpty);
    });

    test('пустые стороны без ушедшей боли и неизвестная метрика', () {
      final prev = res('t_dnf', 28, 20);
      expect(dynamicsText(testOf('t_dnf'), ResultDynamics(previous: prev)), isNull);
      final custom = MuscleTest({
        'id': 'x_custom',
        'name': 'Custom',
        'metric': 'kg',
        'conf': '',
        'anim': '',
        'src': '',
        'muscles': <String>[],
        'steps': <String>[],
        'errors': <String>[],
        'sides': 1,
        'min': 1,
        'quick': true,
      });
      final old = res('x_custom', 28, 10);
      expect(
        dynamicsText(custom, compareResults(custom, res('x_custom', 0, 12.5), old)),
        'К прошлому замеру: лучше на 2,5',
      );
      expect(dynamicsText(custom, compareResults(custom, res('x_custom', 0, 8), old)), 'К прошлому замеру: хуже на 2');
    });
  });

  group('виджеты', () {
    testWidgets('итог проверки показывает изменение к прошлому замеру', (t) async {
      await pumpCards(t, [
        res('t_dnf', 28, 20),
        res('t_dnf', 0, 26),
        res('t_obliq', 28, 30, 30),
        res('t_obliq', 0, 35, 28),
        res('t_rectus', 0, 40),
      ]);
      expect(find.text('К прошлому замеру: лучше на 6 с'), findsOneWidget);
      expect(find.text('Лево: лучше на 5 с. Право: хуже на 2 с'), findsOneWidget);
      expect(find.textContaining('К прошлому замеру'), findsOneWidget);
      expect(find.byType(DynamicsNote), findsNWidgets(2));
      expect(find.byIcon(Icons.trending_up), findsOneWidget);
      expect(find.byIcon(Icons.trending_flat), findsOneWidget);
      expect(t.takeException(), isNull);

      await pumpCards(t, [res('t_addu2', 28, null, null, true), res('t_addu2', 0, 25, 24)]);
      expect(find.text('В прошлый раз была боль, сейчас без боли'), findsOneWidget);
      expect(find.byType(DynamicsNote), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(t.takeException(), isNull);

      // Первый замер и текущий результат с болью — без строки сравнения.
      await pumpCards(t, [res('t_dnf', 28, 20), res('t_dnf', 0, null, null, true), res('t_rectus', 0, 40)]);
      expect(find.byType(DynamicsNote), findsNothing);
      expect(t.takeException(), isNull);

      // Худший результат — направление вниз.
      await pumpCards(t, [res('t_dnf', 28, 20), res('t_dnf', 0, 18)]);
      expect(find.text('К прошлому замеру: хуже на 2 с'), findsOneWidget);
      expect(find.byIcon(Icons.trending_down), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('DynamicsNote: иконка, цвет, размер и отступ по направлению', (t) async {
      size(t, 2);
      final cs = buildTheme(Brightness.light).colorScheme;
      final prev = res('t_dnf', 28, 20);
      final cases = <(String, ResultDynamics, IconData, Color)>[
        (
          'В прошлый раз была боль, сейчас без боли',
          ResultDynamics(previous: res('t_dnf', 28, null, null, true), painCleared: true),
          Icons.check_circle_outline,
          cs.primary,
        ),
        (
          'К прошлому замеру: лучше на 6 с',
          ResultDynamics(previous: prev, sides: const [SideDelta(null, 20, 26)]),
          Icons.trending_up,
          cs.primary,
        ),
        (
          'К прошлому замеру: хуже на 2 с',
          ResultDynamics(previous: prev, sides: const [SideDelta(null, 20, 18)]),
          Icons.trending_down,
          cs.error,
        ),
        (
          'К прошлому замеру: без изменений',
          ResultDynamics(previous: prev, sides: const [SideDelta(null, 20, 20)]),
          Icons.trending_flat,
          cs.onSurfaceVariant,
        ),
        (
          'Лево: лучше на 5 с. Право: без изменений',
          ResultDynamics(previous: prev, sides: const [SideDelta('l', 30, 35), SideDelta('r', 30, 30)]),
          Icons.trending_up,
          cs.primary,
        ),
        (
          'Лево: хуже на 2 с. Право: без изменений',
          ResultDynamics(previous: prev, sides: const [SideDelta('l', 30, 28), SideDelta('r', 30, 30)]),
          Icons.trending_down,
          cs.error,
        ),
        (
          'Лево: лучше на 5 с. Право: хуже на 2 с',
          ResultDynamics(previous: prev, sides: const [SideDelta('l', 30, 35), SideDelta('r', 30, 28)]),
          Icons.trending_flat,
          cs.onSurfaceVariant,
        ),
      ];
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in cases)
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: DynamicsNote(c.$2, c.$1)),
                ],
              ),
            ),
          ),
        ),
      );
      await settle(t);
      for (final (text, _, icon, color) in cases) {
        final note = find.byWidgetPredicate((w) => w is DynamicsNote && w.text == text);
        expect(note, findsOneWidget, reason: text);
        final row = t.widget<Row>(find.descendant(of: note, matching: find.byType(Row)));
        final iconWidget = row.children[0] as Icon;
        expect(iconWidget.icon, icon, reason: text);
        expect(iconWidget.color, color, reason: text);
        expect(iconWidget.size, 18, reason: text);
        expect((row.children[1] as SizedBox).width, 8, reason: text);
        final label = t.widget<Text>(find.descendant(of: note, matching: find.byType(Text)));
        expect(label.data, text);
        expect(label.style?.color, cs.onSurfaceVariant, reason: text);
        expect(text.trim(), isNotEmpty, reason: text);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('итог проверки на английском без кириллицы', (t) async {
      setLang('en');
      Content.I = eng;
      await pumpCards(t, [
        res('t_dnf', 28, 20),
        res('t_dnf', 0, 26),
        res('t_obliq', 28, 30, 30),
        res('t_obliq', 0, 35, 28),
      ]);
      expect(find.text('Since the last measurement: better by 6 s'), findsOneWidget);
      expect(find.text('Left: better by 5 s. Right: worse by 2 s'), findsOneWidget);
      final notes = find.descendant(of: find.byType(DynamicsNote), matching: find.byType(Text));
      expect(notes, findsNWidgets(2));
      for (final n in t.widgetList<Text>(notes)) {
        expect(cyr.hasMatch(n.data ?? ''), isFalse, reason: n.data ?? '');
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('прогресс показывает изменение к прошлому замеру', (t) async {
      await pumpApp(t, [
        res('t_dnf', 28, 20),
        res('t_dnf', 0, 26),
        res('t_obliq', 28, 30, 30),
        res('t_obliq', 0, 35, 28),
      ]);
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Прогресс')));
      await settle(t);
      final vertical = find.byWidgetPredicate(
        (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
      );
      final first = find.text('К прошлому замеру: лучше на 6 с');
      await t.scrollUntilVisible(first, 200, scrollable: vertical);
      await settle(t);
      expect(first, findsOneWidget);
      final second = find.text('Лево: лучше на 5 с. Право: хуже на 2 с');
      await t.scrollUntilVisible(second, 200, scrollable: vertical);
      await settle(t);
      expect(second, findsOneWidget);
      expect(find.byType(DynamicsNote), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('прогресс на английском без кириллицы в сравнении', (t) async {
      setLang('en');
      Content.I = eng;
      await pumpApp(t, [res('t_dnf', 28, 20), res('t_dnf', 0, 26)]);
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Progress')));
      await settle(t);
      final vertical = find.byWidgetPredicate(
        (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
      );
      final note = find.text('Since the last measurement: better by 6 s');
      await t.scrollUntilVisible(note, 200, scrollable: vertical);
      await settle(t);
      expect(note, findsOneWidget);
      for (final n in t.widgetList<Text>(find.descendant(of: find.byType(DynamicsNote), matching: find.byType(Text)))) {
        expect(cyr.hasMatch(n.data ?? ''), isFalse, reason: n.data ?? '');
      }
      expect(t.takeException(), isNull);
    });
  });
}
