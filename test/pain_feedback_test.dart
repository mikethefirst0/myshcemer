import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/pain.dart';
import 'package:opora/logic/planner.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/pain.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/screens/test_run.dart';
import 'package:opora/theme.dart';
import 'package:opora/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(() async {
    Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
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
  });

  final down = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

  Future<void> reveal(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(f, 180, scrollable: down.first);
    }
    await t.ensureVisible(f.first);
    await settle(t);
  }

  Future<void> pumpScreen(WidgetTester t, Widget home, {double text = 1}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    Store.I = Store(Content.I)..saveFailed = false;
    await Store.I.load();
    Store.I.profile = Profile(birthYear: DateTime.now().year - 30, level: 1);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: home));
    await settle(t);
  }

  Finder sheetButton(String label) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(FilledButton, label));

  test('maps every content muscle to a diary pain zone', () {
    for (final id in Content.I.muscles.keys) {
      expect(painZoneForMuscles([id]), isNotNull, reason: id);
    }
    expect(painZoneForMuscles(const []), isNull);
    expect(painZoneForMuscles(const ['unknown']), isNull);
  });

  test('suggests exercise and test zones from content', () {
    final c = Content.I;
    expect(painZoneForExercise(c.exercises['squat']!), 'knee');
    expect(painZoneForExercise(c.exercises['chin_tuck']!), 'neck');
    expect(painZoneForExercise(c.exercises['calf_raise']!), 'heel');
    expect(painZoneForTest(c.tests['t_dnf']!), 'neck');
  });

  test('prefers an exercise restriction over its muscles', () {
    final c = Content.I;
    expect(painZoneForExercise(c.exercises['wall_slide']!), 'shoulder');
    expect(painZoneForExercise(c.exercises['prone_ext']!), 'back');
    expect(painZoneForExercise(c.exercises['pelvic_floor']!), 'groin');
  });

  testWidgets('player pain feedback records a diary note and slows the plan', (t) async {
    final ex = Content.I.exercises['chin_tuck']!;
    await pumpScreen(t, Player(items: [PlanItem(ex, 1, 8, 'test')], title: 'Проверка', kind: 'single'));

    await reveal(t, find.text('Подход сделан'));
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    expect(find.text('Как прошло?'), findsOneWidget);

    await reveal(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);

    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(ex.name)), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Шея')).selected, isTrue);
    expect(find.text('4 из 10'), findsOneWidget);

    await reveal(t, sheetButton('Сохранить'));
    expect(t.getSize(sheetButton('Сохранить')).height, greaterThanOrEqualTo(48));
    await t.tap(sheetButton('Сохранить'));
    await settle(t);

    expect(find.text('Тренировка записана'), findsOneWidget);
    expect(Store.I.pains.single.zone, 'neck');
    expect(Store.I.pains.single.level, 4);
    expect(Store.I.pain['neck']!.state, PainState.reduce);
    expect(Store.I.workouts.single.items.single.feedback, 'pain');

    expect(find.text('Вернуть'), findsOneWidget);
    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.pains, isEmpty);
    expect(Store.I.workouts.single.items.single.feedback, 'pain');
    expect(t.takeException(), isNull);
  });

  testWidgets('player pain sheet keeps a higher level recorded today', (t) async {
    final ex = Content.I.exercises['chin_tuck']!;
    await pumpScreen(t, Player(items: [PlanItem(ex, 1, 8, 'test')], title: 'Проверка', kind: 'single'));
    Store.I.setPain('neck', 7, DateTime.now());
    await settle(t);

    await reveal(t, find.text('Подход сделан'));
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await reveal(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);

    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(find.text('7 из 10'), findsOneWidget);

    await reveal(t, sheetButton('Сохранить'));
    await t.tap(sheetButton('Сохранить'));
    await settle(t);

    expect(Store.I.pains.single.level, 7);
    expect(Store.I.pains.single.zone, 'neck');
    expect(Store.I.pain['neck']!.state, PainState.stop);
    expect(Store.I.workouts.single.items.single.feedback, 'pain');
    expect(t.takeException(), isNull);
  });

  testWidgets('repeated pain taps in the player open a single sheet', (t) async {
    final ex = Content.I.exercises['chin_tuck']!;
    await pumpScreen(t, Player(items: [PlanItem(ex, 1, 8, 'test')], title: 'Проверка', kind: 'single'));

    await reveal(t, find.text('Подход сделан'));
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await reveal(t, find.text('Было больно'));

    await t.tap(find.text('Было больно'));
    await t.tap(find.text('Было больно'), warnIfMissed: false);
    await settle(t);

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(t.widget<AppCard>(find.widgetWithText(AppCard, 'Было больно')).onTap, isNull);
    await reveal(t, sheetButton('Сохранить'));
    await t.tap(sheetButton('Сохранить'));
    await settle(t);

    expect(Store.I.pains, hasLength(1));
    expect(Store.I.workouts.single.items, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('dismissing the player pain sheet still records feedback at large text', (t) async {
    final ex = Content.I.exercises['chin_tuck']!;
    await pumpScreen(t, Player(items: [PlanItem(ex, 1, 8, 'test')], title: 'Проверка', kind: 'single'), text: 2);

    await reveal(t, find.text('Подход сделан'));
    await t.tap(find.text('Подход сделан'));
    await settle(t);
    await reveal(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);
    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Тренировка записана'), findsOneWidget);
    expect(Store.I.pains, isEmpty);
    expect(Store.I.workouts.single.items.single.feedback, 'pain');
    expect(t.takeException(), isNull);
  });

  testWidgets('painful test saves its result and a diary note', (t) async {
    final test = Content.I.tests['t_dnf']!;
    await pumpScreen(t, TestRun([test.id]), text: 2);

    await reveal(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);
    await reveal(t, find.widgetWithText(FilledButton, 'Сохранить'));
    await t.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await settle(t);

    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(test.name)), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Шея')).selected, isTrue);
    expect(find.text('4 из 10'), findsOneWidget);
    expect(t.takeException(), isNull);

    await reveal(t, sheetButton('Сохранить'));
    expect(t.getSize(sheetButton('Сохранить')).height, greaterThanOrEqualTo(48));
    await t.tap(sheetButton('Сохранить'));
    await settle(t);

    expect(Store.I.tests.single.test, test.id);
    expect(Store.I.tests.single.pain, isTrue);
    expect(Store.I.pains.single.zone, 'neck');
    expect(Store.I.pains.single.level, 4);
    expect(find.text('Вернуть'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.pains, isEmpty);
    expect(Store.I.tests.single.test, test.id);
    expect(t.takeException(), isNull);
  });

  testWidgets('repeated save taps in a painful test open a single sheet', (t) async {
    final test = Content.I.tests['t_dnf']!;
    await pumpScreen(t, TestRun([test.id]));

    await reveal(t, find.text('Было больно'));
    await t.tap(find.text('Было больно'));
    await settle(t);
    await reveal(t, find.widgetWithText(FilledButton, 'Сохранить'));

    await t.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await t.tap(find.widgetWithText(FilledButton, 'Сохранить'), warnIfMissed: false);
    await settle(t);

    expect(find.byType(BottomSheet), findsOneWidget);
    final save = find.descendant(of: find.byType(TestRun), matching: find.widgetWithText(FilledButton, 'Сохранить'));
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await reveal(t, sheetButton('Сохранить'));
    await t.tap(sheetButton('Сохранить'));
    await settle(t);

    expect(Store.I.tests, hasLength(1));
    expect(Store.I.pains, hasLength(1));
    expect(find.text('Итог проверки'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('manual pain sheet falls back to the last known zone when notes are stale', (t) async {
    await pumpScreen(
      t,
      Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: FilledButton(onPressed: () => showPainSheet(c), child: const Text('open')),
          ),
        ),
      ),
    );
    Store.I.setPain('wrist', 4, DateTime.now().subtract(const Duration(days: 20)));
    await settle(t);

    await t.tap(find.text('open'));
    await settle(t);

    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Запястье')).selected, isTrue);
    expect(find.text('4 из 10'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('manual pain sheet opens on the last zone and level', (t) async {
    await pumpScreen(
      t,
      Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: FilledButton(onPressed: () => showPainSheet(c), child: const Text('open')),
          ),
        ),
      ),
    );
    Store.I.setPain('shoulder', 5, DateTime.now());
    await settle(t);

    await t.tap(find.text('open'));
    await settle(t);

    expect(find.text('Где болит и насколько'), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Плечо')).selected, isTrue);
    expect(find.text('5 из 10'), findsOneWidget);
    await reveal(t, sheetButton('Сохранить'));
    expect(t.getSize(sheetButton('Сохранить')).height, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);
  });
}
