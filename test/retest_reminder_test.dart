import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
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

DateTime dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime daysAgo(int n) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - n, 12);
}

DateTime dueOf(DateTime day) => DateTime(day.year, day.month, day.day + 28);

String ymd(DateTime d) => '${d.year}-${d.month}-${d.day}';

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

  setUp(() {
    setLang('ru');
    SharedPreferences.setMockInitialValues({});
  });

  Store fresh() {
    SharedPreferences.setMockInitialValues({});
    return Store.I = Store(c)
      ..saveFailed = false
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
  }

  TestResult screening(DateTime day, {bool quick = true}) {
    final id = quick ? c.tests.values.firstWhere((t) => t.quick).id : c.tests.values.firstWhere((t) => !t.quick).id;
    return TestResult(id, day, 1, 1, false);
  }

  group('слот @test', () {
    test('по умолчанию напоминание выключено, время 10:00, слота нет', () {
      final s = fresh();
      expect(s.retest, isFalse);
      expect(s.retestTime, defaultRetestTime);
      expect(defaultRetestTime, 10 * 60);
      expect(s.remindersAt(DateTime.now()).where((e) => e['id'] == '@test'), isEmpty);
      s.tests.add(screening(daysAgo(3)));
      expect(s.remindersAt(DateTime.now()).where((e) => e['id'] == '@test'), isEmpty);
      s.retest = true;
      expect(s.remindersAt(DateTime.now()).where((e) => e['id'] == '@test'), hasLength(1));
    });

    test('напоминание повторяется каждый день со дня срока в выбранное время', () {
      final s = fresh()
        ..retest = true
        ..retestTime = 7 * 60 + 30;
      final day = daysAgo(3);
      final due = dueOf(day);
      s.tests.add(screening(day));
      final slot = s.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test');
      expect(slot['n'], 'Пора проверить мышцы');
      expect(slot['s'], 'С прошлой проверки прошло четыре недели. План перестроится по новым результатам');
      expect(slot['t'], 7 * 60 + 30);
      expect(slot['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(slot['from'], ymd(due));
      expect(slot.containsKey('on'), isFalse);
      expect(slot.containsKey('done'), isFalse);
    });

    test('после срока напоминание остаётся ежедневным, а новая проверка переносит срок', () {
      final s = fresh()
        ..retest = true
        ..retestTime = 9 * 60;
      final old = daysAgo(30);
      s.tests.add(screening(old));
      final first = s.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test');
      expect(first['from'], ymd(dueOf(old)));
      expect(first['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(first['t'], 9 * 60);

      final recent = daysAgo(1);
      s.tests.add(screening(recent));
      final next = s.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test');
      expect(next['from'], ymd(dueOf(recent)));
      expect(next['t'], 9 * 60);
    });

    test('полная проверка не задаёт срок повторной', () {
      final s = fresh()..retest = true;
      s.tests.add(screening(daysAgo(30), quick: false));
      expect(s.lastScreening, isNull);
      expect(s.remindersAt(DateTime.now()).where((e) => e['id'] == '@test'), isEmpty);
    });

    test('текст напоминания переводится на английский', () {
      final s = fresh()..retest = true;
      s.tests.add(screening(daysAgo(3)));
      setLang('en');
      final slot = s.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test');
      expect(slot['n'], 'Time to test your muscles');
      expect(slot['s'], 'Four weeks have passed since the last check. The plan will be rebuilt from the new results');
      setLang('ru');
    });

    test('время хранится в данных и копии, сбрасывается, границы 00:00 и 23:59 допустимы', () {
      final s = fresh()
        ..retest = true
        ..retestTime = 7 * 60 + 15;
      final raw = jsonEncode(s.toJson());
      final t = fresh();
      t.importJson(raw);
      expect(t.retest, isTrue);
      expect(t.retestTime, 7 * 60 + 15);
      t.reset();
      expect(t.retest, isFalse);
      expect(t.retestTime, defaultRetestTime);

      s.tests.add(screening(dayKey(daysAgo(3))));
      final withTest = jsonEncode(s.toJson());
      for (final m in [0, 1439]) {
        final j = jsonDecode(withTest) as Map<String, dynamic>..['retestTime'] = m;
        final u = fresh()..importJson(jsonEncode(j));
        expect(u.retestTime, m);
        expect(u.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test')['t'], m);
      }
      for (final bad in [-1, 1440, '420', null]) {
        final j = jsonDecode(withTest) as Map<String, dynamic>..['retestTime'] = bad;
        final u = fresh()..importJson(jsonEncode(j));
        expect(u.retestTime, defaultRetestTime, reason: '$bad');
      }
      final noKey = jsonDecode(withTest) as Map<String, dynamic>..remove('retestTime');
      final v = fresh()..importJson(jsonEncode(noKey));
      expect(v.retestTime, defaultRetestTime);
    });
  });

  group('экран «Напоминания»: повторная проверка', () {
    const ch = MethodChannel('opora/host');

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
      final day = daysAgo(3);
      final due = dueOf(day);
      await open(t, setup: (s) => s.tests.add(screening(day)));
      final tile = find.widgetWithText(SwitchListTile, 'Напомнить о повторной проверке');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('${ruDate(due)} в 10:00'), findsOneWidget);
      expect(find.text('Время напоминания о проверке'), findsNothing);
      await t.tap(tile);
      await settle(t);
      expect(Store.I.retest, isTrue);
      expect(find.text('${ruDate(due)} в 10:00'), findsOneWidget);
      expect(find.text('Время напоминания о проверке'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      final hint = find.text(
        'Если проверка не пройдена вовремя, напоминание повторяется каждый день в выбранное время. '
        'После новой короткой проверки оно переносится ещё на четыре недели вперёд.',
      );
      await t.scrollUntilVisible(hint, 200, scrollable: vertical());
      await settle(t);
      expect(hint, findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('без разрешения на уведомления переключатель остаётся выключенным', (t) async {
      await open(t, allowed: false, setup: (s) => s.tests.add(screening(daysAgo(3))));
      final tile = find.widgetWithText(SwitchListTile, 'Напомнить о повторной проверке');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      await t.tap(tile);
      await settle(t);
      expect(Store.I.retest, isFalse);
      expect(find.text('Время напоминания о проверке'), findsNothing);
      expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('срок подошёл: переключатель включает ежедневное напоминание', (t) async {
      await open(t, setup: (s) => s.tests.add(screening(daysAgo(30))));
      final tile = find.widgetWithText(SwitchListTile, 'Напомнить о повторной проверке');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Срок уже подошёл: проверка ждёт на экране «Сегодня»'), findsOneWidget);
      await t.tap(tile);
      await settle(t);
      expect(Store.I.retest, isTrue);
      expect(find.text('Срок уже подошёл: напоминание каждый день в 10:00'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('выбор времени меняет время проверки, подзаголовок и слот', (t) async {
      final day = daysAgo(3);
      final due = dueOf(day);
      await open(
        t,
        setup: (s) => s
          ..retest = true
          ..tests.add(screening(day)),
      );
      final tile = find.text('Время напоминания о проверке');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      await t.tap(tile);
      await settle(t);
      // В открытом диалоге подсказка повторяет название строки.
      expect(find.text('Время напоминания о проверке'), findsNWidgets(2));
      await t.tap(find.byTooltip('Switch to text input mode'));
      await settle(t);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await t.enterText(fields.at(0), '07');
      await t.enterText(fields.at(1), '15');
      await settle(t);
      await t.tap(find.text('Готово'));
      await settle(t);
      expect(Store.I.retestTime, 7 * 60 + 15);
      expect(find.text('Время напоминания о проверке'), findsOneWidget);
      expect(find.text('${ruDate(due)} в 07:15'), findsOneWidget);
      expect(find.text('07:15'), findsOneWidget);
      final slot = Store.I.remindersAt(DateTime.now()).singleWhere((e) => e['id'] == '@test');
      expect(slot['t'], 7 * 60 + 15);
      expect(slot['from'], ymd(due));
      expect(slot['d'], [1, 2, 3, 4, 5, 6, 7]);
      expect(t.takeException(), isNull);
    });

    testWidgets('отмена в выборе времени оставляет время прежним', (t) async {
      final day = daysAgo(3);
      final due = dueOf(day);
      await open(
        t,
        setup: (s) => s
          ..retest = true
          ..retestTime = 9 * 60
          ..tests.add(screening(day)),
      );
      final tile = find.text('Время напоминания о проверке');
      await t.scrollUntilVisible(tile, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('${ruDate(due)} в 09:00'), findsOneWidget);
      await t.tap(tile);
      await settle(t);
      expect(find.text('09:00'), findsWidgets);
      await t.tap(find.text('Отмена'));
      await settle(t);
      expect(Store.I.retestTime, 9 * 60);
      expect(find.text('${ruDate(due)} в 09:00'), findsOneWidget);
      expect(find.text('Готово'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('тексты повторной проверки переводятся на английский', (t) async {
      setLang('en');
      final day = daysAgo(3);
      final due = dueOf(day);
      await open(
        t,
        setup: (s) => s
          ..retest = true
          ..retestTime = 7 * 60 + 15
          ..tests.add(screening(day)),
      );
      final title = find.text('Remind me about the re-check');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(title, findsOneWidget);
      expect(find.text('${ruDate(due)} at 07:15'), findsOneWidget);
      expect(find.text('Re-check reminder time'), findsOneWidget);
      final hint = find.text(
        'If the check is not done on time, the reminder repeats every day at the chosen time. '
        'After a new short check it moves another four weeks ahead.',
      );
      await t.scrollUntilVisible(hint, 200, scrollable: vertical());
      await settle(t);
      expect(hint, findsOneWidget);
      await t.scrollUntilVisible(title, -200, scrollable: vertical());
      await settle(t);
      await t.tap(title);
      await settle(t);
      expect(Store.I.retest, isFalse);
      expect(find.text('Re-check reminder time'), findsNothing);
      expect(find.text('${ruDate(due)} at 07:15'), findsOneWidget);
      setLang('ru');
      await t.pumpWidget(const SizedBox());
      expect(t.takeException(), isNull);
    });

    testWidgets('без прошлой проверки английский подзаголовок обещает срок через четыре недели', (t) async {
      setLang('en');
      await open(t, setup: (s) => s..retest = true);
      final title = find.text('Remind me about the re-check');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Four weeks after the check, at 10:00'), findsOneWidget);
      setLang('ru');
      await t.pumpWidget(const SizedBox());
      expect(t.takeException(), isNull);
    });
  });

  group('строка «Напоминания» в настройках: повторная проверка', () {
    const ch = MethodChannel('opora/host');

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

    testWidgets('включённое напоминание показывает время проверки в сводке', (t) async {
      await open(
        t,
        setup: (s) => s
          ..retest = true
          ..retestTime = 7 * 60 + 15,
      );
      final title = find.text('Перерывы, тренировка дня и проверка мышц');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Перерывы выключены, повторная проверка в 07:15'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('сводка про проверку переводится на английский', (t) async {
      setLang('en');
      await open(
        t,
        setup: (s) => s
          ..retest = true
          ..retestTime = 7 * 60 + 15,
      );
      final title = find.text('Breaks, daily workout and muscle check');
      await t.scrollUntilVisible(title, 200, scrollable: vertical());
      await settle(t);
      expect(find.text('Breaks are off, re-check reminder at 07:15'), findsOneWidget);
      setLang('ru');
      await t.pumpWidget(const SizedBox());
    });
  });
}
