import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'data/content.dart';
import 'logic/store.dart';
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
  runApp(const OporaApp());
}

class OporaApp extends StatelessWidget {
  const OporaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.I,
        builder: (_, _) => MaterialApp(
          title: 'Опора',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: switch (Store.I.theme) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
          home: Store.I.onboarded ? const Shell() : const Onboarding(),
        ),
      );
}
