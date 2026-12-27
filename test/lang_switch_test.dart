import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/theme.dart';
import 'package:opora/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Content ru;
  setUpAll(() async {
    ru = Content.parse(File('assets/data/content.json').readAsStringSync());
    final f = FontLoader('Golos');
    for (final x in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      f.addFont(Future.value(ByteData.view(x.readAsBytesSync().buffer)));
    }
    await f.load();
    Stage.apply(palettes.first);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    ru = Content.parse(File('assets/data/content.json').readAsStringSync());
    Content.I = ru;
    Store.onWorkout = null;
  });

  const ch = MethodChannel('opora/host');

  /// A phone with the per-app language setting (Android 13+) that records system calls.
  ({List<String> calls, String? Function() getSys, void Function(String?) setSys}) phone() {
    final calls = <String>[];
    String? sys = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
      if (c.method == 'lang') return sys;
      if (c.method == 'setLang') {
        calls.add(c.arguments as String);
        sys = c.arguments as String;
        return true;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    return (calls: calls, getSys: () => sys, setSys: (v) => sys = v);
  }

  Store fresh({Future<void> Function(String lang)? loader}) => Store.I = Store(ru, contentLoader: loader)
    ..saveFailed = false
    ..onboarded = true
    ..seen = appVersion
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1);

  Content englishCopy() => Content.parse(File('assets/data/content.json').readAsStringSync());

  group('язык: ожидание, откат и повтор', () {
    test('pickLang ждёт загрузки текстов и не запускает переключение повторно', () async {
      final gate = Completer<void>();
      final en = englishCopy();
      var loads = 0;
      final s = fresh(
        loader: (_) async {
          loads++;
          await gate.future;
          Content.I = en;
        },
      );
      await s.load();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        ch,
        (c) async => c.method == 'setLang' ? false : null,
      );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
      );

      final first = s.pickLang('en');
      await Future<void>.delayed(Duration.zero);
      expect(s.langBusy, isTrue);
      expect(s.langFailed, isNull);
      expect(lang, 'ru');
      expect(loads, 1);

      // A second tap while the first switch is pending is ignored.
      expect(await s.pickLang('ru'), isFalse);
      expect(loads, 1);
      expect(s.langBusy, isTrue);

      gate.complete();
      expect(await first, isTrue);
      expect(s.langBusy, isFalse);
      expect(s.langFailed, isNull);
      expect(lang, 'en');
      expect(s.langPref, 'en');
      expect(s.c, same(en));
      expect(Content.I, same(en));

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
      expect(saved.contains('"lang":"en"'), isTrue);
      expect(saved.contains('langBusy'), isFalse);
      expect(saved.contains('langFailed'), isFalse);
    });

    test('pickLang при сбое возвращает прежний язык и отменяет системный выбор', () async {
      final p = phone();
      var fail = true;
      final en = englishCopy();
      final s = fresh(
        loader: (_) async {
          if (fail) throw StateError('offline');
          Content.I = en;
        },
      )..langPref = 'ru';
      await s.load();
      var notified = 0;
      s.addListener(() => notified++);

      expect(await s.pickLang('en'), isFalse);
      expect(p.calls, ['en', 'ru']);
      expect(p.getSys(), 'ru');
      expect(s.langPref, 'ru');
      expect(s.langSync, isFalse);
      expect(lang, 'ru');
      expect(s.c, same(ru));
      expect(Content.I, same(ru));
      expect(s.langFailed, 'en');
      expect(s.langBusy, isFalse);
      expect(notified, greaterThan(0));

      // Retry after a failure succeeds and clears the error.
      fail = false;
      expect(await s.pickLang('en'), isTrue);
      expect(p.calls, ['en', 'ru', 'en']);
      expect(p.getSys(), 'en');
      expect(s.langPref, 'en');
      expect(s.langSync, isTrue);
      expect(lang, 'en');
      expect(s.c, same(en));
      expect(s.langFailed, isNull);
      expect(s.langBusy, isFalse);
    });

    test('applyLang после импорта с другим языком: сбой не меняет язык, повтор применяет', () async {
      var fail = true;
      final en = englishCopy();
      var loads = 0;
      final s = fresh(
        loader: (_) async {
          loads++;
          if (fail) throw StateError('offline');
          Content.I = en;
        },
      )..langPref = 'ru';
      await s.load();
      final backup = jsonEncode({...s.toJson(), 'lang': 'en'});
      s.importJson(backup);
      expect(s.langPref, 'en');
      expect(lang, 'ru');

      expect(await s.applyLang(), isFalse);
      expect(s.langPref, 'en');
      expect(lang, 'ru');
      expect(s.c, same(ru));
      expect(s.langFailed, 'en');
      expect(s.langBusy, isFalse);
      expect(loads, 1);

      fail = false;
      expect(await s.applyLang(), isTrue);
      expect(lang, 'en');
      expect(s.langPref, 'en');
      expect(s.c, same(en));
      expect(s.langFailed, isNull);
      expect(loads, 2);

      // The language already matches: nothing is loaded again.
      expect(await s.applyLang(), isTrue);
      expect(loads, 2);
    });

    test('syncLang при сбое оставляет прежний язык и помечает ошибку для настроек', () async {
      final p = phone();
      final s = fresh(loader: (_) async => throw StateError('offline'))
        ..langPref = 'ru'
        ..langSync = true;
      await s.load();
      p.setSys('en');

      expect(await s.syncLang(), isFalse);
      expect(p.calls, isEmpty);
      expect(s.langPref, 'ru');
      expect(lang, 'ru');
      expect(s.c, same(ru));
      expect(s.langFailed, 'en');
      expect(s.langBusy, isFalse);
      expect(Content.I, same(ru));
    });
  });

  Future<void> open(WidgetTester t, Widget w, {double text = 2, Size size = const Size(360, 740)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  testWidgets('настройки: ожидание языка, ошибка с повтором и успешное переключение', (t) async {
    final gate = Completer<void>();
    final en = englishCopy();
    var fail = true;
    var loads = 0;
    final s = fresh(
      loader: (_) async {
        loads++;
        await gate.future;
        if (fail) throw StateError('offline');
        Content.I = en;
      },
    )..langPref = 'ru';
    await s.load();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      ch,
      (c) async => c.method == 'setLang' ? false : null,
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    await open(t, const SettingsScreen());
    final langGroup = find.byWidgetPredicate(
      (w) => w is Group<String> && w.options.containsKey('en'),
      skipOffstage: false,
    );

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('English'), 200, scrollable: vertical);
    await settle(t);
    expect(find.text('Настройки'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(find.text('English'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(loads, 1);
    expect(s.langBusy, isTrue);
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsOneWidget);
    expect(find.text(langLoadingText, skipOffstage: false), findsOneWidget);
    expect(t.widget<Group<String>>(langGroup).enabled, isFalse);
    expect(t.widget<Group<String>>(langGroup).value, 'ru');

    // A second tap on another option while pending does nothing.
    await t.tap(find.text('Русский'), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 20));
    expect(loads, 1);
    expect(lang, 'ru');
    expect(find.text('Настройки'), findsOneWidget);

    gate.complete();
    await settle(t);
    expect(s.langBusy, isFalse);
    expect(s.langFailed, 'en');
    expect(lang, 'ru');
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
    expect(t.widget<Group<String>>(langGroup).enabled, isTrue);
    expect(t.widget<Group<String>>(langGroup).value, 'ru');
    await t.scrollUntilVisible(find.text(langLoadErrorText), 100, scrollable: vertical);
    await settle(t);
    expect(find.text(langLoadErrorText), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    final retry = find.ancestor(of: find.text('Повторить'), matching: find.byType(OutlinedButton));
    expect(retry, findsOneWidget);
    expect(t.getSize(retry).height, greaterThanOrEqualTo(48));
    expect(t.getSize(retry).width, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    fail = false;
    await t.tap(retry);
    await settle(t);
    expect(loads, 2);
    expect(s.langFailed, isNull);
    expect(s.langBusy, isFalse);
    expect(lang, 'en');
    expect(s.langPref, 'en');
    expect(s.c, same(en));
    expect(find.text('Same as system', skipOffstage: false), findsOneWidget);
    expect(find.text('Как в системе', skipOffstage: false), findsNothing);
    expect(t.widget<Group<String>>(langGroup).value, 'en');
    expect(find.text(langLoadErrorText, skipOffstage: false), findsNothing);
    expect(find.text('Повторить', skipOffstage: false), findsNothing);
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('знакомство: переключатель языка показывает ожидание, сообщает о сбое и повторяет', (t) async {
    final gate = Completer<void>();
    final en = englishCopy();
    var fail = true;
    var loads = 0;
    Store.I = fresh(
      loader: (_) async {
        loads++;
        await gate.future;
        if (fail) throw StateError('offline');
        Content.I = en;
      },
    )..onboarded = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      ch,
      (c) async => c.method == 'setLang' ? false : null,
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(const OporaApp());
    await settle(t);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
    final toggle = find.ancestor(of: find.text('English'), matching: find.byType(TextButton));
    expect(t.widget<TextButton>(toggle).onPressed, isNotNull);

    await t.tap(find.text('English'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(loads, 1);
    expect(Store.I.langBusy, isTrue);
    expect(t.widget<TextButton>(toggle).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(lang, 'ru');

    gate.complete();
    await settle(t);
    expect(Store.I.langBusy, isFalse);
    expect(Store.I.langFailed, 'en');
    expect(lang, 'ru');
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
    expect(find.text(langLoadErrorText), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'Повторить'), findsOneWidget);
    expect(t.widget<TextButton>(toggle).onPressed, isNotNull);
    expect(t.takeException(), isNull);

    fail = false;
    await t.tap(find.widgetWithText(SnackBarAction, 'Повторить'));
    await settle(t);
    expect(loads, 2);
    expect(lang, 'en');
    expect(Store.I.langPref, 'en');
    expect(Store.I.langFailed, isNull);
    expect(Store.I.langBusy, isFalse);
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
