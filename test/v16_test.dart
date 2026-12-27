import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/planner.dart';
import 'package:opora/logic/runload.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/runner.dart';
import 'package:opora/screens/today.dart';
import 'package:opora/theme.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final cyr = RegExp('[А-Яа-яЁё]');

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  late Content ru;
  final shots = Platform.environment['OPORA_SHOTS'];
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ru = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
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

  Store fresh() => Store.I = Store(ru)
    ..saveFailed = false
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
    ..onboarded = true;

  const jog = 'Лёгкий бег, 8 км/ч', fast = 'Бег, 9–10 км/ч', walk = 'Обычная ходьба, 5 км/ч';
  final now = DateTime(2026, 12, 25, 12);
  Workout w(int daysAgo, String title, int min, [double km = 0]) =>
      Workout(now.subtract(Duration(days: daysAgo)), title, 'walk', min * 60, 100, [], km: km);

  group('дистанция и скачок', () {
    test('дистанция: указанная или оценка по времени и скорости', () {
      expect(kmOf(w(1, jog, 30)), 4.0);
      expect(kmOf(w(1, fast, 30)), 4.8);
      expect(kmOf(w(1, walk, 60)), 5.0);
      expect(kmOf(w(1, jog, 30, 6.5)), 6.5);
      expect(kmOf(w(1, 'Своё название', 30)), 0);
      expect(isRun(w(1, walk, 60)), isFalse);
      expect(isRun(Workout(now, jog, 'program', 600, 50, [])), isFalse);
    });

    test('самая длинная пробежка: только бег, только 30 дней до момента записи', () {
      expect(longestRun([], now), isNull);
      expect(longestRun([w(1, walk, 180)], now), isNull);
      expect(longestRun([w(31, jog, 60, 12)], now), isNull);
      expect(longestRun([w(29, jog, 60, 12), w(3, fast, 30), w(2, walk, 180, 15)], now), 12);
      expect(longestRun([w(3, fast, 30), w(5, jog, 30)], now), 4.8);
      // Пробежка, записанная позже момента сравнения, сама с собой не сравнивается.
      expect(longestRun([w(3, jog, 30), w(-1, jog, 120)], now), 4.0);
    });

    test('границы скачка: до 10% нет, 10–30, 30–100, больше 100', () {
      expect(spikeOf(11, 10), Spike.none);
      // Ровно 10% в числах с плавающей точкой дают 0,10000000000000009.
      expect(spikeOf(5.5, 5), Spike.none);
      expect(spikeOf(11.1, 10), Spike.small);
      expect(spikeOf(13, 10), Spike.small);
      expect(spikeOf(13.1, 10), Spike.moderate);
      expect(spikeOf(20, 10), Spike.moderate);
      expect(spikeOf(20.1, 10), Spike.large);
      expect(spikeOf(3, 10), Spike.none);
      expect(noSpikeKm(5), 5.5);
      expect(noSpikeKm(7.3), 8.0);
      expect(noSpikeKm(10), 11.0);
      for (final l in [3.0, 4.8, 5.0, 7.3, 10.0, 21.1]) {
        expect(spikeOf(noSpikeKm(l), l), Spike.none, reason: '$l');
        expect(spikeOf(noSpikeKm(l) + .5, l), isNot(Spike.none), reason: '$l');
      }
      expect(spikeText(12, 10), startsWith('Это на 20% длиннее'));
      expect(spikeText(11.04, 10), startsWith('Это на 11% длиннее'));
      expect(spikeText(25, 10), startsWith('Это более чем вдвое'));
      expect(runKm([w(1, jog, 30), w(2, fast, 30, 7), w(3, walk, 60)]), 11.0);
    });

    test('запись: дистанция сохраняется, старые данные читаются без неё', () {
      final a = w(1, jog, 30, 6.5);
      expect(a.toJson()['km'], 6.5);
      expect(Workout.fromJson(jsonDecode(jsonEncode(a.toJson()))).km, 6.5);
      final old = w(1, jog, 30).toJson();
      expect(old.containsKey('km'), isFalse);
      expect(Workout.fromJson(jsonDecode(jsonEncode(old))).km, 0);

      final s = fresh()..addWorkout(a);
      final copy = Store(ru)..importJson(jsonEncode(s.toJson()));
      expect(copy.workouts.single.km, 6.5);
    });

    test('число: запятая в русском, точка в английском', () {
      expect(fmt(7.5), '7,5');
      expect(fmt(8), '8');
      setLang('en');
      expect(fmt(7.5), '7.5');
      expect(tr('${fmt(7.5)} км'), '7.5 km');
      expect(tr('≈ ${fmt(4)} км'), '≈ 4 km');
    });
  });

  group('версия и новинки', () {
    test('версия в коде совпадает с pubspec', () {
      final v = RegExp(
        r'^version: ([\d.]+)\+',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
      expect(appVersion, v);
      expect(whatsNew, isNotEmpty);
    });

    test('новая установка новинок не видит, обновление видит один раз', () {
      final s = fresh();
      expect(s.seen, appVersion);
      // Данные версии 1.5 поля seen не содержат.
      final old = s.toJson()
        ..remove('seen')
        ..remove('langSync');
      final up = Store(ru)..importJson(jsonEncode(old));
      // Восстановление копии историю знакомства не трогает.
      expect(up.seen, appVersion);
      SharedPreferences.setMockInitialValues({'opora_v1': jsonEncode(old)});
      final loaded = Store(ru);
      return loaded.load().then((_) {
        expect(loaded.seen, '');
        expect(loaded.langSync, isFalse);
        expect(loaded.onboarded, isTrue);
      });
    });
  });

  group('виджет на неделю вперёд', () {
    test('семь дней подряд после сегодняшнего, у каждого свой план', () {
      expect(Store(ru).homeWidget['days'], isEmpty);
      final s = fresh();
      final h = s.homeWidget;
      final days = (h['days'] as List).cast<Map<String, String>>();
      final t = DateTime.now();
      expect(days.length, 7);
      for (final (i, d) in days.indexed) {
        final x = DateTime(t.year, t.month, t.day + i + 1);
        expect(d['day'], '${x.year}-${x.month}-${x.day}');
        expect(d['title'], 'Тренировка дня');
        expect(d['text'], matches(r'^\d+ мин, \d+ упражнени[еяй]$'));
        expect(d['sub']!.split(', ').length, 3);
      }
      expect(days.map((d) => d['day']), isNot(contains(h['day'])));
      // Сегодняшняя тренировка сделана: завтра план снова есть.
      s.addWorkout(Workout(t, 'Тренировка дня', 'program', 900, 60, []));
      final after = s.homeWidget;
      expect(after['title'], 'Сегодня сделано');
      expect(((after['days'] as List).first as Map)['title'], 'Тренировка дня');
      // Виджет получает одну строку JSON.
      expect(jsonDecode(jsonEncode(after))['days'], hasLength(7));
    });

    test('будущий день считает неделю программы и давность боли на свою дату', () {
      final s = fresh();
      final t = DateTime.now();
      s.start = DateTime(t.year, t.month, t.day - 4);
      expect(s.week, 1);
      expect(s.weekAt(DateTime(t.year, t.month, t.day + 3, 12)), 2);
      // Сильная боль сегодня убирает нагрузку на колено на неделю: на восьмой день ограничение снято.
      s.setPain('knee', 8);
      final stop = s.planner.session(1, 0).map((i) => i.ex.id).toSet();
      final days = (s.homeWidget['days'] as List).cast<Map<String, String>>();
      expect(
        days.first['sub'],
        s.planner.session(s.weekAt(t.add(const Duration(days: 1))), 0).take(3).map((i) => i.ex.name).join(', '),
      );
      expect(stop, isNotEmpty);
      setLang('en');
      for (final d in (s.homeWidget['days'] as List).cast<Map<String, String>>()) {
        expect([d['title']!, d['text']!].where(cyr.hasMatch), isEmpty, reason: '$d');
      }
    });
  });

  group('язык', () {
    const ch = MethodChannel('opora/host');
    final calls = <String>[];
    String? sys;

    /// Телефон с системной настройкой языка приложения (Android 13 и новее) или без неё.
    void phone({required bool modern, String tag = ''}) {
      sys = modern ? tag : null;
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
        if (c.method == 'lang') return sys;
        if (c.method == 'setLang') {
          calls.add(c.arguments as String);
          if (!modern) return false;
          sys = c.arguments as String;
          return true;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
      );
    }

    test('метки', () {
      expect(langTag('sys'), '');
      expect(langTag('ru'), 'ru');
      expect(langTag('en'), 'en');
      expect(prefOfTag(''), 'sys');
      expect(prefOfTag('ru-RU'), 'ru');
      expect(prefOfTag('en-GB'), 'en');
      expect(prefOfTag('de'), 'en');
    });

    test('до Android 13 язык хранит приложение', () async {
      phone(modern: false);
      final s = fresh()..langPref = 'en';
      await s.syncLang();
      expect(lang, 'en');
      expect(s.langPref, 'en');
      expect(s.langSync, isFalse);
      await s.pickLang('ru');
      expect(lang, 'ru');
      expect(s.langSync, isFalse);
    });

    test('обновление с 1.5: прежний выбор один раз уходит в систему', () async {
      phone(modern: true);
      final s = fresh()..langPref = 'en';
      await s.syncLang();
      expect(calls, ['en']);
      expect(sys, 'en');
      expect(lang, 'en');
      expect(s.langSync, isTrue);
      expect(s.c.exercises.values.first.name, isNot(matches(cyr)));

      // Дальше главный язык хранит система: сброс в её настройках приложение не перебивает.
      sys = '';
      await s.syncLang();
      expect(calls, ['en']);
      expect(s.langPref, 'sys');
    });

    test('язык из настроек телефона применяется при возврате в приложение', () async {
      phone(modern: true);
      final s = fresh();
      // Без хранилища запись не удаётся, и об этом идёт отдельное оповещение.
      await s.load();
      s.langSync = true;
      var notified = 0;
      s.addListener(() => notified++);
      sys = 'en';
      await s.syncLang();
      expect(s.langPref, 'en');
      expect(lang, 'en');
      expect(notified, 1);
      // Повторная сверка без изменений экран не перерисовывает.
      await s.syncLang();
      expect(notified, 1);
      sys = 'ru-RU';
      await s.syncLang();
      expect(s.langPref, 'ru');
      expect(lang, 'ru');
      expect(calls, isEmpty);
    });

    test('выбор в приложении уходит в настройки телефона', () async {
      phone(modern: true);
      final s = fresh();
      await s.pickLang('en');
      expect(sys, 'en');
      expect(s.langSync, isTrue);
      expect(lang, 'en');
      await s.pickLang('sys');
      expect(sys, '');
      expect(s.langPref, 'sys');
      await s.pickLang('ru');
      expect(sys, 'ru');
      expect(lang, 'ru');
    });
  });

  group('Android', () {
    const res = 'android/app/src/main/res';
    test('быстрые действия: четыре, с подписями на двух языках, у каждого ярлыка запуска', () {
      final sc = File('$res/xml/shortcuts.xml').readAsStringSync();
      final ids = RegExp(r'android:value="(go\.\w+)"').allMatches(sc).map((m) => m[1]).toList();
      expect(ids, ['go.today', 'go.desk', 'go.pain', 'go.run']);
      expect(sc, isNot(contains('"@today')));
      for (final dir in ['values', 'values-ru']) {
        final s = File('$res/$dir/strings.xml').readAsStringSync();
        for (final m in RegExp(r'@string/(\w+)').allMatches(sc)) {
          expect(s, contains('name="${m[1]}"'), reason: '$dir ${m[1]}');
        }
      }
      for (final m in RegExp(r'@drawable/(\w+)').allMatches(sc)) {
        expect(File('$res/drawable/${m[1]}.xml').existsSync(), isTrue, reason: m[1]);
        expect(File('$res/drawable/${m[1]}_fg.xml').existsSync(), isTrue, reason: m[1]);
      }
      final mf = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect('android.intent.category.LAUNCHER'.allMatches(mf).length, 5);
      expect('android:name="android.app.shortcuts"'.allMatches(mf).length, 5);
      expect(mf, contains('android:localeConfig="@xml/locales_config"'));
      final lc = File('$res/xml/locales_config.xml').readAsStringSync();
      expect(RegExp(r'android:name="(\w+)"').allMatches(lc).map((m) => m[1]), ['ru', 'en']);
    });

    test('значки быстрых действий рисуются', () async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawColor(const Color(0xFF0F4F5A), BlendMode.src);
      var x = 0.0;
      for (final id in ['today', 'break', 'pain', 'run']) {
        final d = RegExp(r'pathData="([^"]+)"')
            .firstMatch(File('$res/drawable/sc_${id}_fg.xml').readAsStringSync())![1]!;
        final p = parseSvgPathData(d);
        final b = p.getBounds();
        // Контур лежит внутри сетки 24 и не пустой.
        expect(b.left >= 0 && b.top >= 0 && b.right <= 24 && b.bottom <= 24.01, isTrue, reason: '$id $b');
        expect(b.width > 8 && b.height > 8, isTrue, reason: '$id $b');
        c.save();
        c.translate(x + 24, 24);
        c.scale(4);
        c.drawPath(p, Paint()..color = const Color(0xFFF4F2ED));
        c.restore();
        x += 144;
      }
      final pic = rec.endRecording();
      if (shots != null) {
        final img = await pic.toImage(576, 144);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/v16_shortcut_icons.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  });

  group('экраны', () {
    final boundary = GlobalKey();
    Future<void> shot(WidgetTester t, String name) async {
      if (shots == null) return;
      await t.runAsync(() async {
        final b = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final d = await (await b.toImage(pixelRatio: 1.4)).toByteData(format: ui.ImageByteFormat.png);
        File('$shots/v16_$name.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }

    void phoneSize(WidgetTester t) {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('лист пробежки: дистанция, предупреждение о скачке, запись', (t) async {
      phoneSize(t);
      final s = fresh();
      s.addWorkout(Workout(DateTime.now().subtract(const Duration(days: 3)), jog, 'walk', 2400, 300, [], km: 5));
      await t.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: _Host(
            Scaffold(
              body: Builder(
                builder: (c) => Center(
                  child: TextButton(onPressed: () => showWalkSheet(c, run: true), child: const Text('open')),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await settle(t);
      // Полчаса лёгкого бега: оценка 4 км, скачка нет.
      expect(find.text('≈ 4 км'), findsOneWidget);
      expect(find.text('Дистанция по времени'), findsOneWidget);
      expect(find.text('Самая длинная пробежка за 30 дней: 5 км. Без скачка до 5,5 км.'), findsOneWidget);
      expect(find.textContaining('длиннее самой длинной'), findsNothing);

      Future<void> more() async {
        await t.ensureVisible(find.byTooltip('Больше'));
        await t.tap(find.byTooltip('Больше'));
        await t.pump();
      }

      await more();
      expect(find.text('4,5 км'), findsOneWidget);
      expect(find.text('Дистанция'), findsOneWidget);
      await more();
      await more();
      expect(find.text('5,5 км'), findsOneWidget);
      expect(find.textContaining('длиннее самой длинной'), findsNothing);
      await more();
      expect(find.text('6 км'), findsOneWidget);
      expect(find.textContaining('Это на 20% длиннее самой длинной пробежки за 30 дней'), findsOneWidget);
      await shot(t, 'run_sheet');
      expect(t.takeException(), isNull);

      await t.ensureVisible(find.text('Записать'));
      await t.tap(find.text('Записать'));
      await settle(t);
      expect(s.workouts.last.km, 6);
      expect(s.workouts.last.title, jog);
      expect(longestRun(s.workouts, DateTime.now().add(const Duration(seconds: 1))), 6);
      expect(find.text('Записано'), findsOneWidget);
      await t.tap(find.text('Вернуть'));
      await settle(t);
      expect(s.workouts.length, 1);
      expect(s.workouts.single.km, 5);
    });

    testWidgets('бегуну: карточка дистанции появляется после первой пробежки', (t) async {
      phoneSize(t);
      final s = fresh();
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const _Host(RunnerScreen())));
      await settle(t, 4);
      expect(find.text('Самая длинная за 30 дней'), findsNothing);
      s.addWorkout(Workout(DateTime.now().subtract(const Duration(hours: 5)), fast, 'walk', 3600, 600, [], km: 10));
      await settle(t, 4);
      expect(find.text('10 км'), findsNWidgets(2));
      expect(find.text('11 км'), findsOneWidget);
      expect(find.text('Сегодня без скачка'), findsOneWidget);
      await shot(t, 'runner');
      expect(t.takeException(), isNull);
    });

    testWidgets('быстрые действия открывают листы, новинки закрываются', (t) async {
      phoneSize(t);
      final s = fresh()..seen = '';
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
      await settle(t);
      expect(find.text('Что нового в версии 1.6'), findsOneWidget);
      await shot(t, 'news');
      await t.ensureVisible(find.text('Понятно'));
      await t.pump();
      await t.tap(find.text('Понятно'));
      await settle(t, 3);
      expect(find.text('Что нового в версии 1.6'), findsNothing);
      expect(s.seen, appVersion);

      openLink('@run');
      await settle(t);
      expect(find.text('Ходьба или бег'), findsOneWidget);
      expect(find.text('≈ 4 км'), findsOneWidget);
      Navigator.of(t.element(find.text('Ходьба или бег'))).pop();
      await settle(t);
      expect(find.text('Ходьба или бег'), findsNothing);

      openLink('@pain');
      await settle(t);
      expect(find.text('Где болит и насколько'), findsOneWidget);
      Navigator.of(t.element(find.text('Где болит и насколько'))).pop();
      await settle(t);

      openLink('@today');
      openLink('нет такого комплекса');
      await settle(t, 2);
      expect(find.text('Сегодня'), findsWidgets);
      expect(t.takeException(), isNull);

      // До знакомства ссылки ничего не открывают.
      s.onboarded = false;
      openLink('@pain');
      await settle(t, 2);
      expect(find.text('Где болит и насколько'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('знакомство: язык переключается с первого экрана', (t) async {
      phoneSize(t);
      Store.I = Store(ru)..saveFailed = false;
      await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
      await settle(t);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
      // Содержимое на другом языке читается из файла: ждём настоящего времени.
      Future<void> until(String label) async {
        for (var i = 0; i < 100 && find.text(label).evaluate().isEmpty; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await t.pump(const Duration(milliseconds: 50));
        }
        await settle(t);
      }

      await t.tap(find.text('English'));
      await until('Русский');
      expect(lang, 'en');
      expect(Store.I.langPref, 'en');
      expect(find.text('Русский'), findsOneWidget);
      expect(find.text('Найдите и укрепите слабые мышцы'), findsNothing);
      await shot(t, 'onboarding_en');
      await t.tap(find.text('Русский'));
      await until('English');
      expect(lang, 'ru');
      expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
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
        themeMode: ThemeMode.light,
        home: home,
      );
    },
  );
}
