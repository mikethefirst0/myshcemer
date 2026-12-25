import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Варианты названия. Ключ совпадает с именем псевдонима в AndroidManifest.
const appNames = {'sys': '', 'ru': 'Мышцемер', 'myo': 'MyoScout', 'muscle': 'MuscleScout', 'strong': 'StrongSpot'};

String get systemName => PlatformDispatcher.instance.locale.languageCode == 'ru' ? 'Мышцемер' : 'MyoScout';
String nameOf(String id) => id == 'sys' ? systemName : appNames[id] ?? systemName;

/// Связь с Android: подпись под иконкой и цвет обоев.
class Host {
  static const _ch = MethodChannel('opora/host');
  static bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> setName(String id) async {
    if (!android) return true;
    try {
      await _ch.invokeMethod('name', appNames.containsKey(id) ? id : 'sys');
      return true;
    } catch (_) {
      return false;
    }
  }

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
