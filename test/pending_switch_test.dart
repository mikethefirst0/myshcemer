import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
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

void main() {
  late Content c;
  setUpAll(() async {
    c = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
    final b = File('assets/fonts/Golos.ttf').readAsBytesSync();
    await (FontLoader('Golos')..addFont(Future.value(ByteData.view(b.buffer)))).load();
    Stage.apply(palettes.first);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Store.I = Store(c)
      ..saveFailed = false
      ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
      ..onboarded = true;
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  const ch = MethodChannel('opora/host');

  testWidgets('Health Connect: ход ожидания и защита от повторного нажатия', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final reply = Completer<String?>();
    var calls = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'health') {
        calls++;
        return reply.future;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    await open(t, const SettingsScreen());
    final tile = find.widgetWithText(SwitchListTile, 'Записывать тренировки');
    await t.dragUntilVisible(tile, find.byType(Scrollable).first, const Offset(0, -200));
    await settle(t);

    await t.tap(tile);
    await t.pump();
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNull);
    expect(Store.I.health, isFalse);

    // Повторное нажатие, пока идёт ожидание, не запускает второй запрос.
    await t.tap(tile, warnIfMissed: false);
    await t.pump();
    expect(calls, 1);

    reply.complete('on');
    await settle(t);
    expect(Store.I.health, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNotNull);
    expect(find.text('Новые тренировки будут попадать в Health Connect'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Health Connect: отказ объясняется и переключатель можно нажать снова', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var allowed = false, allowNextAsk = false, asks = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'health':
          return allowed ? 'on' : 'off';
        case 'healthAsk':
          asks++;
          if (allowNextAsk) allowed = true;
          return allowed;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    await open(t, const SettingsScreen());
    final tile = find.widgetWithText(SwitchListTile, 'Записывать тренировки');
    await t.dragUntilVisible(tile, find.byType(Scrollable).first, const Offset(0, -200));
    await settle(t);

    await t.tap(tile);
    await settle(t);
    expect(asks, 1);
    expect(Store.I.health, isFalse);
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Разрешение не выдано. Его можно дать в настройках Health Connect'), findsOneWidget);

    // После выдачи разрешения тот же переключатель срабатывает со второго раза.
    allowNextAsk = true;
    await t.tap(tile);
    await settle(t);
    expect(asks, 2);
    expect(Store.I.health, isTrue);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(find.text('Новые тренировки будут попадать в Health Connect'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: ожидание разрешения на уведомления', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final reply = Completer<bool?>();
    var asks = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'askNotify') {
        asks++;
        return reply.future;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    await open(t, const RemindersScreen());
    final title = find.text('Перерывы от сидения');
    final tile = find.widgetWithText(SwitchListTile, 'Перерывы от сидения');
    await t.tap(title);
    await t.pump();
    expect(asks, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNull);
    expect(Store.I.breaks.on, isFalse);

    await t.tap(title, warnIfMissed: false);
    await t.pump();
    expect(asks, 1);

    reply.complete(true);
    await settle(t);
    expect(Store.I.breaks.on, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: запрет уведомлений оставляет переключатель выключенным', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var asks = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'askNotify') {
        asks++;
        return false;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    await open(t, const RemindersScreen());
    await t.tap(find.text('Перерывы от сидения'));
    await settle(t);
    expect(asks, 1);
    expect(Store.I.breaks.on, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);

    // Повторное нажатие после отказа снова спрашивает разрешение.
    await t.tap(find.text('Перерывы от сидения'));
    await settle(t);
    expect(asks, 2);
    expect(t.takeException(), isNull);
  });
}
