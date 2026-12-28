import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opora/data/content.dart';
import 'package:opora/logic/active.dart';
import 'package:opora/logic/backup.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 27, 12);
  DateTime ago(int days) => now.subtract(Duration(days: days));
  List<DateTime> records(int n, int days) => List.filled(n, ago(days));

  setUpAll(() => Content.I = Content.parse(File('assets/data/content.json').readAsStringSync()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('без копии напоминание ждёт пяти записей', () {
    expect(Backup.of(const [], now).due, isFalse);
    expect(Backup.of(records(4, 1), now).due, isFalse);
    final b = Backup.of(records(5, 1), now);
    expect(b.due, isTrue);
    expect(b.fresh, 5);
    expect(b.copied, isNull);
  });

  test('после копии считаются только новые записи и нужны 30 дней', () {
    final all = [...records(20, 60), ...records(5, 1)];
    expect(Backup.of(all, now, copied: ago(29)).due, isFalse);
    final b = Backup.of(all, now, copied: ago(30));
    expect(b.due, isTrue);
    expect(b.fresh, 5);
    expect(Backup.of(records(20, 60), now, copied: ago(50)).due, isFalse);
  });

  test('«Позже» молчит две недели, часы назад не отключают напоминание', () {
    final all = records(5, 20);
    expect(Backup.of(all, now, later: ago(13)).due, isFalse);
    expect(Backup.of(all, now, later: ago(14)).due, isTrue);
    expect(Backup.of(all, now, later: ago(-1)).due, isTrue);
    expect(Backup.of(all, now, copied: ago(-1)).due, isTrue);
  });

  test('отметки переживают перезапуск и не попадают в файл копии', () async {
    final a = Store(Content.I);
    await a.load();
    a
      ..markCopied(ago(3))
      ..postponeCopy(ago(1));
    await Future<void>.delayed(Duration.zero);
    final b = Store(Content.I);
    await b.load();
    expect(b.copied, ago(3));
    expect(b.copyLater, ago(1));
    expect(b.toJson().keys, isNot(anyOf(contains('copied'), contains('copyLater'))));
    b.markCopied(now);
    expect(b.copyLater, isNull);
  });

  test('повреждённая отметка не мешает загрузке данных', () async {
    final s = Store(Content.I)..tests.add(TestResult('t_dnf', ago(1), 60, null, false));
    SharedPreferences.setMockInitialValues({
      'opora_v1': jsonEncode({...s.toJson(), 'copied': 5, 'copyLater': 'x'}),
    });
    final n = Store(Content.I);
    await n.load();
    expect(n.tests.length, s.tests.length);
    expect(n.copied, isNull);
    expect(n.copyLater, isNull);
  });

  test('импорт считается копией, сброс забывает её', () {
    final src = Store(Content.I);
    for (var i = 0; i < 5; i++) {
      src.setPain('knee', 3, ago(i));
    }
    expect(src.backupAt(now).due, isTrue);
    final s = Store(Content.I)..postponeCopy();
    s.importJson(jsonEncode(src.toJson()));
    expect(s.pains.length, 5);
    expect(s.copied, isNotNull);
    expect(s.copyLater, isNull);
    expect(s.backupAt(DateTime.now()).due, isFalse);
    s.reset();
    expect(s.copied, isNull);
  });

  test('отмена восстановления из копии возвращает прежние данные', () async {
    final ex = Content.I.exercises.keys.first;
    final ex2 = Content.I.exercises.keys.elementAt(1);
    final muscle = Content.I.muscles.keys.first;
    final draft = ActiveWorkout(
      started: ago(0),
      at: ago(0),
      title: 'Черновик',
      kind: 'quick',
      items: [ActiveItem(ex, 1, 10, '', 0, null, null)],
      elapsed: 5,
    );
    final s = Store(Content.I);
    await s.load();
    s
      ..profile = Profile(weight: 82, days: 4)
      ..onboarded = true
      ..redFlags = true
      ..theme = 'dark'
      ..palette = 'forest'
      ..black = true
      ..name = 'ru'
      ..voice = true
      ..beeps = false
      ..chain = false
      ..breaks = Breaks(on: true)
      ..retest = true
      ..health = true
      ..langPref = 'ru'
      ..seen = '1.5.0'
      ..start = ago(40)
      ..tests.add(TestResult('t_dnf', ago(2), 12, 11, false))
      ..workouts.add(Workout(ago(1), 'Утро', 'quick', 60, 5, []))
      ..progress[ex] = Progress(12, ease: 1, kg: 10)
      ..swaps[ex] = ex2
      ..focus.add(muscle)
      ..pinned.add(ex)
      ..routines.add(Routine('r1', 'Мой', [RoutineItem(ex, 2, 10, 60)]))
      ..pains.add(PainNote(ago(1), 'knee', 3))
      ..active = draft
      ..copied = ago(3)
      ..copyLater = ago(1);
    final src = Store(Content.I)
      ..profile = Profile(weight: 60, days: 2)
      ..onboarded = true
      ..name = 'muscle'
      ..langPref = 'en'
      ..tests.add(TestResult('t_dnf', ago(10), 5, 4, true))
      ..workouts.add(Workout(ago(9), 'Другая', 'quick', 30, 2, []))
      ..progress[ex] = Progress(5)
      ..swaps[ex] = ex
      ..focus.add(muscle)
      ..pinned.add(ex2)
      ..routines.add(Routine('r2', 'Другой', []))
      ..pains.add(PainNote(ago(8), 'knee', 7));

    expect(s.canUndoImport, isFalse);
    s.importJson(jsonEncode(src.toJson()));
    expect(s.name, 'muscle');
    expect(s.pinned, [ex2]);
    expect(s.active, isNull);
    expect(s.copyLater, isNull);
    expect(s.copied, isNotNull);
    expect(s.canUndoImport, isTrue);

    var notes = 0;
    s.addListener(() => notes++);
    expect(s.undoImport(), isTrue);
    expect(notes, 1);
    expect(s.canUndoImport, isFalse);
    expect(s.profile.weight, 82);
    expect(s.profile.days, 4);
    expect(s.onboarded, isTrue);
    expect(s.redFlags, isTrue);
    expect(s.theme, 'dark');
    expect(s.palette, 'forest');
    expect(s.black, isTrue);
    expect(s.name, 'ru');
    expect(s.voice, isTrue);
    expect(s.beeps, isFalse);
    expect(s.chain, isFalse);
    expect(s.breaks.on, isTrue);
    expect(s.retest, isTrue);
    expect(s.health, isTrue);
    expect(s.langPref, 'ru');
    expect(s.seen, '1.5.0');
    expect(s.start, ago(40));
    expect(s.tests.single.date, ago(2));
    expect(s.tests.single.l, 12);
    expect(s.workouts.single.title, 'Утро');
    expect(s.progress[ex]!.target, 12);
    expect(s.progress[ex]!.ease, 1);
    expect(s.progress[ex]!.kg, 10);
    expect(s.swaps[ex], ex2);
    expect(s.focus, [muscle]);
    expect(s.pinned, [ex]);
    expect(s.routines.single.id, 'r1');
    expect(s.routines.single.name, 'Мой');
    expect(s.routines.single.items.single.ex, ex);
    expect(s.pains.single.level, 3);
    expect(s.active!.toJson(), draft.toJson());
    expect(s.copied, ago(3));
    expect(s.copyLater, ago(1));

    // Повторная отмена ничего не меняет и не шлёт лишних уведомлений.
    expect(s.undoImport(), isFalse);
    expect(notes, 1);
    expect(s.name, 'ru');

    // Возвращённые данные сохраняются на диск; сама отмена не переживает перезапуск.
    await pumpEventQueue();
    final loaded = Store(Content.I);
    await loaded.load();
    expect(loaded.name, 'ru');
    expect(loaded.tests.single.date, ago(2));
    expect(loaded.pinned, [ex]);
    expect(loaded.active!.toJson(), draft.toJson());
    expect(loaded.copied, ago(3));
    expect(loaded.canUndoImport, isFalse);
  });

  test('неудачный импорт не трогает данные и прошлую отмену', () async {
    final ex = Content.I.exercises.keys.first;
    final ex2 = Content.I.exercises.keys.elementAt(1);
    final s = Store(Content.I);
    await s.load();
    s
      ..name = 'ru'
      ..pinned.add(ex);
    expect(s.canUndoImport, isFalse);
    expect(s.undoImport(), isFalse);
    expect(() => s.importJson('не json'), throwsA(anything));
    expect(s.canUndoImport, isFalse);
    expect(s.name, 'ru');

    final good = Store(Content.I)
      ..profile = Profile(weight: 60)
      ..name = 'muscle'
      ..pinned.add(ex2);
    s.importJson(jsonEncode(good.toJson()));
    expect(s.name, 'muscle');
    expect(s.pinned, [ex2]);

    expect(() => s.importJson('{"v":1,"profile":{}}'), throwsA(anything));
    expect(s.name, 'muscle');
    expect(s.pinned, [ex2]);
    expect(s.canUndoImport, isTrue);

    expect(s.undoImport(), isTrue);
    expect(s.name, 'ru');
    expect(s.pinned, [ex]);

    s.importJson(jsonEncode(good.toJson()));
    s.reset();
    expect(s.canUndoImport, isFalse);
    expect(s.undoImport(), isFalse);
  });

  test('повторный импорт заменяет отмену: возвращаются данные перед последним', () async {
    final ex = Content.I.exercises.keys.first;
    final ex2 = Content.I.exercises.keys.elementAt(1);
    final s = Store(Content.I);
    await s.load();
    s
      ..name = 'ru'
      ..pinned.add(ex);
    final a = Store(Content.I)
      ..name = 'muscle'
      ..pinned.add(ex2);
    final b = Store(Content.I)
      ..name = 'myo'
      ..pinned.clear();
    s.importJson(jsonEncode(a.toJson()));
    s.importJson(jsonEncode(b.toJson()));
    expect(s.name, 'myo');
    expect(s.undoImport(), isTrue);
    expect(s.name, 'muscle');
    expect(s.pinned, [ex2]);
    expect(s.canUndoImport, isFalse);
  });
}
