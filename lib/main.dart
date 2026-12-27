import 'dart:convert';

import 'package:flutter_web_plugins/url_strategy.dart';

import 'ui.dart';

import 'data/content.dart';
import 'host.dart';
import 'l10n.dart';
import 'logic/health.dart';
import 'logic/models.dart';
import 'logic/store.dart';
import 'palette.dart';
import 'screens/onboarding.dart';
import 'screens/pain.dart';
import 'screens/routines.dart';
import 'screens/settings.dart';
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
  await Store.I.syncLang();
  Store.I.wall = await Host.accent();
  runApp(const OporaApp());
  _sync();
  Store.I.addListener(_sync);
  Store.onWorkout = _health;
  // За ночь план дня меняется: виджет и напоминания обновляются при возврате в приложение.
  // Язык приложения могли сменить в настройках телефона.
  _life = AppLifecycleListener(
    onResume: () {
      Store.I.syncLang();
      _sync();
    },
  );
  WidgetsBinding.instance.addObserver(_locales);
  await Host.onOpen(openLink);
  // Разрешение могли отозвать в настройках Health Connect.
  if (Store.I.health && await Host.health() != 'on') {
    Store.I.health = false;
    Store.I.changed();
  }
}

// ignore: unused_element
AppLifecycleListener? _life;

/// Язык сменился, пока приложение открыто: интерфейс переключается сразу.
class _Locales with WidgetsBindingObserver {
  @override
  void didChangeLocales(List<Locale>? locales) => Store.I.syncLang();
}

final _locales = _Locales();

void _health(Workout w, bool added) {
  if (!Store.I.health) return;
  if (added) {
    Host.healthWrite(jsonEncode(healthRecord(w, Store.I.profile.weight)));
  } else {
    Host.healthDelete(healthId(w));
  }
}

String? _shown;
void _sync() {
  _remind();
  final j = jsonEncode(Store.I.homeWidget);
  if (j != _shown) Host.widget(_shown = j);
}

final _nav = GlobalKey<NavigatorState>();
final _shell = GlobalKey<ShellState>();

String? _sent;
void _remind() {
  final j = jsonEncode(Store.I.reminders);
  if (j != _sent) Host.remind(_sent = j);
}

/// Переход из уведомления, виджета или быстрого действия значка.
void openLink(String id) {
  if (!Store.I.onboarded) return;
  // Виджет на рабочем столе и напоминание о проверке открывают вкладку «Сегодня».
  if (id == '@today' || id == '@test') {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nav.currentState?.popUntil((r) => r.isFirst);
      _shell.currentState?.tab(0);
    });
    WidgetsBinding.instance.scheduleFrame();
    return;
  }
  // Быстрые действия значка: отметка боли и запись пробежки открываются листом поверх текущего экрана.
  if (id == '@pain' || id == '@run') {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _nav.currentContext;
      if (c == null) return;
      id == '@pain' ? showPainSheet(c) : showWalkSheet(c, run: true);
    });
    WidgetsBinding.instance.scheduleFrame();
    return;
  }
  final r = Store.I.routines.where((r) => r.id == id).firstOrNull;
  // Перерыв от сидения ведёт в короткую подборку, проверка мышц остаётся на экране дня.
  final Widget? page = id == '@desk'
      ? const QuickScreen('desk', 'За рабочим столом', 3)
      : id == '@health'
      ? const HealthInfoScreen()
      : r == null
      ? null
      : RoutineScreen(r);
  if (page == null) return;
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
      // Смена языка пересобирает все экраны: в них уже лежат тексты на прежнем языке.
      key: ValueKey(lang),
      navigatorKey: _nav,
      // Встроенные надписи Material: выбор времени, лицензии, подсказки для чтения с экрана.
      locale: Locale(lang),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      title: nameOf(s.name),
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: switch (Store.I.theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: Store.I.onboarded ? Shell(key: _shell) : const Onboarding(),
    );
  }
}
