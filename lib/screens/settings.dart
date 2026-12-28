import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointMode;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../ui.dart';

import '../host.dart';
import '../logic/models.dart';
import '../logic/routines.dart';
import '../logic/store.dart';
import '../palette.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/update.dart';
import 'onboarding.dart';
import 'reminders.dart';

/// Открывает раздел «Инвентарь и ограничения» из пустого состояния плана.
Future<void> openGearSettings(BuildContext c) async {
  await go<void>(c, const _Edit(true));
}

/// Открывает Health Connect и объясняет, если система не дала это сделать.
Future<void> openHealth(BuildContext c) async {
  if (!await Host.healthOpen() && c.mounted) toast(c, 'Health Connect открыть не удалось');
}

/// Сохраняет файл копии и запоминает, когда сняты данные. Если файл сохранить не удалось,
/// кладёт копию в буфер обмена. Используется в настройках и в напоминании на экране «Сегодня».
Future<void> saveBackup(BuildContext context) async {
  // at: когда сняты данные, а не когда закрылось окно выбора файла.
  final at = DateTime.now();
  final s = jsonEncode(Store.I.toJson());
  final d = at.toIso8601String().substring(0, 10);
  try {
    final p = await FilePicker.saveFile(fileName: 'myshcemer-$d.json', bytes: Uint8List.fromList(utf8.encode(s)));
    if (p == null) return;
    Store.I.markCopied(at);
    if (context.mounted) toast(context, 'Копия сохранена');
  } catch (_) {
    try {
      await Clipboard.setData(ClipboardData(text: s));
      if (context.mounted) toast(context, 'Файл сохранить не удалось. Копия в буфере обмена.');
    } catch (_) {
      if (context.mounted) toast(context, 'Сохранить копию не удалось.');
    }
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Настройки')),
    body: ListenableBuilder(
      listenable: Store.I,
      builder: (context, _) {
        final s = Store.I;
        final now = DateTime.now();
        // Отметка из будущего (часы перевели назад) не считается последней копией.
        final copied = s.copied != null && !s.copied!.isAfter(now) ? s.copied : null;
        return PageBody(
          children: [
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _row(
                    context,
                    'Профиль и нагрузка',
                    '${plural(s.profile.age, 'год', 'года', 'лет')}, ${s.profile.weight.round()} кг, ${s.profile.days} раза в неделю по ${s.profile.minutes} мин',
                    () => go(context, const _Edit(false)),
                  ),
                  _row(
                    context,
                    'Инвентарь и ограничения',
                    'Что использовать и что беречь',
                    () => go(context, const _Edit(true)),
                  ),
                ],
              ),
            ),
            const H('Оформление'),
            Group(
              options: const {'system': 'Система', 'light': 'Светлая', 'dark': 'Тёмная'},
              value: s.theme,
              onChanged: (v) {
                s.theme = v;
                s.changed();
              },
            ),
            const SizedBox(height: 16),
            _Palettes(s),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text('Чёрный фон', style: context.tt.titleSmall),
              subtitle: Text('Для тёмной темы. На AMOLED экономит заряд', style: context.tt.bodySmall),
              value: s.black,
              onChanged: (v) {
                tick();
                s.black = v;
                s.changed();
              },
            ),
            const H('Тренировка'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  if (Host.android)
                    _switch(context, 'Голосовые подсказки', 'Называет упражнение, сторону и отдых', s.voice, (v) async {
                      if (v && !await Host.voice()) {
                        if (context.mounted) toast(context, noVoice);
                        return;
                      }
                      if (v) Host.say('Голос включён');
                      s.voice = v;
                      s.changed();
                    }),
                  _switch(context, 'Сигналы таймера', 'Три коротких перед концом и длинный в конце', s.beeps, (v) {
                    s.beeps = v;
                    s.changed();
                  }),
                  _switch(
                    context,
                    'Без рук',
                    'После запуска таймера стороны, отдых и подходы упражнения идут сами',
                    s.chain,
                    (v) {
                      s.chain = v;
                      s.changed();
                    },
                  ),
                ],
              ),
            ),
            if (Host.android) ...[
              const H('Health Connect'),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _switch(
                      context,
                      'Записывать тренировки',
                      'Тренировки, прогулки и примерные активные калории',
                      s.health,
                      (v) => _health(context, v),
                    ),
                    if (s.health && s.healthFailed)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Не удалось обновить Health Connect. Проверьте разрешение.',
                              style: context.tt.bodySmall?.copyWith(color: context.cs.error),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => openHealth(context),
                                child: const Text('Открыть Health Connect'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    _row(
                      context,
                      'Что записывается',
                      'Только запись. Данные Health Connect приложение не читает',
                      () => go(context, const HealthInfoScreen()),
                    ),
                  ],
                ),
              ),
              const H('Напоминания'),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _row(
                  context,
                  'Перерывы, тренировка дня и проверка мышц',
                  [
                    s.breaks.on ? 'Перерыв каждые ${s.breaks.every} мин' : 'Перерывы выключены',
                    if (s.planRemind) 'тренировка дня в ${clock(s.planTime)}',
                    if (s.retest) 'повторная проверка в ${clock(s.retestTime)}',
                  ].join(', '),
                  () => go(context, const RemindersScreen()),
                ),
              ),
            ],
            const H('Язык'),
            Group(
              options: const {'sys': 'Как в системе', 'ru': 'Русский', 'en': 'English'},
              value: s.langPref,
              enabled: !s.langBusy,
              onChanged: (v) {
                if (v != s.langPref) s.pickLang(v);
              },
            ),
            if (s.langBusy) _busyNote(context, langLoadingText),
            if (!s.langBusy && s.langFailed != null) _retryNote(langLoadErrorText, () => s.pickLang(s.langFailed!)),
            if (s.langSync)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Язык этого приложения можно менять и в настройках телефона.', style: context.tt.bodySmall),
              ),
            const H('Название приложения'),
            Pick(
              options: {for (final k in appNames.keys) k: k == 'sys' ? 'Как в системе ($systemName)' : appNames[k]!},
              value: s.name,
              enabled: !s.nameBusy,
              onChanged: (v) {
                if (v != s.name) s.pickName(v);
              },
            ),
            if (s.nameBusy) _busyNote(context, nameLoadingText),
            if (!s.nameBusy && s.nameFailed != null) _retryNote(nameErrorText, () => s.pickName(s.nameFailed!)),
            const SizedBox(height: 6),
            Text(
              'Меняется и подпись под иконкой, когда вы свернёте приложение. Рабочий стол может переставить иконку на другое место.',
              style: context.tt.bodySmall,
            ),
            const H('Здоровье'),
            _switch(
              context,
              'Ограничение по здоровью',
              'Не проходить тесты и тренировки, пока не разрешит врач',
              s.redFlags,
              (v) async {
                if (v) {
                  s.redFlags = true;
                  s.changed();
                  return;
                }
                final ok = await confirm(
                  context,
                  'Снять ограничение?',
                  'Тесты и тренировки станут доступны. Снимайте ограничение после осмотра врача.',
                  'Снять',
                );
                if (!ok) return;
                s.redFlags = false;
                s.changed();
              },
            ),
            const H('Данные'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  PendingActionTile(
                    title: Text('Сохранить копию', style: context.tt.titleSmall),
                    subtitle: Text(
                      copied == null ? 'Копии ещё не было' : 'Последняя копия: ${ruDate(copied)}',
                      style: context.tt.bodySmall,
                    ),
                    onTap: () => saveBackup(context),
                  ),
                  PendingActionTile(
                    title: Text('Восстановить из копии', style: context.tt.titleSmall),
                    subtitle: Text('Заменит текущие данные', style: context.tt.bodySmall),
                    onTap: () => _import(context),
                  ),
                  if (s.canUndoImport)
                    PendingActionTile(
                      leading: Icon(Icons.undo_rounded, color: context.cs.primary),
                      title: Text('Вернуть прежние данные', style: context.tt.titleSmall),
                      subtitle: Text('Отменить восстановление из копии', style: context.tt.bodySmall),
                      chevron: false,
                      onTap: () => _undoImport(context),
                    ),
                  _row(context, 'Удалить все данные', 'Вернёт приложение к началу', () async {
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    if (await confirm(
                      context,
                      'Удалить все данные?',
                      'Тесты, тренировки, комплексы, профиль и записи в Health Connect исчезнут. Сразу после удаления можно нажать «Вернуть».',
                      'Удалить',
                      danger: true,
                    )) {
                      nav.popUntil((r) => r.isFirst);
                      s.reset();
                      undoMessenger(messenger, 'Все данные удалены', () => Store.I.undoReset());
                    }
                  }),
                ],
              ),
            ),
            Text('Всё хранится на этом устройстве. Аккаунта, рекламы и сбора данных нет.', style: context.tt.bodySmall),
            const UpdateSettingsSection(),
            const H('Открытые материалы'),
            for (final (t, d, u) in const [
              (
                'Рисунки дополнительных упражнений',
                'flow-exercise-dataset. Рисунки CC0, созданы ИИ. Данные MIT, © 2026 Hasan Emir Yıldırım.',
                'https://github.com/ozansozuozgit/flow-exercise-dataset',
              ),
              (
                'Тексты дополнительных упражнений',
                'exercises-dataset, MIT.',
                'https://github.com/hasaneyldrm/exercises-dataset',
              ),
              (
                'Карта мышц',
                'react-native-body-highlighter, MIT, © 2022 ELABBASSI Hicham.',
                'https://github.com/HichamELBSI/react-native-body-highlighter',
              ),
              ('Таблица энергозатрат', '2024 Adult Compendium of Physical Activities.', 'https://pacompendium.com/'),
              ('Шрифт Golos Text', 'SIL Open Font License 1.1.', 'https://github.com/googlefonts/golos-text'),
            ])
              AppCard(
                onTap: () => openUrl(context, u),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t, style: context.tt.titleSmall),
                          const SizedBox(height: 3),
                          Text(d, style: context.tt.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.open_in_new, size: 19, color: context.cs.primary),
                  ],
                ),
              ),
            TextButton(
              onPressed: () =>
                  showLicensePage(context: context, applicationName: nameOf(s.name), applicationVersion: appVersion),
              child: const Text('Лицензии компонентов'),
            ),
          ],
        );
      },
    ),
  );

  /// Ход ожидания ответа платформы: спиннер 18dp и подпись под выбором.
  Widget _busyNote(BuildContext c, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr(text))),
        const SizedBox(width: 8),
        Flexible(child: Text(text, style: c.tt.bodySmall)),
      ],
    ),
  );

  /// Сообщение о сбое с кнопкой повтора (≥ 48dp) под выбором.
  Widget _retryNote(String text, VoidCallback retry) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Warn(
      [text],
      action: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: retry,
          icon: const Icon(Icons.refresh_rounded, size: 19),
          label: const Text('Повторить'),
        ),
      ),
    ),
  );

  Future<void> _health(BuildContext context, bool on) async {
    final s = Store.I;
    if (!on) {
      s.health = false;
      s.healthFailed = false;
      return s.changed();
    }
    var st = await Host.health();
    if (st == 'off') {
      await Host.healthAsk();
      st = await Host.health();
    }
    if (!context.mounted) return;
    if (st == 'on') {
      s.health = true;
      s.healthFailed = false;
      s.changed();
    }
    toast(context, switch (st) {
      'on' => 'Новые тренировки будут попадать в Health Connect',
      'off' => 'Разрешение не выдано. Его можно дать в настройках Health Connect',
      'update' => 'Обновите Health Connect и включите запись снова',
      _ => 'На этом телефоне нет Health Connect',
    });
  }

  Widget _switch(BuildContext c, String t, String s, bool v, FutureOr<void> Function(bool) f) => PendingSwitchTile(
    title: Text(t, style: c.tt.titleSmall),
    subtitle: Text(s, style: c.tt.bodySmall),
    value: v,
    onChanged: (x) {
      tick();
      return f(x);
    },
  );

  Widget _row(BuildContext c, String t, String s, VoidCallback f) => ListTile(
    title: Text(t, style: c.tt.titleSmall),
    subtitle: Text(s, style: c.tt.bodySmall),
    trailing: const Icon(Icons.chevron_right),
    onTap: f,
  );

  Future<void> _undoImport(BuildContext context) async {
    final s = Store.I;
    if (!s.undoImport()) return;
    await Host.setName(s.name);
    final ok = await s.applyLang();
    if (context.mounted) toast(context, ok ? 'Прежние данные возвращены' : langLoadErrorText);
  }

  Future<void> _import(BuildContext context) async {
    String? text;
    try {
      final f = await FilePicker.pickFiles();
      if (f.isEmpty) return;
      text = utf8.decode(await f.first.readAsBytes());
    } catch (_) {
      text = null;
    }
    if (!context.mounted) return;
    if (text == null) return toast(context, 'Файл прочитать не удалось');
    if (!await confirm(
      context,
      'Восстановить данные?',
      'Текущие результаты будут заменены.',
      'Заменить',
      danger: true,
    )) {
      return;
    }
    try {
      Store.I.importJson(text);
      await Host.setName(Store.I.name);
      final ok = await Store.I.applyLang();
      if (context.mounted) toast(context, ok ? 'Данные восстановлены' : langLoadErrorText);
    } catch (_) {
      if (context.mounted) toast(context, 'Это не копия данных приложения. Ничего не изменилось.');
    }
  }
}

/// Что уходит в Health Connect. Этот же экран система открывает по ссылке «Политика конфиденциальности».
class HealthInfoScreen extends StatelessWidget {
  const HealthInfoScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Health Connect')),
    body: PageBody(
      max: 620,
      children: [
        const H('Что записывается'),
        const Bullet('Каждая сохранённая тренировка, прогулка и пробежка: начало, конец, вид и название.'),
        const Bullet(
          'Активные калории. Это оценка по таблице энергозатрат за вычетом расхода в покое, а не измерение.',
        ),
        const H('Чего приложение не делает'),
        const Bullet('Не читает данные Health Connect: разрешения на чтение не запрашиваются.'),
        const Bullet('Никуда не отправляет данные: у приложения нет сервера и аккаунта.'),
        const Bullet('Не передаёт в Health Connect тесты, дневник боли и профиль.'),
        const SizedBox(height: 12),
        Text(
          'Удаление записи на экране «Прогресс» или в настройках удаляет её и из Health Connect. Тренировки, сделанные до включения, не переносятся.',
          style: context.tt.bodySmall,
        ),
        const SizedBox(height: 16),
        if (Host.android)
          OutlinedButton(onPressed: () => openHealth(context), child: const Text('Открыть Health Connect')),
      ],
    ),
  );
}

/// Палитры с живой миниатюрой сцены.
class _Palettes extends StatelessWidget {
  final Store s;
  const _Palettes(this.s);
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final p in [...palettes, if (s.wall != null) Pal.wallpaper(s.wall!)])
          Padding(padding: const EdgeInsets.only(right: 10), child: _tile(context, p)),
      ],
    ),
  );

  Widget _tile(BuildContext context, Pal p) {
    final on = Stage.pal.id == p.id;
    return Semantics(
      button: true,
      selected: on,
      label: tr('Палитра ${p.name}'),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          tick();
          s.palette = p.id;
          s.changed();
        },
        child: SizedBox(
          width: 84,
          child: Column(
            children: [
              SpringBuilder(
                value: on ? 1 : 0,
                builder: (_, v, _) => Container(
                  height: 104,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20 + 6 * v),
                    border: Border.all(width: 2.5, color: context.cs.onSurface.withValues(alpha: v.clamp(0, 1))),
                  ),
                  child: CustomPaint(size: Size.infinite, painter: _PalPainter(p, 15 + 6 * v)),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(p.name, style: on ? context.tt.titleSmall : context.tt.labelMedium),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Маленькая фигура в выпаде: корпус, рабочая мышца, лента и опорный цвет темы.
class _PalPainter extends CustomPainter {
  final Pal p;
  final double r;
  _PalPainter(this.p, this.r);
  @override
  void paint(Canvas c, Size s) {
    c.clipRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)));
    c.drawPaint(Paint()..color = p.bg);
    c.drawRect(Rect.fromLTWH(0, s.height * .8, s.width, s.height * .2), Paint()..color = p.seed);
    c.drawRect(Rect.fromLTWH(0, s.height * .8, s.width * .38, s.height * .2), Paint()..color = p.accent);
    final k = s.width / 74;
    Offset o(double x, double y) => Offset(x * k, y * k);
    void limb(List<Offset> l, Color col, double w) => c.drawPoints(
      PointMode.polygon,
      l,
      Paint()
        ..color = col
        ..strokeWidth = w * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    limb([o(35, 46), o(22, 57), o(12, 70)], Stage.far, 6);
    limb([o(36, 25), o(35, 45)], Stage.cream, 10);
    c.drawCircle(o(38, 12), 6.5 * k, Paint()..color = Stage.cream);
    limb([o(36, 46), o(52, 50)], p.muscle, 8);
    limb([o(52, 50), o(51, 70)], Stage.cream, 6);
    limb([o(37, 25), o(48, 32), o(58, 26)], Stage.cream, 5);
    limb([o(58, 26), o(66, 14)], p.band, 3);
  }

  @override
  bool shouldRepaint(_PalPainter o) => o.p.id != p.id || o.p.bg != p.bg || o.r != r;
}

String _profileKey(Profile p) {
  final j = p.toJson();
  j['equipment'] = [...p.equipment]..sort();
  j['cautions'] = [...p.cautions]..sort();
  return jsonEncode(j);
}

class _Edit extends StatefulWidget {
  final bool gear;
  const _Edit(this.gear);
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  final p = Profile.fromJson(Store.I.profile.toJson());
  late final String _initial;

  @override
  void initState() {
    super.initState();
    _initial = _profileKey(p);
  }

  bool get _dirty => _profileKey(p) != _initial;

  Future<void> _exit() async {
    final nav = Navigator.of(context);
    if (!_dirty) {
      nav.pop();
      return;
    }
    final ok = await confirm(context, 'Выйти без сохранения?', 'Изменения не сохранятся.', 'Выйти', danger: true);
    if (ok && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      appBar: AppBar(title: Text(widget.gear ? 'Инвентарь и ограничения' : 'Профиль')),
      body: PageBody(
        max: 620,
        children: [
          widget.gear
              ? GearFields(p, onChanged: () => setState(() {}))
              : ProfileFields(p, onChanged: () => setState(() {})),
          FilledButton(
            onPressed: () {
              Store.I
                ..profile = p
                ..changed();
              Navigator.pop(context);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: page,
    );
  }
}
