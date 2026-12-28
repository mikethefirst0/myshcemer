import '../ui.dart';

import '../data/content.dart';
import '../host.dart';
import '../l10n.dart';
import '../palette.dart';
import '../logic/models.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import 'shell.dart';

const redFlags = [
  'боль или давление в груди, одышка в покое, обмороки',
  'недавняя травма, операция, перелом или подозрение на них',
  'онемение, нарастающая слабость, «подкашивается» нога или выпадают предметы',
  'онемение в промежности, новые проблемы с мочеиспусканием или стулом (это повод для скорой)',
  'отёк, покраснение и боль в икре одной ноги',
  'лихорадка, необъяснимая потеря веса, сильная ночная боль',
  'осложнения беременности или запрет врача на нагрузку',
];

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int _step = 0;
  bool? _flag;
  final p = Profile.fromJson(Store.I.profile.toJson());

  void _finish() {
    Store.I
      ..profile = p
      ..redFlags = _flag == true
      ..onboarded = true
      ..changed();
  }

  /// Красные флаги: не ведём к тестам и программе, а сразу открываем «Знания».
  void _readOnly() {
    _finish();
    WidgetsBinding.instance.addPostFrameCallback((_) => shellKey.currentState?.tab(4));
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Switches the interface language; on failure keeps the current one and offers a retry.
  Future<void> _toggleLang() async {
    final ok = await Store.I.pickLang(lang == 'ru' ? 'en' : 'ru');
    if (ok || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(langLoadErrorText),
          duration: const Duration(seconds: 6),
          persist: false,
          action: SnackBarAction(label: tr('Повторить'), onPressed: () => _toggleLang()),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.I,
    builder: (context, _) => PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) setState(() => _step--);
      },
      child: StagePage(
        listKey: ValueKey(_step),
        title: nameOf(Store.I.name),
        leading: _step == 0
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: tr('Назад'),
                onPressed: () => setState(() => _step--),
              ),
        actions: _step > 0
            ? null
            : [
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Stage.cream),
                  onPressed: Store.I.langBusy ? null : _toggleLang,
                  icon: Store.I.langBusy
                      ? SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Stage.cream,
                            semanticsLabel: tr(langLoadingText),
                          ),
                        )
                      : const Icon(Icons.language, size: 19),
                  label: Text(lang == 'ru' ? 'English' : 'Русский'),
                ),
                const SizedBox(width: 8),
              ],
        bottom: Segments(3, _step),
        stage: _step == 0
            ? AnimView(
                'f:bird_dog',
                label: 'Упражнение на четвереньках',
                height: context.wide ? 320 : 250,
                controls: false,
              )
            : const SizedBox(height: 4),
        max: 620,
        children: [
          ...switch (_step) {
            0 => _safety(),
            1 => _me(),
            _ => _gear(),
          },
          const SizedBox(height: 12),
          if (_step == 0 && _flag == true)
            FilledButton.icon(
              onPressed: _readOnly,
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Открыть «Знания»'),
            )
          else
            FilledButton(
              onPressed: _step == 0 && _flag == null ? null : () => _step < 2 ? setState(() => _step++) : _finish(),
              child: Text(_step < 2 ? 'Дальше' : 'Начать'),
            ),
        ],
      ),
    ),
  );

  List<Widget> _safety() => [
    Text('Найдите и укрепите слабые мышцы', style: context.tt.headlineMedium),
    const SizedBox(height: 10),
    Text(
      'Домашние тесты дают ориентир по силе и выносливости. Они не ставят диагноз и не заменяют осмотр. По результатам приложение соберёт тренировки.',
      style: context.tt.bodyLarge,
    ),
    const H('Есть ли у вас сейчас что-то из этого?'),
    for (final f in redFlags) Bullet(f[0].toUpperCase() + f.substring(1)),
    const SizedBox(height: 8),
    Pick<bool?>(
      options: const {false: 'Нет, ничего', true: 'Да, что-то есть'},
      value: _flag,
      onChanged: (v) => setState(() => _flag = v),
    ),
    if (_flag == true) ...[
      const SizedBox(height: 14),
      const Warn([
        'Сначала покажитесь врачу. До этого не проходите тесты и не начинайте программу.',
        'При боли в груди, внезапной слабости или проблемах с мочеиспусканием звоните 103 или 112.',
        'Раздел «Знания» можно читать и сейчас.',
      ]),
    ],
  ];

  List<Widget> _me() => [
    Text('О вас', style: context.tt.headlineMedium),
    const SizedBox(height: 6),
    Text('Нужно для норм тестов и расчёта калорий. Данные остаются на устройстве.', style: context.tt.bodyMedium),
    ProfileFields(p, onChanged: () => setState(() {})),
  ];

  List<Widget> _gear() => [
    Text('Инвентарь и ограничения', style: context.tt.headlineMedium),
    GearFields(p, onChanged: () => setState(() {})),
  ];
}

class ProfileFields extends StatelessWidget {
  final Profile p;
  final VoidCallback onChanged;
  const ProfileFields(this.p, {super.key, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final y = DateTime.now().year;
    void set(VoidCallback f) {
      f();
      onChanged();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const H('Пол'),
        Pick(
          options: const {true: 'Мужской', false: 'Женский'},
          value: p.male,
          onChanged: (v) => set(() => p.male = v),
        ),
        H('Год рождения: ${p.birthYear}'),
        _Stepper(
          value: p.birthYear.toDouble(),
          min: y - 95.0,
          max: y - 14.0,
          onChanged: (v) => set(() => p.birthYear = v.round()),
        ),
        H('Вес: ${p.weight.round()} кг'),
        _Stepper(value: p.weight, min: 35, max: 180, onChanged: (v) => set(() => p.weight = v.roundToDouble())),
        const H('Опыт силовых тренировок'),
        Pick(
          options: const {0: 'Почти нет', 1: 'Меньше года', 2: 'Больше года'},
          value: p.level,
          onChanged: (v) => set(() => p.level = v),
        ),
        const H('Тренировок в неделю'),
        Pick(options: const {2: '2', 3: '3', 4: '4'}, value: p.days, onChanged: (v) => set(() => p.days = v)),
        const H('Длина тренировки'),
        Pick(
          options: const {10: '10 мин', 15: '15 мин', 25: '25 мин', 35: '35 мин', 45: '45 мин'},
          value: p.minutes,
          onChanged: (v) => set(() => p.minutes = v),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  final double value, min, max;
  final ValueChanged<double> onChanged;
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton.outlined(
        tooltip: tr('Меньше'),
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      Expanded(
        child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ),
      IconButton.outlined(
        tooltip: tr('Больше'),
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ],
  );
}

class GearFields extends StatelessWidget {
  final Profile p;
  final VoidCallback onChanged;
  const GearFields(this.p, {super.key, required this.onChanged});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const H('Что есть под рукой'),
      MultiPick(
        options: {
          for (final e in equipmentNames.entries)
            if (e.key != 'none') e.key: e.value,
        },
        value: p.equipment,
        onChanged: onChanged,
      ),
      const H('Что сейчас болит или требует осторожности'),
      MultiPick(options: cautionNames, value: p.cautions, onChanged: onChanged),
      const SizedBox(height: 10),
      Text(
        'Упражнения с пометкой для этих зон не попадут в план. В каталоге они останутся с предупреждением.',
        style: context.tt.bodySmall,
      ),
      const SizedBox(height: 12),
    ],
  );
}
