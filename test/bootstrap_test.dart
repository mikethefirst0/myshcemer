import 'dart:async';
import 'dart:convert';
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

/// Ресурс, который при сбое отдаёт ошибку, а после повтора — содержимое файла.
class _FlakyBundle extends CachingAssetBundle {
  _FlakyBundle(this.files);
  final Map<String, String> files;
  final List<String> evicted = [];
  bool offline = true;
  int reads = 0;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'assets/data/content.json') reads++;
    if (offline && key == 'assets/data/content.json') throw StateError('offline');
    final text = files[key];
    if (text == null) throw StateError('missing $key');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }

  @override
  void evict(String key) {
    evicted.add(key);
    super.evict(key);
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

  Future<void> setupStore() async {
    Store.I = Store(Content.I);
    await Store.I.load();
    Store.I.onboarded = false;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLang('ru');
    Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
  });

  testWidgets('во время загрузки виден индикатор, затем открывается приложение', (t) async {
    await setupStore();
    size(t, 360, 740);
    final done = Completer<void>();
    await t.pumpWidget(Bootstrap(boot: () => done.future));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Загрузка…'), findsOneWidget);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsNothing);
    done.complete();
    await t.pump();
    await settle(t);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
  });

  testWidgets('360dp, шрифт 1.4: ошибка загрузки, «Повторить» показывает загрузку и открывает приложение', (t) async {
    await setupStore();
    size(t, 360, 740, 1.4);
    var calls = 0;
    final retry = Completer<void>();
    Future<void> boot() {
      calls++;
      if (calls == 1) return Future.error(StateError('offline'));
      return retry.future;
    }

    await t.pumpWidget(Bootstrap(boot: boot));
    await t.pump();
    await t.pump();
    expect(find.text('Не удалось загрузить данные приложения.'), findsOneWidget);
    expect(find.text('Проверьте подключение к интернету и попробуйте ещё раз.'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(t.takeException(), isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));

    await t.tap(find.text('Повторить'));
    await t.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Загрузка…'), findsOneWidget);
    expect(find.text('Повторить'), findsNothing);

    retry.complete();
    await t.pump();
    await settle(t);
    expect(find.text('Найдите и укрепите слабые мышцы'), findsOneWidget);
    expect(find.text('Не удалось загрузить данные приложения.'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('360dp, шрифт 2.0: загрузка и ошибка без переполнения', (t) async {
    await setupStore();
    size(t, 360, 740, 2);
    final done = Completer<void>();
    await t.pumpWidget(Bootstrap(boot: () => done.future));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Загрузка…'), findsOneWidget);
    expect(t.takeException(), isNull);
    done.completeError(StateError('offline'));
    await t.pump();
    await t.pump();
    expect(find.text('Не удалось загрузить данные приложения.'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(t.takeException(), isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
  });

  testWidgets('360dp, шрифт 1.4, en: экран ошибки без русских строк', (t) async {
    await setupStore();
    size(t, 360, 740, 1.4);
    setLang('en');
    addTearDown(() => setLang('ru'));
    await t.pumpWidget(Bootstrap(boot: () async => throw StateError('offline')));
    await t.pump();
    await t.pump();
    expect(find.text('Could not load the app data.'), findsOneWidget);
    expect(find.text('Check your internet connection and try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining(RegExp('[А-Яа-яЁё]')), findsNothing);
    expect(t.takeException(), isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
  });

  test('Content.load убирает неудачную загрузку из кэша, и повтор читает файл заново', () async {
    final b = _FlakyBundle({
      'assets/data/content.json': File('assets/data/content.json').readAsStringSync(),
      'assets/data/content_en.json': File('assets/data/content_en.json').readAsStringSync(),
    });
    await expectLater(Content.load('ru', b), throwsStateError);
    expect(b.reads, 1);
    expect(b.evicted, ['assets/data/content.json', 'assets/data/content_en.json']);
    b.offline = false;
    await Content.load('en', b);
    expect(b.reads, 2);
  });

  test('Content.load: сбой английского файла тоже очищает кэш, повтор перечитывает ресурсы', () async {
    final en = File('assets/data/content_en.json').readAsStringSync();
    final b = _FlakyBundle({'assets/data/content.json': File('assets/data/content.json').readAsStringSync()})
      ..offline = false;
    await Content.load('ru', b);
    expect(b.reads, 1);
    await expectLater(Content.load('en', b), throwsStateError);
    expect(b.evicted, ['assets/data/content.json', 'assets/data/content_en.json']);
    b.files['assets/data/content_en.json'] = en;
    await Content.load('en', b);
    expect(b.reads, 2);
  });
}
