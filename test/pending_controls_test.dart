import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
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

  Future<void> open(WidgetTester t, Widget w, {double text = 1}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  const ch = MethodChannel('opora/host');
  Finder voiceButton(String tip) => find.byWidgetPredicate((w) => w is IconButton && w.tooltip == tip);
  final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);

  testWidgets('напоминание комплекса: ожидание разрешения и защита от повторного нажатия', (t) async {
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

    final s = Store.I;
    final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList())..days = {1, 4};
    await open(t, RoutineScreen(r), text: 2);
    await t.scrollUntilVisible(find.text('Напоминать'), 120, scrollable: down.first);
    await settle(t);

    await t.tap(find.text('Напоминать'));
    await t.pump();
    expect(find.text('Готово'), findsOneWidget);
    expect(asks, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await t.tap(find.text('Готово'));
    await settle(t);
    expect(asks, 1);
    final tile = find.widgetWithText(SwitchListTile, 'Напоминать');
    expect(t.widget<SwitchListTile>(tile).onChanged, isNull);
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(r.time, isNull);

    // Повторное нажатие, пока идёт ожидание, не запускает второй запрос.
    await t.tap(find.text('Напоминать'), warnIfMissed: false);
    await settle(t, 2);
    expect(asks, 1);

    reply.complete(true);
    await settle(t);
    expect(r.time, 19 * 60);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final on = find.widgetWithText(SwitchListTile, 'Напомним в 19:00');
    expect(t.widget<SwitchListTile>(on).value, isTrue);
    expect(t.widget<SwitchListTile>(on).onChanged, isNotNull);

    // Выключение синхронное: без второго запроса разрешения и без ожидания.
    await t.tap(find.text('Напомним в 19:00'));
    await t.pump();
    expect(r.time, isNull);
    expect(asks, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Напоминать')).onChanged, isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминание комплекса: отмена и запрет уведомлений возвращают переключатель', (t) async {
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

    final s = Store.I;
    final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList())..days = {1, 4};
    await open(t, RoutineScreen(r), text: 2);
    await t.scrollUntilVisible(find.text('Напоминать'), 120, scrollable: down.first);
    await settle(t);

    await t.tap(find.text('Напоминать'));
    await t.pump();
    await t.tap(find.text('Отмена'));
    await settle(t);
    expect(asks, 0);
    expect(r.time, isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Напоминать')).onChanged, isNotNull);

    await t.tap(find.text('Напоминать'));
    await t.pump();
    await t.tap(find.text('Готово'));
    await settle(t);
    expect(asks, 1);
    expect(r.time, isNull);
    expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final tile = find.widgetWithText(SwitchListTile, 'Напоминать');
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNotNull);

    // После отказа тот же переключатель снова спрашивает разрешение.
    await t.tap(find.text('Напоминать'));
    await t.pump();
    await t.tap(find.text('Готово'));
    await settle(t);
    expect(asks, 2);
    expect(r.time, isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('голос в плеере: ожидание движка и защита от повторного нажатия', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final reply = Completer<bool?>();
    var calls = 0, hushes = 0;
    final said = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'voice':
          calls++;
          return reply.future;
        case 'hush':
          hushes++;
          return null;
        case 'say':
          said.add((m.arguments as List).first as String);
          return null;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I;
    final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList());
    final items = s.planner.plan(r);
    await open(t, Player(items: items, title: r.name, kind: 'own', routine: r), text: 2);
    expect(s.voice, isFalse);
    expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);

    await t.tap(voiceButton('Включить голос'));
    await t.pump();
    expect(calls, 1);
    expect(t.widget<IconButton>(voiceButton('Включить голос')).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(s.voice, isFalse);

    // Повторное нажатие, пока идёт ожидание, не запускает второй запрос.
    await t.tap(voiceButton('Включить голос'), warnIfMissed: false);
    await t.pump();
    expect(calls, 1);

    reply.complete(true);
    await settle(t);
    expect(calls, 1);
    expect(s.voice, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
    expect(voiceButton('Включить голос'), findsNothing);
    expect(voiceButton('Выключить голос'), findsOneWidget);
    expect(said, isNotEmpty);
    expect(said.first, startsWith('${items.first.ex.name}.'));

    // Выключение синхронное: не ждёт движок и не показывает ожидание.
    await t.tap(voiceButton('Выключить голос'));
    await t.pump();
    expect(s.voice, isFalse);
    expect(calls, 1);
    expect(hushes, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('голос в плеере: отказ движка объясняется и кнопку можно нажать снова', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var calls = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'voice') {
        calls++;
        return calls > 1;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I;
    final r = s.addRoutine('Осанка и шея', s.planner.build(goals[2], 20).map(routineItem).toList());
    final items = s.planner.plan(r);
    await open(t, Player(items: items, title: r.name, kind: 'own', routine: r), text: 2);

    await t.tap(voiceButton('Включить голос'));
    await settle(t);
    expect(calls, 1);
    expect(s.voice, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(noVoice), findsOneWidget);
    expect(t.widget<IconButton>(voiceButton('Включить голос')).onPressed, isNotNull);

    await t.tap(voiceButton('Включить голос'));
    await settle(t);
    expect(calls, 2);
    expect(s.voice, isTrue);
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
