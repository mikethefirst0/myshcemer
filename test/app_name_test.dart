import 'dart:async';
import 'dart:io';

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

  /// A phone whose launcher label updates can be held, failed and retried.
  List<String> phone({List<Completer<void>> gates = const [], bool Function()? fail}) {
    final calls = <String>[];
    final shouldFail = fail ?? () => false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
      if (c.method == 'name') {
        calls.add(c.arguments as String);
        final i = calls.length - 1;
        if (i < gates.length) await gates[i].future;
        if (shouldFail()) throw PlatformException(code: 'name', message: 'launcher label failed');
        return null;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    return calls;
  }

  Store fresh() => Store.I = Store(ru)
    ..saveFailed = false
    ..onboarded = true
    ..seen = appVersion
    ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1);

  group('название приложения: ожидание, откат и повтор', () {
    test('pickName ждёт платформу и не запускает смену повторно', () async {
      final gate = Completer<void>();
      final calls = phone(gates: [gate]);
      final s = fresh();
      await s.load();
      var notified = 0;
      s.addListener(() => notified++);

      final first = s.pickName('muscle');
      await Future<void>.delayed(Duration.zero);
      expect(s.nameBusy, isTrue);
      expect(s.nameFailed, isNull);
      expect(s.name, 'sys');
      expect(calls, ['muscle']);
      expect(notified, greaterThan(0));

      // A second choice while the first one is pending is ignored.
      expect(await s.pickName('strong'), isFalse);
      expect(calls, ['muscle']);
      expect(s.nameBusy, isTrue);
      expect(s.name, 'sys');

      gate.complete();
      expect(await first, isTrue);
      expect(s.nameBusy, isFalse);
      expect(s.nameFailed, isNull);
      expect(s.name, 'muscle');

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
      expect(saved.contains('"name":"muscle"'), isTrue);
      expect(saved.contains('nameBusy'), isFalse);
      expect(saved.contains('nameFailed'), isFalse);

      // Choosing the active name again does not call the platform.
      expect(await s.pickName('muscle'), isTrue);
      expect(calls, ['muscle']);
    });

    test('pickName при сбое оставляет прежнее название, повтор применяет новое', () async {
      var fail = true;
      final calls = phone(fail: () => fail);
      final s = fresh();
      await s.load();
      var notified = 0;
      s.addListener(() => notified++);

      expect(await s.pickName('strong'), isFalse);
      expect(calls, ['strong']);
      expect(s.name, 'sys');
      expect(s.nameFailed, 'strong');
      expect(s.nameBusy, isFalse);
      expect(notified, greaterThan(0));

      // A failed change is not written to storage.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final failedSave = (await SharedPreferences.getInstance()).getString('opora_v1');
      expect(failedSave == null || !failedSave.contains('"name":"strong"'), isTrue);

      // Retrying the failed choice succeeds and clears the error.
      fail = false;
      expect(await s.pickName(s.nameFailed!), isTrue);
      expect(calls, ['strong', 'strong']);
      expect(s.name, 'strong');
      expect(s.nameFailed, isNull);
      expect(s.nameBusy, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
      expect(saved.contains('"name":"strong"'), isTrue);
      expect(saved.contains('nameFailed'), isFalse);
    });

    test('новая попытка после сбоя заменяет сохранённую ошибку', () async {
      var fail = true;
      final calls = phone(fail: () => fail);
      final s = fresh();
      await s.load();

      expect(await s.pickName('strong'), isFalse);
      expect(s.nameFailed, 'strong');
      expect(await s.pickName('myo'), isFalse);
      expect(calls, ['strong', 'myo']);
      expect(s.name, 'sys');
      expect(s.nameFailed, 'myo');
      expect(s.nameBusy, isFalse);

      fail = false;
      expect(await s.pickName('myo'), isTrue);
      expect(s.name, 'myo');
      expect(s.nameFailed, isNull);
    });

    test('строки названия переведены на английский', () {
      setLang('en');
      expect(tr(nameLoadingText), 'Changing the name…');
      expect(tr(nameErrorText), 'Could not change the name. The label under the icon stays the same.');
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

  testWidgets('настройки: смена названия ждёт платформу, откатывается при сбое и повторяется', (t) async {
    final gates = [Completer<void>(), Completer<void>()];
    var fail = true;
    final calls = phone(gates: gates, fail: () => fail);
    final s = fresh();
    await s.load();
    await open(t, const SettingsScreen());

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
    );
    await t.scrollUntilVisible(find.text('Название приложения'), 200, scrollable: vertical);
    await settle(t);
    expect(find.text('Название приложения'), findsOneWidget);
    await t.scrollUntilVisible(find.text('MuscleScout'), 100, scrollable: vertical);
    await settle(t);
    expect(t.takeException(), isNull);
    final namePick = find.byWidgetPredicate(
      (w) => w is Pick<String> && w.options.containsKey('strong'),
      skipOffstage: false,
    );
    expect(t.widget<Pick<String>>(namePick).enabled, isTrue);
    expect(t.widget<Pick<String>>(namePick).value, 'sys');

    await t.tap(find.text('MuscleScout'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(calls, ['muscle']);
    expect(s.nameBusy, isTrue);
    expect(s.name, 'sys');
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsOneWidget);
    expect(find.text(nameLoadingText, skipOffstage: false), findsOneWidget);
    expect(t.widget<Pick<String>>(namePick).enabled, isFalse);
    expect(t.widget<Pick<String>>(namePick).value, 'sys');

    // A second tap on another option while pending does nothing.
    await t.tap(find.text('StrongSpot'), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 20));
    expect(calls, ['muscle']);
    expect(s.name, 'sys');
    expect(find.text(nameErrorText, skipOffstage: false), findsNothing);

    gates[0].complete();
    await settle(t);
    expect(s.nameBusy, isFalse);
    expect(s.nameFailed, 'muscle');
    expect(s.name, 'sys');
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
    expect(t.widget<Pick<String>>(namePick).enabled, isTrue);
    expect(t.widget<Pick<String>>(namePick).value, 'sys');
    await t.scrollUntilVisible(find.text(nameErrorText), 100, scrollable: vertical);
    await settle(t);
    expect(find.text(nameErrorText), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    final retry = find.ancestor(of: find.text('Повторить'), matching: find.byType(OutlinedButton));
    expect(retry, findsOneWidget);
    expect(t.getSize(retry).height, greaterThanOrEqualTo(48));
    expect(t.getSize(retry).width, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);

    fail = false;
    await t.tap(retry);
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(calls, ['muscle', 'muscle']);
    expect(s.nameBusy, isTrue);
    expect(s.name, 'sys');
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsOneWidget);
    expect(find.text(nameLoadingText, skipOffstage: false), findsOneWidget);
    expect(find.text(nameErrorText, skipOffstage: false), findsNothing);
    expect(find.text('Повторить', skipOffstage: false), findsNothing);
    expect(t.widget<Pick<String>>(namePick).enabled, isFalse);

    gates[1].complete();
    await settle(t);
    expect(s.nameBusy, isFalse);
    expect(s.nameFailed, isNull);
    expect(s.name, 'muscle');
    expect(t.widget<Pick<String>>(namePick).enabled, isTrue);
    expect(t.widget<Pick<String>>(namePick).value, 'muscle');
    expect(find.text(nameErrorText, skipOffstage: false), findsNothing);
    expect(find.text('Повторить', skipOffstage: false), findsNothing);
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
    await t.pump(const Duration(milliseconds: 50));
    final saved = (await SharedPreferences.getInstance()).getString('opora_v1')!;
    expect(saved.contains('"name":"muscle"'), isTrue);
    expect(t.takeException(), isNull);
  });
}
