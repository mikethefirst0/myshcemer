import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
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

  void size(WidgetTester t, double w, double h, [double text = 1]) {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  Future<void> boot(WidgetTester t) async {
    size(t, 360, 740);
    Store.I = Store(Content.I);
    await Store.I.load();
    Store.I.onboarded = true;
    await t.pumpWidget(const OporaApp());
    await settle(t);
  }

  int tab(WidgetTester t) => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  Future<void> selectTab(WidgetTester t, String name) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
    await settle(t);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
  });

  testWidgets('ссылка @today и @test переводит на вкладку «Сегодня»', (t) async {
    await boot(t);
    await selectTab(t, 'Прогресс');
    expect(tab(t), 3);
    openLink('@today');
    await t.pump();
    await settle(t);
    expect(tab(t), 0);
    await selectTab(t, 'Знания');
    expect(tab(t), 4);
    openLink('@test');
    await t.pump();
    await settle(t);
    expect(tab(t), 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('ссылка @today закрывает открытый экран поверх вкладок', (t) async {
    await boot(t);
    openLink('@desk');
    await t.pump();
    await settle(t);
    expect(find.text('За рабочим столом'), findsOneWidget);
    openLink('@today');
    await t.pump();
    await settle(t);
    expect(find.text('За рабочим столом'), findsNothing);
    expect(tab(t), 0);
    await t.pumpWidget(const SizedBox());
  });
}
