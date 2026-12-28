import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/active.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/screens/player.dart';
import 'package:opora/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Пишет снимки экрана в эту папку, если задана переменная SHOTS.
final shots = Platform.environment['SHOTS'];

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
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

  final boundary = GlobalKey();

  Future<Store> boot(WidgetTester t, {double text = 1, String language = 'ru'}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final s = Store.I = Store(Content.I);
    await s.load();
    s
      ..onboarded = true
      ..seen = appVersion
      ..langPref = language;
    setLang(language);
    await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
    await settle(t);
    return s;
  }

  /// Черновик: сделано done упражнений из двух, последняя отметка ago назад.
  Future<ActiveWorkout> keep(WidgetTester t, Store s, {int done = 1, Duration ago = Duration.zero}) async {
    final plan = s.todaySession.take(2).toList();
    final at = DateTime.now().subtract(ago);
    final a = ActiveWorkout(
      started: at.subtract(const Duration(minutes: 9)),
      at: at,
      title: 'Тренировка, неделя 1',
      kind: 'program',
      items: ActiveWorkout.itemsOf(plan, null),
      index: done,
      set: done == 0 ? 2 : 1,
      done: [for (final i in plan.take(done)) DoneExercise(i.ex.id, i.sets, i.target, 'easy')],
      rows: [for (var i = 0; i < done; i++) i],
      elapsed: 200,
      seconds: 180,
      kcal: 12,
    );
    s
      ..keepActive(a)
      ..changed();
    await settle(t);
    return a;
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final b = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await b.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.tap(find.text(text));
    await settle(t);
  }

  Future<void> close(WidgetTester t) => t.pumpWidget(const SizedBox());

  final primary = find.byWidgetPredicate((w) => w is FilledButton);

  testWidgets('без черновика карточки нет', (t) async {
    await boot(t);
    expect(find.text('Незаконченная тренировка'), findsNothing);
    await close(t);
  });

  testWidgets('карточка видна на первом экране и продолжает занятие', (t) async {
    final s = await boot(t);
    await keep(t, s);
    expect(find.text('Сделано 1 из 2'), findsOneWidget);
    // Один главный CTA, «Начать тренировку» уступает ему.
    expect(primary, findsOneWidget);
    expect(find.ancestor(of: find.text('Продолжить'), matching: primary), findsOneWidget);
    expect(t.getBottomLeft(find.text('Продолжить')).dy, lessThan(740));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await shot(t, 'resume_ru');
    await tap(t, 'Продолжить');
    expect(find.byType(Player), findsOneWidget);
    expect(find.text('2 из 2'), findsOneWidget);
    await close(t);
  });

  testWidgets('старый черновик только записывается', (t) async {
    final s = await boot(t);
    await keep(t, s, ago: const Duration(hours: 7));
    expect(find.text('Продолжить'), findsNothing);
    expect(find.ancestor(of: find.text('Начать тренировку'), matching: primary), findsOneWidget);
    await shot(t, 'expired_ru');
    await tap(t, 'Записать сделанное');
    expect(s.active, isNull);
    expect(s.workouts.single.items.length, 1);
    expect(find.text('Незаконченная тренировка'), findsNothing);
    expect(find.textContaining('Тренировка записана'), findsOneWidget);
    await close(t);
  });

  testWidgets('черновик без сделанных упражнений убирается и возвращается', (t) async {
    final s = await boot(t);
    final a = await keep(t, s, done: 0);
    expect(find.text('Записать сделанное'), findsNothing);
    await tap(t, 'Убрать');
    expect(s.active, isNull);
    expect(s.workouts, isEmpty);
    await tap(t, 'Вернуть');
    expect(s.active, same(a));
    expect(find.text('Сделано 0 из 2'), findsOneWidget);
    await close(t);
  });

  testWidgets('при красных флагах продолжение идёт через предупреждение, запись доступна', (t) async {
    final s = await boot(t);
    await keep(t, s);
    s
      ..redFlags = true
      ..changed();
    await settle(t);
    await tap(t, 'Продолжить');
    expect(find.text('Сначала к врачу'), findsOneWidget);
    expect(find.byType(Player), findsNothing);
    await tap(t, 'Закрыть');
    await tap(t, 'Записать сделанное');
    expect(s.workouts.length, 1);
    await close(t);
  });

  testWidgets('карточка появляется, если плеер закрыли переходом из виджета', (t) async {
    final s = await boot(t);
    await tap(t, 'Начать тренировку');
    await tap(t, 'Подход сделан');
    expect(s.active, isNotNull);
    openLink('@today');
    await settle(t);
    expect(find.byType(Player), findsNothing);
    expect(find.text('Незаконченная тренировка'), findsOneWidget);
    await close(t);
  });

  for (final (language, title, button) in const [
    ('ru', 'Незаконченная тренировка', 'Продолжить'),
    ('en', 'Unfinished workout', 'Continue'),
  ]) {
    testWidgets('360dp, шрифт 1.4, $language: без переполнения и непереведённых строк', (t) async {
      final s = await boot(t, text: 1.4, language: language);
      await keep(t, s);
      expect(find.text(title), findsOneWidget);
      expect(find.text(button), findsOneWidget);
      expect(t.takeException(), isNull);
      // Названия упражнений берутся из базы, поэтому проверяется только сама карточка.
      final card = find.ancestor(of: find.text(title), matching: find.byType(AppCard));
      final cyrillic = find.descendant(of: card, matching: find.textContaining(RegExp('[А-Яа-яЁё]')));
      expect(cyrillic, language == 'en' ? findsNothing : findsWidgets);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await shot(t, 'large_$language');
      await close(t);
    });
  }
}
