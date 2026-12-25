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
