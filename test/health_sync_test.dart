import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/screens/today.dart';
import 'package:opora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    Store.onWorkout = null;
  });

  tearDown(() {
    Store.onWorkout = null;
  });

  const ch = MethodChannel('opora/host');
  const message = 'Не удалось обновить Health Connect. Проверьте разрешение.';

  Store fresh() => Store(c)
    ..onboarded = true
    ..seen = appVersion
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1);

  test('healthResult: ошибка не попадает в копию и на диск', () async {
    final s = Store.I = fresh()..health = true;
    await s.load();
    var notified = 0;
    s.addListener(() => notified++);

    s.healthResult(false);
    expect(s.healthFailed, isTrue);
    expect(s.toJson().containsKey('healthFailed'), isFalse);
    s.healthResult(false);
    expect(notified, 1);

    s.changed();
    expect(notified, 2);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
    expect(saved.contains('healthFailed'), isFalse);
    expect(saved.contains('"health":true'), isTrue);

    final restored = Store(c);
    await restored.load();
    expect(restored.health, isTrue);
    expect(restored.healthFailed, isFalse);

    s.healthResult(true);
    expect(s.healthFailed, isFalse);
    expect(notified, 3);
  });

  test('recheckHealth выключает запись, если разрешение отозвано', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var status = 'on';
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'health') {
        calls++;
        return status;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );

    final s = Store.I = fresh()..health = true;
    await s.load();

    status = 'on';
    await s.recheckHealth();
    expect(calls, 1);
    expect(s.health, isTrue);
    expect(s.healthFailed, isFalse);

    s.healthResult(false);
    expect(s.healthFailed, isTrue);

    status = 'off';
    await s.recheckHealth();
    expect(calls, 2);
    expect(s.health, isFalse);
    expect(s.healthFailed, isFalse);

    // При выключенной записи доступ не запрашивается.
    await s.recheckHealth();
    expect(calls, 2);
  });

  test('импорт, отмена импорта и сброс убирают старую ошибку Health Connect', () async {
    final s = Store.I = fresh()..health = true;
    await s.load();
    s.healthResult(false);
    final backup = jsonEncode({...s.toJson(), 'health': true});

    s.importJson(backup);
    expect(s.health, isTrue);
    expect(s.healthFailed, isFalse);

    s.healthResult(false);
    expect(s.undoImport(), isTrue);
    expect(s.healthFailed, isFalse);

    s.healthResult(false);
    s.reset();
    expect(s.health, isFalse);
    expect(s.healthFailed, isFalse);
  });

  Future<void> open(WidgetTester t, Widget w, {double text = 1, Size size = const Size(360, 800)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  testWidgets('настройки: ошибка Health Connect объясняется, открывается система, выключение её убирает', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var opened = 0;
    var canOpen = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'healthOpen') {
        opened++;
        return canOpen;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh()
      ..health = true
      ..healthFailed = true;
    await s.load();
    await open(t, const SettingsScreen(), text: 2);

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final warning = find.text(message);
    await t.scrollUntilVisible(warning, 200, scrollable: vertical);
    await settle(t);
    expect(warning, findsOneWidget);
    final button = find.widgetWithText(TextButton, 'Открыть Health Connect');
    expect(button, findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(button);
    await settle(t);
    expect(opened, 1);
    expect(find.text('Health Connect открыть не удалось'), findsOneWidget);
    expect(t.takeException(), isNull);

    final tile = find.widgetWithText(SwitchListTile, 'Записывать тренировки');
    await t.dragUntilVisible(tile, vertical, const Offset(0, 200));
    await settle(t);
    await t.tap(tile);
    await settle(t);
    expect(s.health, isFalse);
    expect(s.healthFailed, isFalse);
    expect(find.text(message), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('сегодня: ошибка Health Connect видна с кнопкой, успешная запись её убирает', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'healthOpen') return true;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);

    final s = Store.I = fresh()
      ..health = true
      ..healthFailed = true;
    await s.load();
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: ListenableBuilder(listenable: s, builder: (_, _) => TodayScreen()),
      ),
    );
    await settle(t);

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final warning = find.text(message);
    await t.scrollUntilVisible(warning, 200, scrollable: vertical);
    await settle(t);
    expect(warning, findsOneWidget);
    final button = find.text('Открыть Health Connect');
    expect(button, findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(button);
    await settle(t);
    expect(find.text('Health Connect открыть не удалось'), findsNothing);

    s.healthResult(true);
    await settle(t);
    expect(find.text(message), findsNothing);
    expect(t.takeException(), isNull);
  });
}
