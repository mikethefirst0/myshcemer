import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'data/content.dart';
import 'host.dart';
import 'logic/store.dart';
import 'palette.dart';
import 'screens/onboarding.dart';
import 'screens/shell.dart';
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
}

class OporaApp extends StatelessWidget {
  const OporaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (_, _) => _app(Store.I),
  );

  Widget _app(Store s) {
    Stage.apply(palOf(s.palette, s.wall), black: s.black);
    return MaterialApp(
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
