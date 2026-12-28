import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:opora/data/content.dart';
import 'package:opora/host.dart';
import 'package:opora/l10n.dart';
import 'package:opora/logic/models.dart';
import 'package:opora/logic/store.dart';
import 'package:opora/logic/updater.dart';
import 'package:opora/main.dart';
import 'package:opora/screens/settings.dart';
import 'package:opora/theme.dart';
import 'package:opora/widgets/update.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _assetNames = [
  'Myshcemer-Android.apk',
  'Myshcemer-iPhone.ipa',
  'Myshcemer-Linux.deb',
  'Myshcemer-Linux.tar.gz',
  'Myshcemer-macOS.dmg',
  'Myshcemer-Windows.exe',
];

Map<String, dynamic> releaseJson({String tag = 'v1.7.0', List<Map<String, String>>? assets, String? page}) => {
  'tag_name': tag,
  'name': 'Myshcemer ${tag.replaceFirst(RegExp('^v'), '')}',
  'html_url': page ?? 'https://github.com/mikethefirst0/myshcemer/releases/tag/$tag',
  'assets':
      assets ??
      [
        for (final name in _assetNames)
          {
            'name': name,
            'browser_download_url': 'https://github.com/mikethefirst0/myshcemer/releases/download/$tag/$name',
          },
      ],
};

http.Response releaseResponse({String tag = 'v1.7.0'}) =>
    http.Response.bytes(utf8.encode(jsonEncode(releaseJson(tag: tag))), 200);

Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  late Content content;

  setUpAll(() async {
    content = Content.I = Content.parse(File('assets/data/content.json').readAsStringSync());
    Future<void> font(String name, String path) async {
      final b = File(path).readAsBytesSync();
      await (FontLoader(name)..addFont(Future.value(ByteData.view(b.buffer)))).load();
    }

    await font('Golos', 'assets/fonts/Golos.ttf');
    final root = File(Platform.resolvedExecutable).path
        .split('${Platform.pathSeparator}cache${Platform.pathSeparator}')
        .first;
    final icons = '$root/cache/artifacts/material_fonts/materialicons-regular.otf';
    if (File(icons).existsSync()) await font('MaterialIcons', icons);
  });

  group('версии и релиз', () {
    test('сравнение версий', () {
      expect(compareVersions('v1.7.0', '1.6.0'), greaterThan(0));
      expect(compareVersions('1.6.0', 'v1.6.0'), 0);
      expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
      expect(compareVersions('1.6.0+7', '1.6.0+99'), 0);
      expect(compareVersions('1.7.0-beta.1', '1.7.0'), lessThan(0));
      expect(compareVersions('1.7.0', '1.7.0-beta.1'), greaterThan(0));
      expect(compareVersions('1.7.0-beta.2', '1.7.0-beta.10'), lessThan(0));
      expect(() => compareVersions('latest', '1.6.0'), throwsFormatException);
      expect(isNewerVersion('v1.7.0', '1.6.0'), isTrue);
      expect(isNewerVersion('v1.6.0', '1.6.0'), isFalse);
      expect(isNewerVersion('v1.5.9', '1.6.0'), isFalse);
    });

    test('платформа и имя файла обновления', () {
      expect(platformFrom(web: true, target: TargetPlatform.android), UpdatePlatform.web);
      expect(platformFrom(web: false, target: TargetPlatform.android), UpdatePlatform.android);
      expect(platformFrom(web: false, target: TargetPlatform.iOS), UpdatePlatform.ios);
      expect(platformFrom(web: false, target: TargetPlatform.windows), UpdatePlatform.windows);
      expect(platformFrom(web: false, target: TargetPlatform.macOS), UpdatePlatform.macos);
      expect(platformFrom(web: false, target: TargetPlatform.linux), UpdatePlatform.linux);
      expect(updateAssetName(UpdatePlatform.android), 'Myshcemer-Android.apk');
      expect(updateAssetName(UpdatePlatform.windows), 'Myshcemer-Windows.exe');
      expect(updateAssetName(UpdatePlatform.macos), 'Myshcemer-macOS.dmg');
      expect(updateAssetName(UpdatePlatform.linux), 'Myshcemer-Linux.deb');
      expect(updateAssetName(UpdatePlatform.ios), isNull);
      expect(updateAssetName(UpdatePlatform.web), isNull);
      expect(canInstallDirectly(UpdatePlatform.android), isTrue);
      expect(canInstallDirectly(UpdatePlatform.ios), isFalse);
      expect(canInstallDirectly(UpdatePlatform.web), isFalse);
    });

    test('разбор релиза и выбор файла', () {
      final r = ReleaseInfo.fromJson(releaseJson());
      expect(r.tag, 'v1.7.0');
      expect(r.version, '1.7.0');
      expect(
        r.downloadUrlFor(UpdatePlatform.android),
        'https://github.com/mikethefirst0/myshcemer/releases/download/v1.7.0/Myshcemer-Android.apk',
      );
      expect(r.downloadUrlFor(UpdatePlatform.windows), endsWith('/Myshcemer-Windows.exe'));
      expect(r.downloadUrlFor(UpdatePlatform.linux), endsWith('/Myshcemer-Linux.deb'));
      expect(r.actionUrlFor(UpdatePlatform.ios), r.pageUrl);
      expect(r.actionUrlFor(UpdatePlatform.web), r.pageUrl);
    });

    test('без файла в релизе ссылка ведёт на последнюю загрузку', () {
      final r = ReleaseInfo.fromJson({...releaseJson(), 'assets': []});
      expect(
        r.downloadUrlFor(UpdatePlatform.windows),
        'https://github.com/mikethefirst0/myshcemer/releases/latest/download/Myshcemer-Windows.exe',
      );
      expect(r.actionUrlFor(UpdatePlatform.android), contains('/releases/latest/download/Myshcemer-Android.apk'));
    });

    test('чужие ссылки не используются', () {
      expect(isTrustedReleaseUrl('https://github.com/mikethefirst0/myshcemer/releases/tag/v1.7.0'), isTrue);
      expect(isTrustedReleaseUrl('http://github.com/mikethefirst0/myshcemer/releases/tag/v1.7.0'), isFalse);
      expect(isTrustedReleaseUrl('https://github.com/other/repo/releases/download/v1.7.0/app.apk'), isFalse);
      expect(isTrustedReleaseUrl('https://github.com/mikethefirst0/myshcemer/releases/../evil'), isFalse);
      final r = ReleaseInfo.fromJson({
        ...releaseJson(),
        'html_url': 'https://evil.example/release',
        'assets': [
          {'name': 'Myshcemer-Android.apk', 'browser_download_url': 'https://evil.example/app.apk'},
        ],
      });
      expect(r.pageUrl, updateReleasePage);
      expect(
        r.downloadUrlFor(UpdatePlatform.android),
        'https://github.com/mikethefirst0/myshcemer/releases/latest/download/Myshcemer-Android.apk',
      );
    });

    test('запрос релиза: URL, заголовки и UTF-8', () async {
      Uri? uri;
      Map<String, String>? headers;
      final r = await fetchLatestRelease(
        get: (u, h) async {
          uri = u;
          headers = h;
          return http.Response.bytes(
            utf8.encode(jsonEncode({...releaseJson(), 'name': 'Обновление 1.7.0'})),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        },
      );
      expect(uri, latestReleaseUri);
      expect(headers?['Accept'], 'application/vnd.github+json');
      expect(headers?['User-Agent'], startsWith('Myshcemer/'));
      expect(r.version, '1.7.0');
    });

    test('ошибки GitHub и битый ответ', () async {
      await expectLater(
        fetchLatestRelease(get: (_, _) async => http.Response('{}', 403)),
        throwsA(isA<UpdateException>()),
      );
      await expectLater(
        fetchLatestRelease(get: (_, _) async => http.Response('[]', 200)),
        throwsA(isA<UpdateException>()),
      );
      await expectLater(
        fetchLatestRelease(get: (_, _) async => http.Response('not json', 200)),
        throwsA(isA<UpdateException>()),
      );
      await expectLater(
        fetchLatestRelease(get: (_, _) async => releaseResponse(tag: 'nightly')),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  group('состояние обновления', () {
    test('найдено обновление, скрытие и повторная проверка', () async {
      var tag = 'v1.7.0';
      var calls = 0;
      var clock = DateTime(2026, 12, 28, 10);
      final c = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        now: () => clock,
        fetch: () async {
          calls++;
          return ReleaseInfo.fromJson(releaseJson(tag: tag));
        },
      );
      expect(c.status, UpdateStatus.idle);
      await c.check();
      expect(c.status, UpdateStatus.available);
      expect(c.showBanner, isTrue);
      expect(calls, 1);

      c.dismiss();
      expect(c.showBanner, isFalse);
      expect(c.hasUpdate, isTrue);

      await c.checkIfStale();
      expect(calls, 1);
      clock = clock.add(const Duration(hours: 5));
      await c.checkIfStale();
      expect(calls, 1);
      clock = clock.add(const Duration(hours: 1));
      await c.checkIfStale();
      expect(calls, 2);
      expect(c.showBanner, isTrue);

      tag = 'v1.6.0';
      await c.check();
      expect(c.status, UpdateStatus.upToDate);
      expect(c.hasUpdate, isFalse);
      expect(c.showBanner, isFalse);
    });

    test('ошибка проверки и повтор на возврате в приложение', () async {
      var fail = true;
      var calls = 0;
      var clock = DateTime(2026, 12, 28, 10);
      final c = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        now: () => clock,
        fetch: () async {
          calls++;
          if (fail) throw const UpdateException('offline');
          return ReleaseInfo.fromJson(releaseJson());
        },
      );
      await c.checkIfStale();
      expect(c.status, UpdateStatus.error);
      expect(c.hasUpdate, isFalse);
      expect(c.showBanner, isFalse);
      expect(calls, 1);

      await c.checkIfStale();
      expect(calls, 2);

      fail = false;
      await c.checkIfStale();
      expect(calls, 3);
      expect(c.status, UpdateStatus.available);
      expect(c.showBanner, isTrue);
    });
  });

  group('интерфейс обновлений', () {
    const host = MethodChannel('opora/host');
    String? installUrl;

    setUp(() {
      installUrl = null;
      setLang('ru');
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() {
      setLang('ru');
      UpdateCenter.I = UpdateCenter();
    });

    Future<void> loadStore(WidgetTester t) async {
      SharedPreferences.setMockInitialValues({});
      final s = Store.I = Store(content)..saveFailed = false;
      await s.load();
      s
        ..profile = Profile(birthYear: DateTime.now().year - 30, level: 1)
        ..onboarded = true
        ..seen = appVersion;
    }

    Future<void> open(WidgetTester t, Widget home, {double scale = 1, Size size = const Size(360, 740)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: home));
      await settle(t);
    }

    void mockHost(WidgetTester t, {String result = 'started'}) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(host, (call) async {
        if (call.method == 'updateInstall') {
          installUrl = call.arguments as String;
          return result;
        }
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(host, null));
    }

    Finder vertical() =>
        find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

    testWidgets('настройки проверяют обновление и открывают диалог', (t) async {
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t);
      await open(t, const SettingsScreen());
      await t.scrollUntilVisible(find.text('Обновления'), 300, scrollable: vertical().first);
      await settle(t);
      expect(find.text('Версия 1.6.0'), findsOneWidget);
      expect(find.text('Проверить обновления на GitHub'), findsOneWidget);

      await t.tap(find.byTooltip('Проверить обновления'));
      await settle(t);
      expect(find.text('Доступно обновление 1.7.0'), findsOneWidget);

      await t.tap(find.text('Обновить'));
      await settle(t);
      expect(find.text('Доступно обновление'), findsOneWidget);
      expect(find.text('Версия 1.7.0'), findsOneWidget);
      expect(find.text('Текущая версия: 1.6.0'), findsOneWidget);
      expect(find.text('Скачать и установить'), findsOneWidget);
      expect(find.text('Открыть на GitHub'), findsOneWidget);

      await t.tap(find.text('Позже'));
      await settle(t);
      expect(find.text('Скачать и установить'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('ошибка проверки показывает причину и позволяет повторить', (t) async {
      var fail = true;
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async {
          if (fail) throw const UpdateException('offline');
          return ReleaseInfo.fromJson(releaseJson(tag: 'v1.6.0'));
        },
      );
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t);
      await open(t, const SettingsScreen());
      await t.scrollUntilVisible(find.text('Обновления'), 300, scrollable: vertical().first);
      await settle(t);
      await t.tap(find.byTooltip('Проверить обновления'));
      await settle(t);
      expect(find.text('Не удалось проверить обновления. Проверьте подключение к интернету.'), findsOneWidget);

      fail = false;
      await t.tap(find.byTooltip('Проверить обновления'));
      await settle(t);
      expect(find.text('Установлена последняя версия'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('на Android кнопка передаёт APK установщику', (t) async {
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await center.check();
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t);
      await open(
        t,
        const Scaffold(
          body: SingleChildScrollView(padding: EdgeInsets.all(16), child: UpdateBanner()),
        ),
      );
      expect(find.text('Доступно обновление 1.7.0'), findsOneWidget);
      await t.tap(find.text('Обновить'));
      await settle(t);
      await t.tap(find.text('Скачать и установить'));
      await settle(t);
      expect(installUrl, 'https://github.com/mikethefirst0/myshcemer/releases/download/v1.7.0/Myshcemer-Android.apk');
      expect(find.text('Скачать и установить'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('на Android отказ загрузки оставляет диалог и показывает ошибку', (t) async {
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await center.check();
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t, result: 'failed');
      await open(
        t,
        const Scaffold(
          body: SingleChildScrollView(padding: EdgeInsets.all(16), child: UpdateBanner()),
        ),
      );
      await t.tap(find.text('Обновить'));
      await settle(t);
      await t.tap(find.text('Скачать и установить'));
      await settle(t);
      expect(find.text('Не удалось скачать обновление. Проверьте подключение к интернету.'), findsOneWidget);
      expect(find.text('Скачать и установить'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('на компьютере предлагает скачать установщик', (t) async {
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.windows,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await center.check();
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t);
      await open(
        t,
        const Scaffold(
          body: SingleChildScrollView(padding: EdgeInsets.all(16), child: UpdateBanner()),
        ),
      );
      await t.tap(find.text('Обновить'));
      await settle(t);
      expect(find.text('Скачать обновление'), findsOneWidget);
      expect(find.text('Открыть на GitHub'), findsOneWidget);
      await t.tap(find.text('Позже'));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('баннер на главном экране переводится и скрывается', (t) async {
      setLang('en');
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await center.check();
      await loadStore(t);
      UpdateCenter.I = center;
      await open(t, const OporaApp());
      expect(find.text('Update 1.7.0 is available'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      await t.tap(find.byTooltip('Hide'));
      await settle(t);
      expect(find.text('Update 1.7.0 is available'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('баннер и диалог выдерживают крупный шрифт', (t) async {
      final center = UpdateCenter(
        currentVersion: '1.6.0',
        platform: UpdatePlatform.android,
        fetch: () async => ReleaseInfo.fromJson(releaseJson()),
      );
      await center.check();
      await loadStore(t);
      UpdateCenter.I = center;
      mockHost(t);
      await open(
        t,
        const Scaffold(
          body: SingleChildScrollView(padding: EdgeInsets.all(16), child: UpdateBanner()),
        ),
        scale: 1.6,
      );
      expect(t.takeException(), isNull);
      await t.tap(find.text('Обновить'));
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('Скачать и установить'), findsOneWidget);
      await t.tap(find.text('Позже'));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  });
}
