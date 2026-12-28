import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';

/// Версия приложения. Совпадение с pubspec.yaml проверяет тест.
const appVersion = '1.7.0';

/// Варианты названия. Ключ совпадает с именем псевдонима в AndroidManifest.
const appNames = {'sys': '', 'ru': 'Мышцемер', 'myo': 'MyoScout', 'muscle': 'MuscleScout', 'strong': 'StrongSpot'};

String get systemName => PlatformDispatcher.instance.locale.languageCode == 'ru' ? 'Мышцемер' : 'MyoScout';
String nameOf(String id) => id == 'sys' ? systemName : appNames[id] ?? systemName;

const noVoice = 'В телефоне нет русского голоса. Добавьте его в настройках синтеза речи.';

/// Связь с Android: подпись под иконкой и цвет обоев.
class Host {
  static const _ch = MethodChannel('opora/host');
  static bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _call<T>(String m, [Object? a]) async {
    if (!android) return null;
    try {
      return await _ch.invokeMethod<T>(m, a);
    } catch (_) {
      return null;
    }
  }

  /// Произносит подсказку, обрывая предыдущую.
  static void say(String text) => _call<void>('say', [tr(text), speechTag]);

  /// Сигнал таймера: короткий в отсчёте, длинный в конце.
  static void beep([bool long = false]) => _call<void>('beep', long);
  static void hush() => _call<void>('hush');

  /// Есть ли в телефоне голос для языка интерфейса.
  static Future<bool> voice() async => await _call<bool>('voice', speechTag) ?? false;

  /// Health Connect: none нет службы, update её нужно обновить, off нет разрешений, on можно писать.
  static Future<String> health() async => await _call<String>('health') ?? 'none';
  static Future<bool> healthAsk() async => await _call<bool>('healthAsk') ?? false;
  static Future<bool> healthOpen() async => await _call<bool>('healthOpen') ?? false;
  static Future<bool> healthWrite(String json) async => await _call<bool>('healthWrite', json) ?? false;
  static Future<bool> healthDelete(String id) async => await _call<bool>('healthDelete', id) ?? false;

  /// Язык приложения из настроек системы: метка языка, пустая строка для «как в системе», null до Android 13.
  static Future<String?> lang() => _call<String>('lang');

  /// Записывает язык приложения в настройки системы. До Android 13 ничего не делает и возвращает false.
  static Future<bool> setLang(String tag) async => await _call<bool>('setLang', tag) ?? false;

  /// Тексты для виджета на рабочем столе.
  static void widget(String json) => _call<void>('widget', json);

  static Future<bool> setName(String id) async {
    if (!android) return true;
    try {
      await _ch.invokeMethod('name', appNames.containsKey(id) ? id : 'sys');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Downloads an update APK and opens the system installer.
  /// Returns started, permission, failed, busy, or missing.
  static Future<String> installUpdate(String url) async => await _call<String>('updateInstall', url) ?? 'failed';

  /// Передаёт системе расписание напоминаний.
  static Future<void> remind(String json) async {
    if (!android) return;
    try {
      await _ch.invokeMethod('remind', json);
    } catch (_) {}
  }

  /// Спрашивает разрешение на уведомления, если его ещё нет.
  static Future<bool> askNotify() async {
    try {
      return await _ch.invokeMethod<bool>('askNotify') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Whether system notifications are allowed. Unknown or unsupported replies are treated as allowed
  /// so the app never shows a false warning.
  static Future<bool> notifyAllowed() async => await _call<bool>('notify') ?? true;

  /// Opens the system notification settings for this app. Returns false when the system refused.
  static Future<bool> openNotify() async => await _call<bool>('notifyOpen') ?? false;

  /// Открытие комплекса из уведомления: и при запуске, и в уже работающем приложении.
  static Future<void> onOpen(void Function(String id) f) async {
    if (!android) return;
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'open') f(c.arguments as String);
    });
    try {
      final id = await _ch.invokeMethod<String>('opened');
      if (id != null) f(id);
    } catch (_) {}
  }

  static Future<Color?> accent() async {
    if (!android) return null;
    try {
      final v = await _ch.invokeMethod<int>('accent');
      return v == null ? null : Color(v);
    } catch (_) {
      return null;
    }
  }
}
