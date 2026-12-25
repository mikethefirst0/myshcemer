import 'dart:convert';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'data/content.dart';
import 'host.dart';
import 'logic/store.dart';
import 'palette.dart';
import 'screens/onboarding.dart';
import 'screens/routines.dart';
import 'screens/shell.dart';
import 'screens/today.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Внутри встроенного просмотра браузер запрещает менять адрес страницы.
  setUrlStrategy(null);
  await Content.load();
  Store.I = Store(Content.I);
  await Store.I.load();
  Store.I.wall = await Host.accent();
  runApp(const OporaApp());
  _remind();
  Store.I.addListener(_remind);
  await Host.onOpen(_open);
}

final _nav = GlobalKey<NavigatorState>();

String? _sent;
void _remind() {
  final j = jsonEncode(Store.I.reminders);
  if (j != _sent) Host.remind(_sent = j);
}

void _open(String id) {
  final r = Store.I.routines.where((r) => r.id == id).firstOrNull;
  // Перерыв от сидения ведёт в короткую подборку, проверка мышц остаётся на экране дня.
  final Widget? page = id == '@desk'
      ? const QuickScreen('desk', 'За рабочим столом', 3)
      : r == null
      ? null
      : RoutineScreen(r);
  if (page == null || !Store.I.onboarded) return;
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => _nav.currentState?.push(MaterialPageRoute<void>(builder: (_) => page)),
  );
  WidgetsBinding.instance.scheduleFrame();
}

class OporaApp extends StatelessWidget {
  const OporaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (_, _) => _app(Store.I));

  Widget _app(Store s) {
    Stage.apply(palOf(s.palette, s.wall), black: s.black);
    return MaterialApp(
      navigatorKey: _nav,
      title: nameOf(s.name),
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: switch (Store.I.theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: Store.I.onboarded ? const Shell() : const Onboarding(),
    );
  }
}
