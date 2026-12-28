import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../host.dart' show appVersion;

const updateRepo = 'mikethefirst0/myshcemer';
const updateReleasePage = 'https://github.com/$updateRepo/releases/latest';
final latestReleaseUri = Uri.parse('https://api.github.com/repos/$updateRepo/releases/latest');

/// A release asset is only downloaded from our repository over HTTPS.
bool isTrustedReleaseUrl(String raw) {
  final u = Uri.tryParse(raw);
  return u != null &&
      u.scheme == 'https' &&
      u.host == 'github.com' &&
      u.path.startsWith('/$updateRepo/releases/') &&
      !u.path.contains('..');
}

enum UpdatePlatform { android, ios, windows, macos, linux, web }

UpdatePlatform platformFrom({required bool web, required TargetPlatform target}) => web
    ? UpdatePlatform.web
    : switch (target) {
        TargetPlatform.android => UpdatePlatform.android,
        TargetPlatform.iOS => UpdatePlatform.ios,
        TargetPlatform.windows => UpdatePlatform.windows,
        TargetPlatform.macOS => UpdatePlatform.macos,
        TargetPlatform.linux || TargetPlatform.fuchsia => UpdatePlatform.linux,
      };

UpdatePlatform get currentUpdatePlatform => platformFrom(web: kIsWeb, target: defaultTargetPlatform);

const _assetNames = {
  UpdatePlatform.android: 'Myshcemer-Android.apk',
  UpdatePlatform.windows: 'Myshcemer-Windows.exe',
  UpdatePlatform.macos: 'Myshcemer-macOS.dmg',
  UpdatePlatform.linux: 'Myshcemer-Linux.deb',
};

String? updateAssetName(UpdatePlatform p) => _assetNames[p];

/// The IPA and the web build cannot replace themselves from inside the app.
bool canInstallDirectly(UpdatePlatform p) => updateAssetName(p) != null;

class ReleaseInfo {
  final String tag;
  final String version;
  final String pageUrl;
  final Map<String, String> assets;

  const ReleaseInfo({required this.tag, required this.version, required this.pageUrl, this.assets = const {}});

  factory ReleaseInfo.fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    final version = tag.startsWith('v') || tag.startsWith('V') ? tag.substring(1) : tag;
    if (version.isEmpty) throw const FormatException('Release has no tag');
    _parseVersion(version);
    final rawPage = json['html_url'];
    final page = rawPage is String && isTrustedReleaseUrl(rawPage) ? rawPage : updateReleasePage;
    final assets = <String, String>{};
    final rawAssets = json['assets'];
    if (rawAssets is List) {
      for (final a in rawAssets) {
        if (a is! Map) continue;
        final name = a['name'];
        final url = a['browser_download_url'];
        if (name is String && url is String && isTrustedReleaseUrl(url)) assets[name] = url;
      }
    }
    return ReleaseInfo(tag: tag, version: version, pageUrl: page, assets: assets);
  }

  String? downloadUrlFor(UpdatePlatform p) {
    final name = updateAssetName(p);
    if (name == null) return null;
    final direct = assets[name];
    if (direct != null && isTrustedReleaseUrl(direct)) return direct;
    return 'https://github.com/$updateRepo/releases/latest/download/$name';
  }

  String actionUrlFor(UpdatePlatform p) => canInstallDirectly(p) ? downloadUrlFor(p)! : pageUrl;
}

class _Version {
  final List<int> core;
  final List<String> pre;
  const _Version(this.core, this.pre);
}

_Version _parseVersion(String raw) {
  var s = raw.trim();
  if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
  final plus = s.indexOf('+');
  if (plus >= 0) s = s.substring(0, plus);
  final dash = s.indexOf('-');
  final core = dash >= 0 ? s.substring(0, dash) : s;
  final pre = dash >= 0 ? s.substring(dash + 1).split('.').where((p) => p.isNotEmpty).toList() : const <String>[];
  final parts = <int>[];
  for (final p in core.split('.')) {
    final n = int.tryParse(p);
    if (n == null || n < 0) throw FormatException('Invalid version: $raw');
    parts.add(n);
  }
  if (parts.isEmpty) throw FormatException('Invalid version: $raw');
  return _Version(parts, pre);
}

int _comparePre(List<String> a, List<String> b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final ai = int.tryParse(a[i]);
    final bi = int.tryParse(b[i]);
    if (ai != null && bi != null) {
      if (ai != bi) return ai < bi ? -1 : 1;
    } else if (ai != null) {
      return -1;
    } else if (bi != null) {
      return 1;
    } else {
      final c = a[i].compareTo(b[i]);
      if (c != 0) return c < 0 ? -1 : 1;
    }
  }
  return a.length.compareTo(b.length);
}

int compareVersions(String a, String b) {
  final x = _parseVersion(a);
  final y = _parseVersion(b);
  final n = x.core.length > y.core.length ? x.core.length : y.core.length;
  for (var i = 0; i < n; i++) {
    final p = i < x.core.length ? x.core[i] : 0;
    final q = i < y.core.length ? y.core[i] : 0;
    if (p != q) return p < q ? -1 : 1;
  }
  if (x.pre.isEmpty && y.pre.isEmpty) return 0;
  if (x.pre.isEmpty) return 1;
  if (y.pre.isEmpty) return -1;
  final c = _comparePre(x.pre, y.pre);
  return c.isNegative ? -1 : (c == 0 ? 0 : 1);
}

bool isNewerVersion(String candidate, String current) => compareVersions(candidate, current) > 0;

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);

  @override
  String toString() => 'UpdateException: $message';
}

typedef UpdateGet = Future<http.Response> Function(Uri uri, Map<String, String> headers);

Future<http.Response> _httpGet(Uri uri, Map<String, String> headers) =>
    http.get(uri, headers: headers).timeout(const Duration(seconds: 10));

/// Reads the latest published GitHub release. Errors are surfaced as [UpdateException].
Future<ReleaseInfo> fetchLatestRelease({UpdateGet? get, Uri? endpoint, Map<String, String>? headers}) async {
  final request = get ?? _httpGet;
  final h = headers ?? const {'Accept': 'application/vnd.github+json', 'User-Agent': 'Myshcemer/$appVersion'};
  final res = await request(endpoint ?? latestReleaseUri, h);
  if (res.statusCode != 200) throw UpdateException('HTTP ${res.statusCode}');
  try {
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map<String, dynamic>) throw const FormatException('Unexpected release payload');
    return ReleaseInfo.fromJson(decoded);
  } on FormatException catch (e) {
    throw UpdateException(e.message.toString());
  }
}

String updateInstructionsFor(UpdatePlatform p) => switch (p) {
  UpdatePlatform.android => 'Приложение скачает APK и откроет системный установщик. Установите новую версию поверх текущей — данные и настройки сохранятся.',
  UpdatePlatform.windows => 'Откроется загрузка установщика. Запустите его и установите новую версию поверх текущей — данные и настройки сохранятся.',
  UpdatePlatform.linux => 'Откроется загрузка пакета .deb. Установите новую версию поверх текущей — данные и настройки сохранятся. Для других систем скачайте архив на странице релиза.',
  UpdatePlatform.macos =>
    'Откроется загрузка образа .dmg. Установите новую версию поверх текущей — данные и настройки сохранятся.',
  UpdatePlatform.ios => 'Откроется страница релиза. На iPhone приложение ставят из файла через AltStore или Sideloadly. Данные и настройки сохранятся.',
  UpdatePlatform.web => 'Веб-версия обновляется при перезагрузке страницы. На странице релиза можно скачать приложения для телефона и компьютера.',
};

enum UpdateStatus { idle, checking, upToDate, available, error }

/// Shared update state: one automatic check per app start, manual checks from settings.
class UpdateCenter extends ChangeNotifier {
  static UpdateCenter I = UpdateCenter();

  final String currentVersion;
  final UpdatePlatform platform;
  final Future<ReleaseInfo> Function() _fetch;
  final DateTime Function() _now;

  UpdateStatus _status = UpdateStatus.idle;
  ReleaseInfo? _release;
  String? _dismissed;
  DateTime? _lastCheck;
  bool _checking = false;

  UpdateCenter({
    String? currentVersion,
    UpdatePlatform? platform,
    Future<ReleaseInfo> Function()? fetch,
    DateTime Function()? now,
  }) : currentVersion = currentVersion ?? appVersion,
       platform = platform ?? currentUpdatePlatform,
       _fetch = fetch ?? (() => fetchLatestRelease()),
       _now = now ?? DateTime.now;

  UpdateStatus get status => _status;
  ReleaseInfo? get release => _release;
  bool get checking => _checking;
  bool get hasUpdate => _status == UpdateStatus.available && _release != null;
  bool get showBanner => hasUpdate && _dismissed != _release!.version;

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    _status = UpdateStatus.checking;
    notifyListeners();
    try {
      final r = await _fetch();
      _release = r;
      _status = isNewerVersion(r.version, currentVersion) ? UpdateStatus.available : UpdateStatus.upToDate;
      _dismissed = null;
    } catch (_) {
      _status = UpdateStatus.error;
    } finally {
      _checking = false;
      _lastCheck = _now();
      notifyListeners();
    }
  }

  Future<void> checkIfStale({Duration maxAge = const Duration(hours: 6)}) async {
    if (_checking) return;
    final last = _lastCheck;
    if (last != null && _status != UpdateStatus.error && _now().difference(last) < maxAge) return;
    await check();
  }

  void dismiss() {
    final v = _release?.version;
    if (v == null) return;
    _dismissed = v;
    notifyListeners();
  }
}
