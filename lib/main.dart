import 'dart:async';
import 'dart:convert';

import 'package:flutter_web_plugins/url_strategy.dart';

import 'ui.dart';

import 'data/content.dart';
import 'host.dart';
import 'l10n.dart';
import 'logic/active_reminder.dart';
import 'logic/health.dart';
import 'logic/models.dart';
import 'logic/store.dart';
import 'logic/updater.dart';
import 'palette.dart';
import 'screens/onboarding.dart';
import 'screens/pain.dart';
import 'screens/player.dart';
import 'screens/routines.dart';
import 'screens/settings.dart';
import 'screens/shell.dart';
import 'screens/today.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/safety.dart';

AppLifecycleListener? _updatesLife;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Внутри встроенного просмотра браузер запрещает менять адрес страницы.
  setUrlStrategy(null);
  runApp(const Bootstrap());
  // Check GitHub in the background; returning to the app retries after six hours or after an error.
  unawaited(UpdateCenter.I.checkIfStale());
  _updatesLife?.dispose();
  _updatesLife = AppLifecycleListener(onResume: () => unawaited(UpdateCenter.I.checkIfStale()));
}

/// Запуск приложения: загрузка, экран ошибки с повтором и сам интерфейс.
class Bootstrap extends StatefulWidget {
  /// Загрузка данных. В тестах её можно подменить.
  final Future<void> Function()? boot;
  const Bootstrap({super.key, this.boot});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

enum _Phase { loading, error, ready }

class _BootstrapState extends State<Bootstrap> {
  _Phase _phase = _Phase.loading;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (_phase != _Phase.loading) setState(() => _phase = _Phase.loading);
    try {
      await (widget.boot ?? _boot)();
      if (!mounted) return;
      setState(() => _phase = _Phase.ready);
      // Ссылки из уведомлений и виджета открываются, когда оболочка уже на экране.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Host.onOpen(openLink);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _Phase.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _Phase.ready) return const OporaApp();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _phase == _Phase.loading ? const _Loading() : _startError(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _startError(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline_rounded, size: 44, color: context.cs.primary),
        const SizedBox(height: 16),
        Text('Не удалось загрузить данные приложения.', textAlign: TextAlign.center, style: context.tt.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Проверьте подключение к интернету и попробуйте ещё раз.',
          textAlign: TextAlign.center,
          style: context.tt.bodyMedium,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _start,
          style: FilledButton.styleFrom(minimumSize: const Size(180, 52)),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Повторить'),
        ),
      ],
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 44,
        height: 44,
        child: CircularProgressIndicator(strokeWidth: 4, semanticsLabel: tr('Загрузка…')),
      ),
      const SizedBox(height: 16),
      ExcludeSemantics(child: Text('Загрузка…', style: context.tt.bodyLarge)),
    ],
  );
}

/// Загружает содержимое, данные и применяет системные настройки Android.
Future<void> _boot() async {
  await Content.load();
  Store.I = Store(Content.I);
  await Store.I.load();
  // The stored or system language may need content that failed to load: show the startup error.
  if (!await Store.I.syncLang()) throw StateError('app language content failed to load');
  Store.I.wall = await Host.accent();
  _wire();
  // Разрешение могли отозвать в настройках Health Connect, пока приложение закрыто.
  await Store.I.recheckHealth();
  await Store.I.recheckNotify();
}

/// Подключает синхронизацию плана, напоминаний, виджета и языка. Повтор после сбоя не дублирует подписки.
bool _wired = false;
void _wire() {
  if (_wired) return;
  _wired = true;
  _sync();
  Store.I.addListener(_sync);
  Store.onWorkout = _health;
  // За ночь план дня меняется: виджет и напоминания обновляются при возврате в приложение.
  // Язык приложения могли сменить в настройках телефона.
  _life = AppLifecycleListener(
    onResume: () {
      _inFront = true;
      Store.I.recheckHealth();
      Store.I.recheckNotify();
      Store.I.syncLang();
      _sync();
    },
    // The player saves the last mark without notifying the store: read the fresh draft when leaving.
    onHide: _toBackground,
    onPause: _toBackground,
  );
  WidgetsBinding.instance.addObserver(_locales);
}

// ignore: unused_element
AppLifecycleListener? _life;

/// Whether the app is in front. The unfinished workout reminder is scheduled only in the background.
bool _inFront = true;

void _toBackground() {
  if (!_inFront) return;
  _inFront = false;
  _remind();
}

/// Язык сменился, пока приложение открыто: интерфейс переключается сразу.
class _Locales with WidgetsBindingObserver {
  @override
  void didChangeLocales(List<Locale>? locales) => Store.I.syncLang();
}

final _locales = _Locales();

Future<void> _health(Workout w, bool added) async {
  if (!Store.I.health) return;
  final ok = added
      ? await Host.healthWrite(jsonEncode(healthRecord(w, Store.I.profile.weight)))
      : await Host.healthDelete(healthId(w));
  // Пока шёл ответ, запись могли выключить или данные сбросить: устаревшая ошибка не нужна.
  if (!Store.I.health) return;
  Store.I.healthResult(ok);
}

String? _shown;
void _sync() {
  _remind();
  final j = jsonEncode(Store.I.homeWidget);
  if (j != _shown) Host.widget(_shown = j);
}

final _nav = GlobalKey<NavigatorState>();

String? _sent;
void _remind() {
  final j = jsonEncode(remindersForHost(Store.I.reminders, foreground: _inFront));
  if (j != _sent) Host.remind(_sent = j);
}

/// Переход из уведомления, виджета или быстрого действия значка.
void openLink(String id) {
  if (!Store.I.onboarded) return;
  // Напоминание о незаконченной тренировке сразу продолжает её, пока черновик можно возобновить.
  if (id == '@active') {
    final a = Store.I.active;
    if (a != null && a.resumable(DateTime.now())) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _nav.currentContext;
        _nav.currentState?.popUntil((r) => r.isFirst);
        shellKey.currentState?.tab(0);
        if (c != null && c.mounted) startGuarded(c, () => go(c, Player.resume(a)));
      });
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    id = '@today';
  }
  // Виджет на рабочем столе, напоминание о проверке и о тренировке дня открывают вкладку «Сегодня».
  if (id == '@today' || id == '@test' || id == '@plan') {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nav.currentState?.popUntil((r) => r.isFirst);
      shellKey.currentState?.tab(0);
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
      home: Store.I.onboarded ? Shell(key: shellKey) : const Onboarding(),
    );
  }
}
