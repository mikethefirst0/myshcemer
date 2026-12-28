import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/logic/active.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/routines.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  late Content c;
  setUpAll(() => c = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync()));

  Future<Store> fresh() async {
    SharedPreferences.setMockInitialValues({});
    final s = Store.I = Store(c);
    await s.load();
    return s
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
  }

  /// Приложение закрыли и открыли заново: остаётся только то, что лежит на диске.
  Future<Store> restart() async {
    final s = Store.I = Store(c);
    await s.load();
    return s;
  }

  Routine routine(Store s) {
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
    return s.addRoutine('Мини', [RoutineItem(ex[0].id, 2, 10, 30), RoutineItem(ex[1].id, 2, 10, 30)]);
  }

  ActiveWorkout draft(Store s, Routine r, {DateTime? started, bool done = true}) {
    final plan = s.planner.plan(r);
    return ActiveWorkout(
      started: started ?? DateTime(2026, 12, 1, 10),
      at: DateTime(2026, 12, 1, 10, 9),
      title: r.name,
      kind: 'own',
      routine: r.id,
      items: ActiveWorkout.itemsOf(plan, r),
      index: 1,
      set: 2,
      done: done ? [DoneExercise(plan[0].ex.id, 2, 10, 'easy')] : const [],
      rows: done ? const [0] : const [],
      elapsed: 200,
      seconds: 180,
      kcal: 12,
    );
  }

  test('черновик переживает перезапуск и не попадает в копию', () async {
    final s = await fresh();
    final a = draft(s, routine(s));
    s.keepActive(a);
    await pumpEventQueue();
    final n = await restart();
    expect(n.active!.toJson(), a.toJson());
    expect(n.toJson().containsKey('active'), isFalse);
    n.importJson(jsonEncode(n.toJson()));
    expect(n.active, isNull);
  });

  test('повреждённый черновик не мешает остальным данным', () async {
    final s = await fresh();
    final r = routine(s);
    final good = draft(s, r).toJson();
    for (final bad in <Object?>[
      'x',
      <String, dynamic>{},
      {...good, 'x': 9},
      {...good, 'set': 3},
      {...good, 'rows': <int>[]},
      {
        ...good,
        'i': [
          {'id': 'нет такого', 's': 2, 't': 10},
        ],
      },
    ]) {
      SharedPreferences.setMockInitialValues({
        'opora_v1': jsonEncode({...s.toJson(), 'active': bad}),
      });
      final n = await restart();
      expect(n.active, isNull, reason: '$bad');
      expect(n.routines.single.name, r.name);
      expect((await SharedPreferences.getInstance()).getString('opora_v1_unreadable'), isNull);
    }
  });

  test('запись сделанного: дата последней отметки, доза комплекса, черновик исчезает', () async {
    final s = await fresh();
    final r = routine(s);
    final a = draft(s, r);
    s.keepActive(a);
    r.name = 'Новое имя';
    s.finishActive();
    expect(s.active, isNull);
    final w = s.workouts.single;
    expect((w.date, w.title, w.kind, w.seconds), (a.at, 'Новое имя', 'own', 200));
    expect(r.items[0].target, 12);
    await pumpEventQueue();
    final n = await restart();
    expect(n.active, isNull);
    n.finishActive();
    expect(n.workouts.length, 1);
  });

  test('новое занятие не затирает прежнее', () async {
    final s = await fresh();
    final r = routine(s);
    s.keepActive(draft(s, r));
    final next = draft(s, r, started: DateTime(2026, 12, 2), done: false);
    s.dropActive(next.started);
    expect(s.active, isNotNull);
    s.keepActive(next);
    expect(s.workouts.length, 1);
    expect(s.active, same(next));
    s.finishActive();
    expect(s.workouts.length, 1, reason: 'пустое занятие не записывается');
    expect(s.active, isNull);
  });

  test('комплекс изменили или удалили: строка ищется заново', () async {
    final s = await fresh();
    final r = routine(s);
    final a = draft(s, r);
    final first = r.items[0];
    r.items.insert(0, r.items.removeAt(1));
    expect(a.own(r).single, same(first));
    expect(a.plan(c, r)[0].src, same(first));
    expect(a.plan(c, null)[0].src, isNull);
  });

  test('продолжить можно в пределах шести часов', () async {
    final s = await fresh();
    final a = draft(s, routine(s));
    expect(a.resumable(a.at.add(const Duration(hours: 5))), isTrue);
    expect(a.resumable(a.at.add(const Duration(hours: 6))), isFalse);
    expect(a.resumable(a.at.subtract(const Duration(days: 1))), isFalse);
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(386, 835);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Stage.apply(palOf('petrol', null));
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  Future<void> tap(WidgetTester t, String text, [int n = 8]) async {
    await t.tap(find.text(text));
    await settle(t, n);
  }

  testWidgets('тренировка продолжается с того же подхода после закрытия приложения', (t) async {
    var s = await fresh();
    await open(t, RoutineScreen(routine(s)));
    await tap(t, 'Начать');
    expect(s.active, isNull, reason: 'пока нечего терять');
    await tap(t, 'Подход сделан');
    await tap(t, 'Продолжить');
    await tap(t, 'Подход сделан');
    expect(s.active!.rate, isTrue);
    await tap(t, 'Легко');
    await tap(t, 'Подход сделан');
    expect(find.text('Отдых'), findsOneWidget);
    await t.pumpWidget(const SizedBox());

    s = await restart();
    expect(s.workouts, isEmpty);
    await open(t, Player.resume(s.active!));
    expect(find.text('2 из 2'), findsOneWidget);
    expect(find.text('Подход 2 из 2'), findsOneWidget);
    await tap(t, 'Подход сделан');
    await tap(t, 'Тяжело', 12);
    expect(find.text('Тренировка записана'), findsOneWidget);
    expect(s.active, isNull);
    expect(s.workouts.single.items.map((i) => i.feedback), ['easy', 'hard']);
    expect(s.workouts.single.kind, 'own');
    expect(s.routines.single.items.map((i) => i.target), [12, 8]);
    final n = await restart();
    expect(n.active, isNull);
    expect(n.workouts.length, 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('выход без сделанных упражнений убирает черновик', (t) async {
    final s = await fresh();
    await open(t, RoutineScreen(routine(s)));
    await tap(t, 'Начать');
    await tap(t, 'Подход сделан');
    expect(s.active, isNotNull);
    await t.tap(find.byTooltip('Закончить'));
    await settle(t);
    await tap(t, 'Закончить');
    expect(s.active, isNull);
    expect(s.workouts, isEmpty);
    await t.pumpWidget(const SizedBox());
  });
}
