import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/models.dart';
import '../logic/store.dart';
import '../widgets/common.dart';
import 'onboarding.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Настройки')),
    body: ListenableBuilder(
      listenable: Store.I,
      builder: (context, _) {
        final s = Store.I;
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
            Pick(
              options: const {'system': 'Как в системе', 'light': 'Светлая', 'dark': 'Тёмная'},
              value: s.theme,
              onChanged: (v) {
                s.theme = v;
                s.changed();
              },
            ),
            const H('Данные'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _row(context, 'Сохранить копию', 'Файл со всеми результатами', () => _export(context)),
                  _row(context, 'Восстановить из копии', 'Заменит текущие данные', () => _import(context)),
                  _row(context, 'Удалить все данные', 'Вернёт приложение к началу', () async {
                    final nav = Navigator.of(context);
                    if (await confirm(
                      context,
                      'Удалить все данные?',
                      'Тесты, тренировки и настройки исчезнут. Отменить нельзя.',
                      'Удалить',
                    )) {
                      nav.popUntil((r) => r.isFirst);
                      s.reset();
                    }
                  }),
                ],
              ),
            ),
            Text('Всё хранится на этом устройстве. Аккаунта, рекламы и сбора данных нет.', style: context.tt.bodySmall),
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
                  showLicensePage(context: context, applicationName: 'Мышцемер', applicationVersion: '1.1.0'),
              child: const Text('Лицензии компонентов'),
            ),
          ],
        );
      },
    ),
  );

  Widget _row(BuildContext c, String t, String s, VoidCallback f) => ListTile(
    title: Text(t, style: c.tt.titleSmall),
    subtitle: Text(s, style: c.tt.bodySmall),
    trailing: const Icon(Icons.chevron_right),
    onTap: f,
  );

  Future<void> _export(BuildContext context) async {
    final s = jsonEncode(Store.I.toJson());
    final d = DateTime.now().toIso8601String().substring(0, 10);
    try {
      final p = await FilePicker.saveFile(fileName: 'myshcemer-$d.json', bytes: Uint8List.fromList(utf8.encode(s)));
      if (context.mounted && p != null) toast(context, 'Копия сохранена');
    } catch (_) {
      try {
        await Clipboard.setData(ClipboardData(text: s));
        if (context.mounted) toast(context, 'Файл сохранить не удалось. Копия в буфере обмена.');
      } catch (_) {
        if (context.mounted) toast(context, 'Сохранить копию не удалось.');
      }
    }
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
    if (!await confirm(context, 'Восстановить данные?', 'Текущие результаты будут заменены.', 'Заменить')) return;
    try {
      Store.I.importJson(text);
      if (context.mounted) toast(context, 'Данные восстановлены');
    } catch (_) {
      if (context.mounted) toast(context, 'Это не копия «Опоры». Данные не изменились.');
    }
  }
}

class _Edit extends StatefulWidget {
  final bool gear;
  const _Edit(this.gear);
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  final p = Profile.fromJson(Store.I.profile.toJson());
  @override
  Widget build(BuildContext context) => Scaffold(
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
}
