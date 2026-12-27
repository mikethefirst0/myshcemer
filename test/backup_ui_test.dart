import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/main.dart';
import 'package:opora/palette.dart';
import 'package:opora/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Файл для выбора без системного диалога.
base class _FakeFile extends PlatformFile {
  _FakeFile(this.name, this.data);
  @override
  final String name;
  final Uint8List data;
  @override
  Uri get uri => Uri.parse('file:///$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int? lengthSync() => data.length;
  @override
  Future<int?> length() async => data.length;
  @override
  Future<Uint8List> readAsBytes() async => data;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(data);
}

/// Сохранение и выбор файла без системного диалога: результат задаёт тест.
class _FakePicker extends FilePickerPlatform {
  Uri? result;
  Object? error;
  int calls = 0;
  int pickCalls = 0;

  /// Если задано, окно выбора файла остаётся открытым до завершения.
  Completer<void>? holdSave;
  Completer<void>? holdPick;
  String? fileName;
  Uint8List? bytes;
  List<PlatformFile> picked = const [];

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pickCalls++;
    if (holdPick != null) await holdPick!.future;
    return picked;
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    // ignore: deprecated_member_use
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    calls++;
    this.fileName = fileName;
    this.bytes = bytes;
    if (holdSave != null) await holdSave!.future;
    if (error != null) throw error!;
    return result;
  }
}

/// Пишет снимки экрана в эту папку, если задана переменная SHOTS.
final shots = Platform.environment['SHOTS'];

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

/// Отвечает на вызовы Android-канала, чтобы импорт и отмена не ждали системный диалог.
void mockHost(WidgetTester t) {
  const ch = MethodChannel('opora/host');
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async => null);
  addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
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
  const title = 'Сохраните копию данных';
  const noCopy =
      'Копии ещё нет. Файл защитит тренировки, тесты и дневник боли, если телефон потеряется или приложение удалят.';
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );

  Future<void> boot(WidgetTester t, {double text = 1, String language = 'ru'}) async {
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
    untranslated.clear();
    await t.pumpWidget(RepaintBoundary(key: boundary, child: const OporaApp()));
    await settle(t);
  }

  /// Добавляет n отметок боли по одной в день, последняя — вчера.
  Future<void> pains(WidgetTester t, int n, {int from = 1}) async {
    final now = DateTime.now();
    for (var i = 0; i < n; i++) {
      Store.I.setPain('knee', 3, now.subtract(Duration(days: from + i)));
    }
    await settle(t);
  }

  Future<void> show(WidgetTester t, Finder f) async {
    await t.scrollUntilVisible(f, 200, scrollable: vertical);
    await settle(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await show(t, f);
    await t.tap(f);
    await settle(t);
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final b = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await b.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Future<void> close(WidgetTester t) => t.pumpWidget(const SizedBox());

  testWidgets('напоминание ждёт пять записей, «Позже» скрывает его и отменяется', (t) async {
    await boot(t);
    expect(find.text(title), findsNothing);

    await pains(t, 4);
    expect(find.text(title), findsNothing);

    await pains(t, 1, from: 5);
    await show(t, find.text(title));
    expect(find.text(title), findsOneWidget);
    expect(find.text(noCopy), findsOneWidget);
    // Напоминание не забирает главную кнопку у тренировки.
    expect(find.ancestor(of: find.text('Сохранить копию'), matching: find.byType(FilledButton)), findsNothing);
    expect(find.ancestor(of: find.text('Сохранить копию'), matching: find.byType(OutlinedButton)), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
    await shot(t, 'backup_ru');

    await tap(t, find.text('Позже'));
    expect(find.text(title), findsNothing);
    expect(Store.I.copyLater, isNotNull);
    expect(find.text('Напомним через две недели'), findsOneWidget);

    await t.tap(find.text('Вернуть'));
    await settle(t);
    expect(Store.I.copyLater, isNull);
    expect(find.text(title), findsOneWidget);
    await close(t);
  });

  testWidgets('карточка новинок и напоминание не показываются стопкой', (t) async {
    await boot(t);
    Store.I
      ..seen = '0.0.0'
      ..changed();
    await settle(t);
    await pains(t, 5);
    expect(find.text('Что нового в версии 1.6'), findsOneWidget);
    expect(find.text(title), findsNothing);

    await tap(t, find.text('Понятно'));
    await show(t, find.text(title));
    expect(find.text(title), findsOneWidget);
    await close(t);
  });

  testWidgets('«Сохранить копию» из напоминания помечает копию и обновляет настройки', (t) async {
    final old = FilePickerPlatform.instance;
    final picker = _FakePicker()..result = Uri.file('/tmp/backup.json');
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);

    await boot(t);
    await pains(t, 5);
    await tap(t, find.text('Сохранить копию'));
    expect(picker.calls, 1);
    expect(picker.fileName, startsWith('myshcemer-'));
    expect(picker.fileName, endsWith('.json'));
    final saved = jsonDecode(utf8.decode(picker.bytes!)) as Map<String, dynamic>;
    expect((saved['pains'] as List).length, 5);
    expect(saved.keys, isNot(anyOf(contains('copied'), contains('copyLater'))));
    expect(Store.I.copied, isNotNull);
    expect(Store.I.copyLater, isNull);
    expect(find.text('Копия сохранена'), findsOneWidget);
    expect(find.text(title), findsNothing);

    await t.tap(find.byIcon(Icons.settings_outlined));
    await settle(t);
    await show(t, find.text('Сохранить копию'));
    expect(find.text('Копии ещё не было'), findsNothing);
    expect(find.textContaining('Последняя копия:'), findsOneWidget);

    // Отмена в окне выбора файла не меняет отметку о копии.
    final before = Store.I.copied;
    picker.result = null;
    // Ждём, пока прежнее сообщение исчезнет: новое не должно появиться.
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(find.text('Копия сохранена'), findsNothing);
    await t.tap(find.text('Сохранить копию'));
    expect(picker.calls, 2);
    expect(Store.I.copied, before);
    expect(find.text('Копия сохранена'), findsNothing);
    await close(t);
  });

  testWidgets('ошибка сохранения честно сообщает о запасном варианте и не врёт о копии', (t) async {
    final old = FilePickerPlatform.instance;
    final picker = _FakePicker()..error = StateError('no disk');
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);
    String? clipboard;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') clipboard = (c.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await boot(t);
    await pains(t, 5);
    await tap(t, find.text('Сохранить копию'));
    expect(picker.calls, 1);
    expect(Store.I.copied, isNull);
    expect(find.text('Файл сохранить не удалось. Копия в буфере обмена.'), findsOneWidget);
    final copied = jsonDecode(clipboard!) as Map<String, dynamic>;
    expect((copied['pains'] as List).length, 5);
    await show(t, find.text(title));
    expect(find.text(title), findsOneWidget);
    await close(t);
  });

  testWidgets('после старой копии напоминание считает только новые записи', (t) async {
    await boot(t);
    final now = DateTime.now();
    // 20 старых записей в копию уже входят.
    for (var i = 0; i < 20; i++) {
      Store.I.setPain('knee', 3, now.subtract(Duration(days: 60 + i)));
    }
    Store.I
      ..copied = now.subtract(const Duration(days: 40))
      ..changed();
    await pains(t, 5);
    await show(t, find.text(title));
    expect(
      find.text('Последняя копия от ${ruDate(now.subtract(const Duration(days: 40)))}. Новых записей после неё: 5.'),
      findsOneWidget,
    );
    await close(t);
  });

  testWidgets('в настройках видно, что копии ещё не было', (t) async {
    await boot(t);
    await t.tap(find.byIcon(Icons.settings_outlined));
    await settle(t);
    await show(t, find.text('Сохранить копию'));
    expect(find.text('Копии ещё не было'), findsOneWidget);
    await close(t);
  });

  testWidgets('восстановление из копии можно отменить и вернуть прежние данные', (t) async {
    final old = FilePickerPlatform.instance;
    final ex1 = Content.I.exercises.keys.first;
    final ex2 = Content.I.exercises.keys.elementAt(1);
    final savedAt = DateTime(2026, 12, 20);
    final src = Store(Content.I)
      ..onboarded = true
      ..name = 'muscle'
      ..langPref = 'ru'
      ..pinned.add(ex2);
    final picker = _FakePicker()
      ..picked = [_FakeFile('backup.json', Uint8List.fromList(utf8.encode(jsonEncode(src.toJson()))))];
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);
    mockHost(t);

    await boot(t);
    Store.I
      ..name = 'ru'
      ..pinned = [ex1]
      ..copied = savedAt
      ..changed();
    await settle(t);

    await t.tap(find.byIcon(Icons.settings_outlined));
    await settle(t);
    await show(t, find.text('Восстановить из копии'));
    expect(find.text('Вернуть прежние данные'), findsNothing);

    await tap(t, find.text('Восстановить из копии'));
    expect(find.text('Восстановить данные?'), findsOneWidget);
    await t.tap(find.text('Заменить'));
    await settle(t);
    expect(Store.I.name, 'muscle');
    expect(Store.I.pinned, [ex2]);
    expect(Store.I.copied, isNot(savedAt));
    expect(find.text('Данные восстановлены'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle(t);

    await show(t, find.text('Вернуть прежние данные'));
    expect(find.text('Отменить восстановление из копии'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
    await shot(t, 'backup_undo_ru');

    await tap(t, find.text('Вернуть прежние данные'));
    expect(Store.I.name, 'ru');
    expect(Store.I.pinned, [ex1]);
    expect(Store.I.copied, savedAt);
    expect(find.text('Вернуть прежние данные'), findsNothing);
    expect(find.text('Прежние данные возвращены'), findsOneWidget);
    await close(t);
  });

  for (final (language, restore, undoTitle, undoText, done) in const [
    (
      'ru',
      'Восстановить из копии',
      'Вернуть прежние данные',
      'Отменить восстановление из копии',
      'Прежние данные возвращены',
    ),
    (
      'en',
      'Restore from a backup',
      'Bring back previous data',
      'Undo restoring from a backup',
      'Previous data restored',
    ),
  ]) {
    testWidgets('360dp, шрифт 1.4, $language: отмена восстановления из копии', (t) async {
      final old = FilePickerPlatform.instance;
      final ex = Content.I.exercises.keys.first;
      final src = Store(Content.I)
        ..onboarded = true
        ..name = 'ru'
        ..langPref = language
        ..pinned.add(ex);
      final picker = _FakePicker()
        ..picked = [_FakeFile('backup.json', Uint8List.fromList(utf8.encode(jsonEncode(src.toJson()))))];
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = old);
      mockHost(t);

      await boot(t, text: 1.4, language: language);
      await t.tap(find.byIcon(Icons.settings_outlined));
      await settle(t);
      await show(t, find.text(restore));
      expect(find.text(undoTitle), findsNothing);

      await tap(t, find.text(restore));
      await t.tap(find.text(language == 'ru' ? 'Заменить' : 'Replace'));
      await settle(t);
      expect(find.text(language == 'ru' ? 'Данные восстановлены' : 'Data restored'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await settle(t);

      await show(t, find.text(undoTitle));
      expect(find.text(undoText), findsOneWidget);
      expect(Store.I.pinned, [ex]);
      expect(t.takeException(), isNull);
      final row = find.ancestor(of: find.text(undoTitle), matching: find.byType(ListTile));
      expect(
        find.descendant(of: row, matching: find.textContaining(RegExp('[А-Яа-яЁё]'))),
        language == 'en' ? findsNothing : findsWidgets,
      );
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await shot(t, 'backup_undo_$language');

      await tap(t, find.text(undoTitle));
      expect(Store.I.pinned, isEmpty);
      expect(find.text(undoTitle), findsNothing);
      expect(find.text(done), findsOneWidget);
      await close(t);
    });
  }

  for (final (language, heading, button, later) in const [
    ('ru', 'Сохраните копию данных', 'Сохранить копию', 'Позже'),
    ('en', 'Back up your data', 'Save a backup', 'Later'),
  ]) {
    testWidgets('360dp, шрифт 1.4, $language: без переполнения, контраст и тач-зоны', (t) async {
      await boot(t, text: 1.4, language: language);
      await pains(t, 5);
      await show(t, find.text(heading));
      expect(find.text(button), findsOneWidget);
      expect(find.text(later), findsOneWidget);
      expect(t.takeException(), isNull);
      final card = find.ancestor(of: find.text(heading), matching: find.byType(AppCard));
      final cyrillic = find.descendant(of: card, matching: find.textContaining(RegExp('[А-Яа-яЁё]')));
      expect(cyrillic, language == 'en' ? findsNothing : findsWidgets);
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await shot(t, 'backup_large_$language');
      await close(t);
    });
  }

  testWidgets('сохранение копии в настройках показывает ожидание и не открывает окно дважды', (t) async {
    final old = FilePickerPlatform.instance;
    final picker = _FakePicker()
      ..result = Uri.file('/tmp/backup.json')
      ..holdSave = Completer<void>();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);

    await boot(t);
    await t.tap(find.byIcon(Icons.settings_outlined));
    await settle(t);
    await show(t, find.text('Сохранить копию'));
    await t.tap(find.text('Сохранить копию'));
    await t.pump();
    expect(picker.calls, 1);
    final tile = find.ancestor(of: find.text('Сохранить копию'), matching: find.byType(ListTile));
    expect(find.descendant(of: tile, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
    expect(t.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).semanticsLabel, 'Подождите…');
    expect(t.widget<ListTile>(tile).onTap, isNull);
    await t.tap(find.text('Сохранить копию'), warnIfMissed: false);
    await settle(t);
    expect(picker.calls, 1);
    expect(Store.I.copied, isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await shot(t, 'backup_pending_save_ru');

    picker.holdSave!.complete();
    picker.holdSave = null;
    await settle(t);
    expect(Store.I.copied, isNotNull);
    expect(find.text('Копия сохранена'), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.byType(CircularProgressIndicator)), findsNothing);
    // После завершения строка снова доступна.
    picker.result = null;
    await tap(t, find.text('Сохранить копию'));
    expect(picker.calls, 2);
    await close(t);
  });

  testWidgets('напоминание показывает ожидание сохранения и не открывает окно дважды', (t) async {
    final old = FilePickerPlatform.instance;
    final picker = _FakePicker()
      ..result = Uri.file('/tmp/backup.json')
      ..holdSave = Completer<void>();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);

    await boot(t);
    await pains(t, 5);
    await show(t, find.text(title));
    await t.tap(find.text('Сохранить копию'));
    await t.pump();
    expect(picker.calls, 1);
    final button = find.ancestor(of: find.text('Сохранить копию'), matching: find.byType(OutlinedButton));
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.descendant(of: button, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
    await t.tap(find.text('Сохранить копию'), warnIfMissed: false);
    await settle(t);
    expect(picker.calls, 1);
    await shot(t, 'backup_pending_save_today_ru');

    picker.holdSave!.complete();
    picker.holdSave = null;
    await settle(t);
    expect(Store.I.copied, isNotNull);
    expect(find.text('Копия сохранена'), findsOneWidget);
    expect(find.text(title), findsNothing);
    await close(t);
  });

  testWidgets('восстановление из копии показывает ожидание и не открывает выбор файла дважды', (t) async {
    final old = FilePickerPlatform.instance;
    final ex = Content.I.exercises.keys.first;
    final src = Store(Content.I)
      ..onboarded = true
      ..name = 'muscle'
      ..langPref = 'ru'
      ..pinned.add(ex);
    final picker = _FakePicker()
      ..picked = [_FakeFile('backup.json', Uint8List.fromList(utf8.encode(jsonEncode(src.toJson()))))]
      ..holdPick = Completer<void>();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);
    mockHost(t);

    await boot(t);
    Store.I
      ..name = 'ru'
      ..changed();
    await settle(t);
    await t.tap(find.byIcon(Icons.settings_outlined));
    await settle(t);
    await show(t, find.text('Восстановить из копии'));
    await t.tap(find.text('Восстановить из копии'));
    await t.pump();
    expect(picker.pickCalls, 1);
    final tile = find.ancestor(of: find.text('Восстановить из копии'), matching: find.byType(ListTile));
    expect(find.descendant(of: tile, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
    expect(t.widget<ListTile>(tile).onTap, isNull);
    await t.tap(find.text('Восстановить из копии'), warnIfMissed: false);
    await settle(t);
    expect(picker.pickCalls, 1);
    expect(find.text('Восстановить данные?'), findsNothing);
    await shot(t, 'backup_pending_restore_ru');

    picker.holdPick!.complete();
    picker.holdPick = null;
    await settle(t);
    expect(find.text('Восстановить данные?'), findsOneWidget);
    await t.tap(find.text('Заменить'));
    await settle(t);
    expect(Store.I.name, 'muscle');
    expect(Store.I.pinned, [ex]);
    expect(find.text('Данные восстановлены'), findsOneWidget);
    expect(find.text('Вернуть прежние данные'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await close(t);
  });
}
