import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opora/data/content.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/scoring.dart';
import 'package:opora/logic/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Content c;
  setUpAll(() => c = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Store store() => Store(c)..profile = Profile(birthYear: DateTime.now().year - 30);

  test('ссылки внутри базы целы, у каждой мышцы есть тест и упражнение', () {
    for (final m in c.muscles.keys) {
      expect(c.exercises.values.any((e) => e.primary.contains(m)), isTrue, reason: 'нет упражнений: $m');
      expect(c.testsFor(m), isNotEmpty, reason: 'нет теста: $m');
    }
    for (final a in [...c.exercises.values.map((e) => e.anim), ...c.tests.values.map((t) => t.anim)]) {
      final id = a.substring(2);
      expect(
        a.startsWith('f:') ? c.figs.containsKey(id) : File('assets/svg/${id}_0.svg').existsSync(),
        isTrue,
        reason: a,
      );
    }
    for (final e in c.exercises.values) {
      if (e.easier.isNotEmpty) expect(c.exercises, contains(e.easier));
      if (e.harder.isNotEmpty) expect(c.exercises, contains(e.harder));
    }
  });

  test('оценка растёт с результатом и совпадает с порогами', () {
    final p = Profile(birthYear: DateTime.now().year - 30);
    for (final t in c.tests.values.where((t) => t.metric != 'cm')) {
      var prev = -1.0;
      for (var v = 0; v <= (t.metric == 'scale' ? 3 : 300); v++) {
        final s = scoreValue(t, v.toDouble(), p);
        expect(s, inInclusiveRange(0, 100));
        expect(s, greaterThanOrEqualTo(prev), reason: '${t.id} $v');
        prev = s;
      }
      if (t.metric == 'scale') continue;
      final (th, _) = thresholds(t, p);
      expect(statusOf(scoreValue(t, th[0] - .01, p)), Status.weak, reason: t.id);
      expect(statusOf(scoreValue(t, th[1], p)), Status.ok, reason: t.id);
      expect(statusOf(scoreValue(t, th[2], p)), Status.strong, reason: t.id);
    }
  });

  test('пороги есть для любого возраста и пола', () {
    for (final t in c.tests.values) {
      for (var age = 14; age <= 95; age++) {
        for (final male in [true, false]) {
          final (th, _) = thresholds(t, Profile(male: male, birthYear: DateTime.now().year - age));
          expect(th[0] < th[1] && th[1] < th[2], isTrue, reason: '${t.id} $age $male $th');
        }
      }
    }
  });

  test('план непустой, укладывается во время, соблюдает ограничения', () {
    for (final eq in [
      <String>{},
      {'chair', 'wall'},
      equipmentNames.keys.toSet(),
    ]) {
      for (final caut in [
        <String>{},
        {'knee'},
        {'back', 'neck'},
        {'shoulder', 'wrist'},
        {'preg'},
      ]) {
        for (final minutes in [10, 25, 45]) {
          for (final lvl in [0, 2]) {
            final s = store()
              ..profile = Profile(minutes: minutes, level: lvl, equipment: {'none', ...eq}, cautions: caut);
            for (final w in [1, 4, 9, 30]) {
              for (var i = 0; i < 4; i++) {
                final l = s.planner.session(w, i);
                final why = '$eq $caut $minutes $lvl $w $i';
                expect(l.length, greaterThanOrEqualTo(2), reason: why);
                expect(l.map((x) => x.ex.id).toSet().length, l.length, reason: 'повтор $why');
                for (final x in l) {
                  expect(x.ex.eq == 'none' || eq.contains(x.ex.eq), isTrue, reason: why);
                  expect(x.ex.caut.any(caut.contains), isFalse, reason: why);
                  expect(x.target, greaterThan(0));
                }
                expect(l.fold(0, (a, x) => a + x.seconds), lessThanOrEqualTo(minutes * 60 + 90), reason: why);
              }
            }
          }
        }
      }
    }
  });

  test('слабая мышца попадает в план, болезненная исключается', () {
    for (final m in c.muscles.keys) {
      final t = c.testsFor(m).where((t) => t.muscles.first == m && t.metric != 'cm').firstOrNull;
      if (t == null) continue;
      final s = store()..profile = Profile(equipment: equipmentNames.keys.toSet(), minutes: 25);
      s.tests.add(TestResult(t.id, DateTime.now(), 0, t.sides == 2 ? 0 : null, false));
      expect(s.planner.weak, contains(m), reason: m);
      final ids = [
        for (var i = 0; i < 2; i++) ...s.planner.session(1, i).expand((x) => [...x.ex.primary, ...x.ex.secondary]),
      ];
      expect(ids, contains(m), reason: 'нет в плане: $m');

      final h = store()..profile = Profile(equipment: equipmentNames.keys.toSet());
      h.tests.add(TestResult(t.id, DateTime.now(), null, null, true));
      expect(h.state[m]!.status, Status.pain);
      expect(h.planner.session(4, 0).any((x) => x.ex.primary.contains(m)), isFalse, reason: 'боль: $m');
    }
  });

  test('подборки для стола, транспорта и прогулки', () {
    final s = store();
    for (final x in ['desk', 'bus', 'walk']) {
      for (final m in [3, 5, 10]) {
        for (var seed = 0; seed < 20; seed++) {
          final l = s.planner.quick(x, m, seed);
          expect(l, isNotEmpty, reason: '$x $m');
          expect(l.every((i) => i.ex.ctx.contains(x)), isTrue);
          expect(l.fold(0, (a, i) => a + i.seconds), lessThanOrEqualTo(m * 60 + 60));
        }
      }
    }
  });

  test('прогрессия: рост, переход на сложное, снижение, боль', () {
    final s = store()..profile = Profile(equipment: equipmentNames.keys.toSet());
    final e = c.exercises.values.firstWhere((e) => e.harder.isNotEmpty && e.type == 'str' && !e.dose.sec);
    List<String> done(String f) =>
        s.addWorkout(Workout(DateTime.now(), 't', 'program', 600, 50, [DoneExercise(e.id, 2, 10, f)]));
    done('easy');
    expect(s.progress[e.id]!.target, greaterThan(e.dose.lo));
    for (var i = 0; i < 20 && !s.swaps.containsKey(e.id); i++) {
      done('easy');
    }
    expect(s.swaps[e.id], e.harder);
    final before = s.progress[e.id]!.target;
    done('hard');
    expect(s.progress[e.id]!.target, lessThan(before));
    expect(done('pain'), isNotEmpty);
    expect(s.planner.allowed(e), isFalse);
    for (final x in c.exercises.values) {
      for (var i = 0; i < 60; i++) {
        s.addWorkout(Workout(DateTime.now(), 't', 'single', 60, 5, [DoneExercise(x.id, 1, 1, 'hard')]));
        if (i > 12) break;
      }
      expect(s.progress[x.id]!.target, greaterThan(0), reason: x.id);
    }
  });

  test('калории: ходьба 60 мин при 70 кг и разумный предел тренировки', () {
    final s = store();
    final l = s.planner.session(4, 0);
    final k = l.fold(0.0, (a, i) => a + i.kcal(70)), h = l.fold(0, (a, i) => a + i.seconds) / 3600;
    expect(k / 70 / h, inInclusiveRange(1.3, 6));
  });

  test('копия восстанавливается, чужой файл не портит данные', () {
    final s = store()..onboarded = true;
    s.addTest(TestResult('t_dnf', DateTime.now(), 25, null, false));
    s.addWorkout(Workout(DateTime.now(), 'Тест', 'program', 900, 80, [DoneExercise('chin_tuck', 2, 8, 'ok')]));
    s.toggleFocus(['tibpost']);
    s.togglePin('chin_tuck');
    final j = jsonEncode(s.toJson());
    final n = Store(c)..importJson(j);
    expect(jsonEncode(n.toJson()), j);
    for (final bad in [
      '{}',
      '[]',
      'x',
      '{"v":1,"profile":{}}',
      '{"v":1,"profile":{"male":"да"},"tests":[],"workouts":[]}',
    ]) {
      expect(() => n.importJson(bad), throwsA(anything), reason: bad);
      expect(jsonEncode(n.toJson()), j, reason: bad);
    }
    expect(n.report(), contains('25 с'));
  });

  test('удаление и возврат результата теста пересчитывают последний замер', () {
    final s = store();
    final now = DateTime.now();
    final old = TestResult('t_dnf', now.subtract(const Duration(days: 7)), 10, null, false);
    final recent = TestResult('t_dnf', now, 25, null, false);
    s
      ..addTest(old)
      ..addTest(recent);
    final m = c.tests['t_dnf']!.muscles.first;
    final before = s.state[m]!.score!;
    expect(s.latest['t_dnf'], same(recent));
    expect(s.report(), contains('25 с'));

    s.deleteTest(recent);
    expect(s.tests, [old]);
    expect(s.latest['t_dnf'], same(old));
    expect(s.state[m]!.score, lessThan(before));
    expect(s.report(), isNot(contains('25 с')));

    s.restoreTest(recent, 1);
    expect(s.tests, [old, recent]);
    expect(s.latest['t_dnf'], same(recent));
    expect(s.state[m]!.score, before);

    s.deleteTest(recent);
    s.deleteTest(recent);
    expect(s.tests, [old]);
    s.restoreTest(recent, 1);
    s.restoreTest(recent, 1);
    expect(s.tests, [old, recent]);
  });

  test('отмена сохранения боли убирает отметку и восстанавливает заменённую', () {
    final s = store();
    final now = DateTime.now();
    s
      ..setPain('knee', 7, now)
      ..setPain('back', 2, now.subtract(const Duration(days: 1)));
    final old = s.pains.first, back = s.pains.last;
    final at = s.pains.indexOf(old);

    s.setPain('knee', 4, now);
    final saved = s.pains.last;
    expect(s.pains.length, 2);
    expect(s.pains.first, same(back));
    expect(saved.level, 4);
    expect(s.pain['knee']!.level, 4);

    s.undoPain(saved, old, at);
    expect(s.pains.length, 2);
    expect(s.pains[0], same(old));
    expect(s.pains[1], same(back));
    expect(s.pain['knee']!.level, 7);
    expect(s.pain['knee']!.date, old.date);

    s.setPain('shoulder', 5, now);
    final fresh = s.pains.last;
    s.undoPain(fresh, null, -1);
    expect(s.pains.length, 2);
    expect(s.pains[0], same(old));
    expect(s.pains[1], same(back));
    expect(s.pain.containsKey('shoulder'), isFalse);

    s.undoPain(fresh, null, -1);
    s.undoPain(saved, old, at);
    expect(s.pains.length, 2);
    expect(s.pains[0], same(old));
    expect(s.pains[1], same(back));
  });

  test('данные переживают перезапуск', () async {
    final a = store();
    await a.load();
    a
      ..onboarded = true
      ..addTest(TestResult('t_dnf', DateTime.now(), 12, null, false));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final b = Store(c);
    await b.load();
    expect(b.onboarded, isTrue);
    expect(b.tests.single.l, 12);
  });

  test('русские числа', () {
    expect(plural(1, 'тест', 'теста', 'тестов'), '1 тест');
    expect(plural(22, 'тест', 'теста', 'тестов'), '22 теста');
    expect(plural(11, 'тест', 'теста', 'тестов'), '11 тестов');
  });

  group('загрузка сохранённых данных', () {
    test('обрезанный файл не меняет состояние и сохраняется отдельно', () async {
      const raw = '{"v":1,"profile":';
      SharedPreferences.setMockInitialValues({'opora_v1': raw});
      final s = store()..onboarded = true;
      final before = jsonEncode(s.toJson());
      await s.load();
      expect(s.saveFailed, isFalse);
      expect(jsonEncode(s.toJson()), before);
      expect((await SharedPreferences.getInstance()).getString('opora_v1_unreadable'), raw);
    });

    test('файл без обязательного поля не загружается частично и не теряется', () async {
      final a = store()..onboarded = true;
      a.addWorkout(Workout(DateTime.now(), 'Тест', 'program', 900, 80, []));
      final raw = jsonEncode(a.toJson()..remove('tests'));
      SharedPreferences.setMockInitialValues({'opora_v1': raw});
      final s = store();
      final before = jsonEncode(s.toJson());
      await s.load();
      expect(s.onboarded, isFalse);
      expect(s.workouts, isEmpty);
      expect(jsonEncode(s.toJson()), before);
      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('opora_v1_unreadable'), raw);
      s.changed();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sp.getString('opora_v1_unreadable'), raw);
      expect(sp.getString('opora_v1'), isNot(raw));
      expect(jsonDecode(sp.getString('opora_v1')!), isA<Map<String, dynamic>>());
    });

    test('не объект в файле даёт пустое состояние', () async {
      const raw = '[]';
      SharedPreferences.setMockInitialValues({'opora_v1': raw});
      final s = store();
      final before = jsonEncode(s.toJson());
      await s.load();
      expect(jsonEncode(s.toJson()), before);
      expect((await SharedPreferences.getInstance()).getString('opora_v1_unreadable'), raw);
    });
  });
}
