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
import 'package:opora/screens/reminders.dart';
import 'package:opora/screens/routines.dart';
import 'package:opora/screens/today.dart';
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
    setLang('ru');
    untranslated.clear();
    Store.onWorkout = null;
  });

  tearDown(() {
    Store.onWorkout = null;
  });

  const ch = MethodChannel('opora/host');
  const warning = 'Разрешение на уведомления отключено. Напоминания не придут, пока вы его не включите.';
  const open = 'Открыть настройки уведомлений';
  const openFailed = 'Открыть настройки уведомлений не удалось';

  Store fresh() => Store(c)
    ..onboarded = true
    ..seen = appVersion
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1);

  Future<void> openScreen(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: w));
    await settle(t);
  }

  test('notifyResult: запрет уведомлений живёт только в памяти и не будит лишних слушателей', () async {
    final s = Store.I = fresh();
    await s.load();
    var notified = 0;
    s.addListener(() => notified++);

    s.notifyResult(false);
    expect(s.notifyBlocked, isTrue);
    expect(notified, 1);

    s.notifyResult(false);
    expect(notified, 1);

    s.notifyResult(true);
    expect(s.notifyBlocked, isFalse);
    expect(notified, 2);

    s.notifyResult(false);
    s.changed();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
    expect(saved.contains('notifyBlocked'), isFalse);
    expect(saved.contains('"breaks"'), isTrue);

    final restored = Store(c);
    await restored.load();
    expect(restored.notifyBlocked, isFalse);
  });

  test('recheckNotify сверяется с системой только на Android и обновляет баннер', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var allowed = false, calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'notify') {
        calls++;
        return allowed;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );

    final s = Store.I = fresh();
    await s.load();
    await s.recheckNotify();
    expect(calls, 0);
    expect(s.notifyBlocked, isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await s.recheckNotify();
    expect(calls, 1);
    expect(s.notifyBlocked, isTrue);

    // Повторная проверка с тем же ответом не рассылает лишних уведомлений.
    var notified = 0;
    s.addListener(() => notified++);
    await s.recheckNotify();
    expect(calls, 2);
    expect(notified, 0);

    allowed = true;
    await s.recheckNotify();
    expect(calls, 3);
    expect(s.notifyBlocked, isFalse);
    expect(notified, 1);
  });

  test('hasReminders видит перерывы, повторную проверку и свои комплексы', () async {
    final s = Store.I = fresh();
    await s.load();
    expect(s.hasReminders, isFalse);

    s.breaks.on = true;
    expect(s.hasReminders, isTrue);

    s.breaks.on = false;
    final r = s.addRoutine('Осанка и шея', [RoutineItem(c.exercises.keys.first, 1, 10, 5)]);
    expect(s.hasReminders, isFalse);

    // Комплекс напоминает о себе только с днями и временем одновременно.
    r.days = {DateTime.now().weekday};
    expect(s.hasReminders, isFalse);

    r.days = {};
    r.time = 19 * 60;
    expect(s.hasReminders, isFalse);

    r.days = {DateTime.now().weekday};
    expect(s.hasReminders, isTrue);

    // Повторная проверка без прошлой проверки не даёт напоминания.
    r.days = {};
    r.time = null;
    expect(s.hasReminders, isFalse);
    s.retest = true;
    expect(s.hasReminders, isFalse);

    final quick = c.tests.values.firstWhere((t) => t.quick);
    s.tests.add(TestResult(quick.id, DateTime.now(), 10, null, false));
    expect(s.hasReminders, isTrue);

    s.retest = false;
    expect(s.hasReminders, isFalse);
  });

  test('Host.notifyAllowed и openNotify: неизвестный ответ платформы и не-Android', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(await Host.notifyAllowed(), isTrue);
    expect(await Host.openNotify(), isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    // Канал молчит (нет обработчика): запрет не выдумываем, открыть настройки не удалось.
    expect(await Host.notifyAllowed(), isTrue);
    expect(await Host.openNotify(), isFalse);

    // Обработчик вернул null (метод неизвестен): то же самое.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async => null);
    expect(await Host.notifyAllowed(), isTrue);
    expect(await Host.openNotify(), isFalse);

    // Обработчик упал: ошибка платформы тоже не превращается в ложное предупреждение.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      ch,
      (m) async => throw PlatformException(code: 'boom'),
    );
    expect(await Host.notifyAllowed(), isTrue);
    expect(await Host.openNotify(), isFalse);
  });

  test('recheckNotify: молчание платформы снимает запрет, а не ставит его', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );

    final s = Store.I = fresh();
    await s.load();
    s.notifyResult(false);
    expect(s.notifyBlocked, isTrue);

    await s.recheckNotify();
    expect(s.notifyBlocked, isFalse);
  });

  testWidgets('напоминания: предупреждение с кнопкой ≥ 48dp и тост при ошибке открытия', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var opened = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'notify':
          return false;
        case 'notifyOpen':
          opened++;
          return false;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh()..breaks.on = true;
    await s.load();
    await openScreen(t, const RemindersScreen());

    expect(find.text(warning), findsOneWidget);
    expect(find.byType(NotifyBlockedBanner), findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, open);
    expect(button, findsOneWidget);
    final size = t.getSize(button);
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    await t.tap(button);
    await settle(t);
    expect(opened, 1);
    expect(find.text(openFailed), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: возврат разрешения скрывает предупреждение', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var allowed = false, opened = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'notify':
          return allowed;
        case 'notifyOpen':
          opened++;
          return true;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh()..breaks.on = true;
    await s.load();
    await openScreen(t, const RemindersScreen());
    expect(find.text(warning), findsOneWidget);
    expect(find.byType(NotifyBlockedBanner), findsOneWidget);

    await t.tap(find.widgetWithText(OutlinedButton, open));
    await settle(t);
    expect(opened, 1);
    expect(find.text(openFailed), findsNothing);

    allowed = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t);
    expect(find.text(warning), findsNothing);
    expect(find.widgetWithText(OutlinedButton, open), findsNothing);
    expect(s.notifyBlocked, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: без настроенных напоминаний предупреждение не показывается', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'notify') return false;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh();
    await s.load();
    await openScreen(t, const RemindersScreen());
    expect(s.notifyBlocked, isTrue);
    expect(find.text(warning), findsNothing);
    expect(find.byType(NotifyBlockedBanner), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('сегодня: предупреждение только при напоминаниях и снимается после разрешения', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var opened = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'notify':
          return false;
        case 'notifyOpen':
          opened++;
          return true;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh()..breaks.on = true;
    await s.load();
    await s.recheckNotify();
    await openScreen(t, ListenableBuilder(listenable: s, builder: (_, _) => TodayScreen()));

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    final warningFinder = find.text(warning);
    await t.scrollUntilVisible(warningFinder, 200, scrollable: vertical);
    await settle(t);
    expect(warningFinder, findsOneWidget);
    expect(find.byType(NotifyBlockedBanner), findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, open);
    final size = t.getSize(button);
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    await t.tap(button);
    await settle(t);
    expect(opened, 1);
    expect(find.text(openFailed), findsNothing);

    s.notifyResult(true);
    await settle(t);
    expect(find.text(warning), findsNothing);
    expect(find.byType(NotifyBlockedBanner), findsNothing);

    // Запрет остался, но напоминание выключили: баннер не нужен.
    s.breaks.on = false;
    s.notifyResult(false);
    await settle(t);
    expect(find.text(warning), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: английские строки предупреждения без кириллицы и без переполнений', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'notify') return false;
      if (m.method == 'notifyOpen') return false;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    setLang('en');
    untranslated.clear();
    final s = Store.I = fresh()..breaks.on = true;
    await s.load();
    await openScreen(t, const RemindersScreen());

    const enWarning = 'Notification permission is off. Reminders will not arrive until you turn it on.';
    const enOpen = 'Open notification settings';
    expect(find.text(enWarning), findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, enOpen);
    expect(button, findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(button);
    await settle(t);
    expect(find.text('Could not open notification settings'), findsOneWidget);
    expect(untranslated, isEmpty);
    final cyr = RegExp('[А-Яа-яЁё]');
    final bad = [
      for (final e in find.byType(RichText).evaluate())
        if (cyr.hasMatch((e.widget as RichText).text.toPlainText())) (e.widget as RichText).text.toPlainText(),
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
    expect(t.takeException(), isNull);
  });

  testWidgets('напоминания: отказ в разрешении при включении перерыва сразу показывает предупреждение', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var asks = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'notify':
          return true;
        case 'askNotify':
          asks++;
          return false;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh();
    await s.load();
    final r = s.addRoutine('Осанка и шея', [RoutineItem(c.exercises.keys.first, 1, 10, 5)])
      ..days = {1, 4}
      ..time = 19 * 60;
    expect(r.days.isNotEmpty && r.time != null, isTrue);
    await openScreen(t, const RemindersScreen());
    expect(s.hasReminders, isTrue);
    expect(s.notifyBlocked, isFalse);
    expect(find.byType(NotifyBlockedBanner), findsNothing);

    await t.tap(find.text('Перерывы от сидения'));
    await settle(t);
    expect(asks, 1);
    expect(s.breaks.on, isFalse);
    expect(s.notifyBlocked, isTrue);
    expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);
    expect(find.text(warning), findsOneWidget);
    expect(find.byType(NotifyBlockedBanner), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, open), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('комплекс: отказ в разрешении при включении напоминания запоминается для баннера', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var asks = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      switch (m.method) {
        case 'notify':
          return true;
        case 'askNotify':
          asks++;
          return false;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh();
    await s.load();
    final r = s.addRoutine('Осанка и шея', [RoutineItem(c.exercises.keys.first, 1, 10, 5)])..days = {1, 4};
    await openScreen(t, RoutineScreen(r));
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await t.scrollUntilVisible(find.text('Напоминать'), 300, scrollable: down.first);
    await settle(t);

    await t.tap(find.text('Напоминать'));
    await t.pump();
    expect(find.text('Готово'), findsOneWidget);
    await t.tap(find.text('Готово'));
    await settle(t);

    expect(asks, 1);
    expect(r.time, isNull);
    expect(s.notifyBlocked, isTrue);
    expect(find.text('Уведомления запрещены. Разрешите их в настройках телефона.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('вне Android предупреждение о разрешении не показывается даже при выставленном флаге', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var calls = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (m) async {
      if (m.method == 'notify') {
        calls++;
        return false;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));

    final s = Store.I = fresh()..breaks.on = true;
    await s.load();
    s.notifyResult(false);
    expect(s.notifyBlocked, isTrue);
    await openScreen(t, const RemindersScreen());
    expect(calls, 0);
    expect(s.notifyBlocked, isTrue);
    expect(find.byType(NotifyBlockedBanner), findsNothing);
    expect(find.text(warning), findsNothing);

    await openScreen(t, TodayScreen());
    expect(find.byType(NotifyBlockedBanner), findsNothing);
    expect(find.text(warning), findsNothing);
    expect(t.takeException(), isNull);
  });
}
