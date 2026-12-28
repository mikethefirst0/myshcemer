import 'dart:math' as math;

import '../ui.dart';

import '../data/content.dart';
import '../host.dart';
import '../palette.dart';
import '../logic/active.dart';
import '../logic/backup.dart';
import '../logic/models.dart';
import '../logic/planner.dart';
import '../logic/runload.dart';
import '../logic/store.dart';
import '../widgets/anim_view.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/safety.dart';
import '../widgets/update.dart';
import 'exercise.dart';
import 'pain.dart';
import 'player.dart';
import 'reminders.dart';
import 'routines.dart';
import 'runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'test_run.dart';

List<String> quickQueue() => [
  for (final t in Content.I.tests.values)
    if (t.quick) t.id,
];

/// Старт за четверть часа: по одному тесту на каждую большую зону.
const expressQueue = ['t_dnf', 't_lowtrap', 't_pec', 't_tva', 't_gmax', 'f_chair', 't_gastroc'];
int minutesOf(Iterable<String> ids) => ids.fold(0.0, (a, i) => a + Content.I.tests[i]!.minutes).ceil();

String kcalRange(double k) {
  int r(double v) => v < 20 ? v.round() : (v / 5).round() * 5;
  return '${r(k * .75)}–${r(k * 1.25)} ккал';
}

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.I;
    final items = s.todaySession;
    final canStart = items.isNotEmpty && !s.redFlags;
    final unfinished = s.active;
    // Пока прерванное занятие можно продолжить, главная кнопка экрана принадлежит ему.
    final resumable = unfinished != null && unfinished.resumable(DateTime.now());
    final weak = s.planner.weak;
    final ph = phaseOf(s.week);
    final backup = s.backupAt(DateTime.now());
    final sec = items.fold(0, (a, i) => a + i.seconds);
    final kcal = items.fold(0.0, (a, i) => a + i.kcal(s.profile.weight));
    return StagePage(
      title: 'Сегодня',
      actions: [
        IconButton(
          tooltip: tr('Настройки'),
          onPressed: () => go(context, const SettingsScreen()),
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 6),
      ],
      stage: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (unfinished != null) _Unfinished(unfinished, resumable),
          _Hero(
            items: items,
            title: s.doneToday ? 'Следующая тренировка' : 'Тренировка дня',
            sub: 'Неделя ${s.week}. ${ph.name}',
            meta: [
              Meta(Icons.schedule, '${(sec / 60).round()} мин'),
              Meta(Icons.local_fire_department_outlined, kcalRange(kcal)),
              Meta(Icons.fitness_center, plural(items.length, 'упражнение', 'упражнения', 'упражнений')),
            ],
            button: s.doneToday
                ? OutlinedButton(
                    onPressed: canStart ? () => _start(context, items) : null,
                    child: const Text('Сделать ещё одну'),
                  )
                : resumable
                ? OutlinedButton.icon(
                    onPressed: canStart ? () => _start(context, items) : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Начать тренировку'),
                  )
                : FilledButton.icon(
                    onPressed: canStart ? () => _start(context, items) : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Начать тренировку'),
                  ),
          ),
        ],
      ),
      children: [
        if (s.saveFailed)
          const Warn([
            'Данные не сохраняются: хранилище недоступно. После закрытия результаты пропадут.',
          ], action: Align(alignment: Alignment.centerLeft, child: _RetrySaveButton())),
        if (s.health && s.healthFailed)
          Warn(
            const ['Не удалось обновить Health Connect. Проверьте разрешение.'],
            action: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => openHealth(context),
                icon: const Icon(Icons.open_in_new_rounded, size: 19),
                label: const Text('Открыть Health Connect'),
              ),
            ),
          ),
        if (Host.android && s.notifyBlocked && s.hasReminders) const NotifyBlockedBanner(),
        if (s.redFlags) const SafetyBanner(),
        const UpdateBanner(),
        if (s.seen != appVersion) const _News(),
        // Карточку новинок и напоминание о копии не показываем одной стопкой.
        if (s.seen == appVersion && backup.due) _BackupReminder(backup),
        if (s.lastScreening != null) _WeekStrip(s),
        if (s.doneToday)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Тренировка на сегодня сделана. Тем же мышцам нужен день отдыха, а ходьба подойдёт.',
              style: context.tt.bodyMedium,
            ),
          ),
        if (s.lastScreening == null)
          _call(
            context,
            'Проверьте мышцы',
            'После тестов план учтёт ваши слабые места. Пока он общий. Короткая проверка охватывает основные зоны, полная добавляет мелкие мышцы и разницу сторон.',
            primary: !resumable,
          )
        else if (s.retestDue)
          _call(
            context,
            'Пора проверить прогресс',
            'С прошлой проверки прошло четыре недели. План перестроится по новым результатам.',
            primary: !resumable,
          ),
        if (s.lastScreening == null) _WeekStrip(s),
        const RoutinesSection(),
        H(
          'Что внутри',
          action: items.isEmpty ? null : 'Сохранить себе',
          onAction: () => saveAsRoutine(context, 'Неделя ${s.week}, моя версия', items),
        ),
        Text(ph.about, style: context.tt.bodyMedium),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              if (items.isEmpty)
                const _EmptyPlan(
                  'По вашим ограничениям подходящих упражнений не нашлось. Измените инвентарь или зоны в настройках.',
                ),
              for (final i in items) PlanRow(i),
            ],
          ),
        ),
        const H('Самочувствие'),
        const PainCard(),
        const H('Короткие подборки'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (ctx, name, text, m) in const [
                ('desk', 'За рабочим столом', 'Сидя и рядом со стулом', 5),
                ('bus', 'В транспорте', 'Незаметно, сидя или стоя', 5),
                ('walk', 'На ходу', 'Упражнения внутри прогулки', 10),
                ('prerun', 'Перед пробежкой', 'Движения без долгих растяжек', 5),
                ('postrun', 'После пробежки', 'Стопа, голень, мягкая растяжка', 5),
              ])
                _QuickTile(ctx, name, text, m),
            ],
          ),
        ),
        H('Ходьба и бег', action: 'Бегуну', onAction: () => go(context, const RunnerScreen())),
        AppCard(
          onTap: () => showWalkSheet(context),
          child: Row(
            children: [
              const IconBox(Icons.directions_run),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Записать прогулку или пробежку', style: context.tt.titleMedium),
                    Text(_walkText(s), style: context.tt.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (weak.isNotEmpty) ...[
          H('На что нацелен план', action: 'Карта мышц', onAction: () => Shell.of(context).tab(1)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in weak.take(8)) Tag(Content.I.mName(m), onTap: () => go(context, MuscleScreen(m))),
            ],
          ),
        ],
      ],
    );
  }

  Widget _call(BuildContext context, String title, String text, {required bool primary}) => AppCard(
    color: context.cs.primaryContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.tt.titleLarge),
        const SizedBox(height: 6),
        Text(text, style: context.tt.bodyMedium),
        const SizedBox(height: 14),
        CheckButtons(primary: primary),
      ],
    ),
  );

  static String _walkText(Store s) {
    final w = s.thisWeek.where((w) => w.kind == 'walk').fold(0, (a, w) => a + w.seconds) ~/ 60;
    return w == 0
        ? 'Ориентир ВОЗ: от 150 минут умеренной нагрузки в неделю'
        : 'За эту неделю $w мин. Ориентир ВОЗ: от 150';
  }

  static void _start(BuildContext c, List<PlanItem> items) {
    if (items.isEmpty) return;
    startGuarded(c, () => go(c, Player(items: items, title: 'Тренировка, неделя ${Store.I.week}', kind: 'program')));
  }
}

const whatsNew = [
  'Дистанция пробежки и подсказка, если она вышла заметно длиннее обычных',
  'Быстрые действия по долгому нажатию на значок приложения',
  'Виджет знает план на неделю вперёд',
  'Язык приложения выбирается и в настройках телефона',
];

/// Коротко о новом после обновления. У новой установки не показывается.
class _News extends StatelessWidget {
  const _News();
  @override
  Widget build(BuildContext context) => AppCard(
    color: context.cs.secondaryContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Что нового в версии 1.6', style: context.tt.titleMedium),
        const SizedBox(height: 10),
        for (final t in whatsNew) Bullet(t),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Store.I
              ..seen = appVersion
              ..changed(),
            child: const Text('Понятно'),
          ),
        ),
      ],
    ),
  );
}

/// Напоминание сохранить копию данных: файл — единственная защита истории после отключения
/// автокопии Android. Кнопка контурная: главное действие экрана остаётся у тренировки.
class _BackupReminder extends StatefulWidget {
  final Backup b;
  const _BackupReminder(this.b);

  @override
  State<_BackupReminder> createState() => _BackupReminderState();
}

class _BackupReminderState extends State<_BackupReminder> {
  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await saveBackup(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Backup get b => widget.b;

  @override
  Widget build(BuildContext context) => AppCard(
    color: context.cs.secondaryContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('Сохраните копию данных', style: context.tt.titleLarge)),
        const SizedBox(height: 8),
        Text(_body, style: context.tt.bodyMedium),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _busy ? null : _save,
          icon: _busy ? const PendingSpinner() : const Icon(Icons.save_alt),
          label: const Text('Сохранить копию'),
        ),
        const SizedBox(height: 8),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => _later(context),
          child: const Text('Позже'),
        ),
      ],
    ),
  );

  String get _body => b.copied == null
      ? 'Копии ещё нет. Файл защитит тренировки, тесты и дневник боли, если телефон потеряется или приложение удалят.'
      : tr('Последняя копия от {0}. Новых записей после неё: {1}.')
            .replaceAll('{0}', ruDate(b.copied!))
            .replaceAll('{1}', '${b.fresh}');

  void _later(BuildContext c) {
    final prev = Store.I.copyLater;
    Store.I.postponeCopy();
    undo(c, 'Напомним через две недели', () {
      Store.I.copyLater = prev;
      Store.I.changed();
    });
  }
}

/// Повторная попытка сохранить данные, когда хранилище снова доступно.
class _RetrySaveButton extends StatefulWidget {
  const _RetrySaveButton();

  @override
  State<_RetrySaveButton> createState() => _RetrySaveButtonState();
}

class _RetrySaveButtonState extends State<_RetrySaveButton> {
  bool _busy = false;

  Future<void> _retry() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final ok = await Store.I.retrySave();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(ok ? 'Данные снова сохраняются' : 'Сохранить не удалось. Хранилище всё ещё недоступно.'),
        ),
      );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: _busy ? null : _retry,
    icon: _busy ? const PendingSpinner() : const Icon(Icons.refresh_rounded, size: 19),
    label: const Text('Повторить'),
  );
}

/// Прерванная тренировка: продолжить, записать сделанное или убрать.
class _Unfinished extends StatelessWidget {
  final ActiveWorkout a;
  final bool resumable;
  const _Unfinished(this.a, this.resumable);

  @override
  Widget build(BuildContext context) {
    final record = a.done.isNotEmpty;
    final label = Text(record ? 'Записать сделанное' : 'Убрать');
    void second() => record ? _record(context) : _drop(context);
    return Narrow(
      max: 820,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: AppCard(
          color: context.cs.surfaceContainerHigh,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text('Незаконченная тренировка', style: context.tt.titleLarge)),
              const SizedBox(height: 8),
              Text(Store.I.routineOf(a)?.name ?? a.title, style: context.tt.titleMedium),
              Text('Сделано ${a.done.length} из ${a.items.length}', style: context.tt.bodyMedium),
              const SizedBox(height: 16),
              if (resumable) ...[
                FilledButton.icon(
                  onPressed: () => _resume(context),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Продолжить'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: second,
                  child: label,
                ),
              ] else
                OutlinedButton(onPressed: second, child: label),
            ],
          ),
        ),
      ),
    );
  }

  void _resume(BuildContext c) {
    // Экран мог простоять открытым дольше срока продолжения: тогда только перерисовываем.
    if (!a.resumable(DateTime.now())) {
      Store.I.changed();
      return;
    }
    startGuarded(c, () => go(c, Player.resume(a)));
  }

  void _record(BuildContext c) {
    final notes = Store.I.finishActive();
    toast(c, ['Тренировка записана', ...notes].join('\n'));
  }

  void _drop(BuildContext c) {
    Store.I.dropActive(a.started);
    undo(c, 'Убрано', () {
      if (Store.I.active != null) return;
      Store.I
        ..keepActive(a)
        ..changed();
    });
  }
}

/// Сцена дня: упражнения тренировки листаются пальцем.
class _Hero extends StatefulWidget {
  final List<PlanItem> items;
  final String title, sub;
  final List<Widget> meta;
  final Widget button;
  const _Hero({required this.items, required this.title, required this.sub, required this.meta, required this.button});
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  final _pc = PageController();
  int _p = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length, p = _p.clamp(0, n == 0 ? 0 : n - 1);
    return Narrow(
      max: 820,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.sub, style: context.tt.bodySmall),
                const SizedBox(height: 2),
                Text(widget.title, style: context.tt.headlineMedium),
                if (n > 0) ...[const SizedBox(height: 10), Wrap(spacing: 14, runSpacing: 6, children: widget.meta)],
              ],
            ),
          ),
          if (n > 0) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: context.wide ? 340 : 250,
              child: PageView.builder(
                controller: _pc,
                itemCount: n,
                onPageChanged: (i) {
                  tick();
                  setState(() => _p = i);
                },
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => go(context, ExerciseScreen(widget.items[i].ex.id)),
                  child: AnimView(
                    widget.items[i].ex.anim,
                    label: widget.items[i].ex.name,
                    height: 250,
                    controls: false,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                children: [
                  Text(
                    widget.items[p].ex.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: context.tt.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < n; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: i == p ? 18 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: i == p ? Stage.cream : Stage.line,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 18), child: widget.button),
        ],
      ),
    );
  }
}

/// Семь дней текущей недели.
class _WeekStrip extends StatelessWidget {
  final Store s;
  const _WeekStrip(this.s);
  @override
  Widget build(BuildContext context) {
    final mo = s.monday, today = Store.day(DateTime.now());
    final prog = {
      for (final w in s.thisWeek)
        if (Store.counts(w)) Store.day(w.date),
    };
    final planned = {
      for (final r in s.routines)
        if (r.items.isNotEmpty) ...r.days,
    };
    final any = {for (final w in s.thisWeek) Store.day(w.date)};
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('За неделю ${s.weekProgramDone} из ${s.profile.days}', style: context.tt.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _day(
                    context,
                    DateTime(mo.year, mo.month, mo.day + i),
                    i,
                    today,
                    prog,
                    any,
                    planned.contains(i + 1),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _day(BuildContext c, DateTime d, int i, DateTime today, Set<DateTime> prog, Set<DateTime> any, bool plan) {
    final p = prog.contains(d), a = any.contains(d);
    return Column(
      children: [
        Text(
          const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'][i],
          style: c.tt.bodySmall?.copyWith(
            color: d == today ? c.cs.onSurface : null,
            fontWeight: d == today ? FontWeight.w600 : null,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: p
                ? c.cs.primary
                : a
                ? c.cs.primaryContainer
                : c.cs.surfaceContainerHigh.withValues(alpha: .6),
            border: d == today ? Border.all(color: c.cs.secondary, width: 2) : null,
          ),
          child: p
              ? Pop(child: Icon(Icons.check_rounded, size: 20, color: c.cs.onPrimary))
              : FittedBox(child: Text('${d.day}', style: c.tt.labelMedium)),
        ),
        const SizedBox(height: 5),
        // Точка: на этот день назначен свой комплекс.
        Semantics(
          label: plan ? tr('есть комплекс') : null,
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: plan ? c.cs.secondary : Colors.transparent),
          ),
        ),
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  final String ctx, name, text;
  final int m;
  const _QuickTile(this.ctx, this.name, this.text, this.m);
  @override
  Widget build(BuildContext context) {
    final l = Store.I.planner.quick(ctx, m, DateTime.now().day);
    return Container(
      width: 196,
      margin: const EdgeInsets.only(right: 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => go(context, QuickScreen(ctx, name, m)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (l.isNotEmpty) AnimThumb(l.first.ex.anim, width: double.infinity, size: 132, radius: 0),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
                  const SizedBox(height: 2),
                  Text(text, maxLines: 2, style: context.tt.bodySmall),
                  const SizedBox(height: 6),
                  Meta(Icons.schedule, '$m мин'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Две проверки на выбор: короткая и полная.
class CheckButtons extends StatelessWidget {
  /// Короткая проверка выделяется как главное действие, если на экране нет другого.
  final bool primary;
  const CheckButtons({super.key, this.primary = true});
  @override
  Widget build(BuildContext context) {
    final q = quickQueue();
    Widget label(String a, int m) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(a),
          Text('$m мин', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        ],
      ),
    );
    final blocked = Store.I.redFlags;
    return Row(
      children: [
        Expanded(
          child: (primary ? FilledButton.new : OutlinedButton.new)(
            onPressed: blocked ? null : () => startGuarded(context, () => go(context, const TestRun(expressQueue))),
            child: label('Короткая', minutesOf(expressQueue)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            onPressed: blocked ? null : () => startGuarded(context, () => go(context, TestRun(q))),
            child: label('Полная', minutesOf(q)),
          ),
        ),
      ],
    );
  }
}

class _EmptyPlan extends StatelessWidget {
  final String text;
  const _EmptyPlan(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => openGearSettings(context),
          icon: const Icon(Icons.tune),
          label: const Text('Открыть настройки'),
        ),
      ],
    ),
  );
}

class PlanRow extends StatelessWidget {
  final PlanItem i;
  const PlanRow(this.i, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => go(context, ExerciseScreen(i.ex.id)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          AnimThumb(i.ex.anim, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(i.ex.name, style: context.tt.titleSmall),
                const SizedBox(height: 2),
                Text(i.doseText, style: context.tt.labelMedium),
                if (i.why.isNotEmpty) Text(i.why, style: context.tt.bodySmall),
                if (i.eased != null)
                  Text(
                    'Меньше из-за боли: ${cautionNames[i.eased]!.toLowerCase()}',
                    style: context.tt.bodySmall?.copyWith(color: context.cs.secondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class QuickScreen extends StatefulWidget {
  final String ctx, name;
  final int minutes;
  const QuickScreen(this.ctx, this.name, this.minutes, {super.key});
  @override
  State<QuickScreen> createState() => _QuickScreenState();
}

class _QuickScreenState extends State<QuickScreen> {
  late int _m = widget.minutes;
  int _seed = DateTime.now().day;

  static const tips = {
    'bus': 'Стоя держитесь за поручень. За рулём упражнения не выполняйте, даже в пробке.',
    'walk': 'Выберите ровный участок без машин. В экран смотрите только на остановке.',
    'prerun': 'Первые 5–10 минут бегите спокойно. Растяжка перед нагрузкой риск травм заметно не снижала.',
    'postrun': 'Растяжка почти не уменьшает боль в мышцах на следующий день. Делайте набор, если после него приятнее.',
  };

  /// Интервал берём из напоминаний, чтобы совет и настройка не расходились.
  String get _tip =>
      tips[widget.ctx] ??
      'Вставайте на пару минут через равные промежутки. Лучший интервал исследования не установили. '
          'В напоминаниях сейчас ${Store.I.breaks.every} мин.';

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    final items = Store.I.planner.quick(widget.ctx, _m, _seed);
    return StagePage(
      title: widget.name,
      actions: [
        IconButton(
          tooltip: tr('Сохранить как свой комплекс'),
          onPressed: items.isEmpty ? null : () => saveAsRoutine(context, widget.name, items),
          icon: const Icon(Icons.playlist_add),
        ),
        const SizedBox(width: 6),
      ],
      stage: items.isEmpty
          ? const SizedBox()
          : AnimView(
              items.first.ex.anim,
              label: items.first.ex.name,
              height: context.wide ? 340 : 250,
              controls: false,
            ),
      bottomBar: items.isEmpty
          ? null
          : BottomPanel(
              child: FilledButton.icon(
                onPressed: () =>
                    startGuarded(context, () => go(context, Player(items: items, title: widget.name, kind: 'quick'))),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Начать'),
              ),
            ),
      children: [
        Row(
          children: [
            Expanded(
              child: Group(
                options: runSets.containsKey(widget.ctx)
                    ? const {5: '5 мин', 10: '10 мин'}
                    : const {3: '3 мин', 5: '5 мин', 10: '10 мин'},
                value: _m,
                onChanged: (v) => setState(() => _m = v),
              ),
            ),
            // У наборов для бега состав постоянный.
            if (!runSets.containsKey(widget.ctx)) ...[
              const SizedBox(width: 10),
              IconButton.outlined(
                tooltip: tr('Другие упражнения'),
                onPressed: () => setState(() => _seed++),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              if (items.isEmpty) const _EmptyPlan('По вашим ограничениям ничего не нашлось.'),
              for (final i in items) PlanRow(i),
            ],
          ),
        ),
        Bullet(_tip, icon: Icons.info_outline, color: context.cs.primary),
        if (widget.ctx == 'desk' && Host.android)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => go(context, const RemindersScreen()),
              icon: const Icon(Icons.notifications_none),
              label: const Text('Напоминать о перерывах'),
            ),
          ),
      ],
    );
  }
}

const walkKinds = {
  'Спокойная ходьба': 2.8,
  'Обычная ходьба, 5 км/ч': 3.8,
  'Быстрая ходьба, 6 км/ч': 4.8,
  'Лёгкий бег, 8 км/ч': 8.5,
  'Бег, 9–10 км/ч': 9.3,
};

/// Следующее значение дистанции с шагом 0,5 км.
double _stepKm(double km, int dir) =>
    math.max(.5, dir > 0 ? ((km * 2 + 1e-6).floor() + 1) / 2 : ((km * 2 - 1e-6).ceil() - 1) / 2);

/// Пояснение к скачку дистанции. Больше 100% в исследовании дало самый высокий риск, остальные ступени близки.
String spikeText(double km, double longest) => spikeOf(km, longest) == Spike.large
    ? 'Это более чем вдвое длиннее самой длинной пробежки за 30 дней. В наблюдении за 5205 бегунами после таких забегов травмы от перегрузки случались чаще всего. Если появится боль, отметьте её в дневнике.'
    : 'Это на ${(spikePercent(km, longest) / 10).ceil()}% длиннее самой длинной пробежки за 30 дней. В наблюдении за 5205 бегунами после скачка больше 10% травмы от перегрузки случались чаще. Если появится боль, отметьте её в дневнике.';

void showWalkSheet(BuildContext context, {bool run = false}) {
  var kind = walkKinds.keys.elementAt(run ? 3 : 1);
  var min = 30.0;
  // Дистанция считается по времени и скорости, пока человек не поправил её сам.
  double? own;
  final longest = longestRun(Store.I.workouts, DateTime.now());
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final kcal = walkKinds[kind]! * Store.I.profile.weight * min / 60;
        final km = own ?? paceKm(kind, min.round() * 60);
        final isRun = runKinds.contains(kind);
        final spike = isRun && longest != null ? spikeOf(km, longest) : Spike.none;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Ходьба или бег', style: c.tt.titleLarge),
                const SizedBox(height: 14),
                Pick(
                  options: {for (final k in walkKinds.keys) k: k},
                  value: kind,
                  onChanged: (v) => set(() => kind = v),
                ),
                const SizedBox(height: 14),
                Text('${min.round()} мин, примерно ${kcalRange(kcal)}', style: c.tt.titleMedium),
                Slider(value: min, min: 5, max: 180, divisions: 35, onChanged: (v) => set(() => min = v)),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(own == null ? 'Дистанция по времени' : 'Дистанция', style: c.tt.bodySmall),
                          Text('${(own == null ? '≈ ' : '') + fmt(km)} км', style: c.tt.titleMedium),
                        ],
                      ),
                    ),
                    if (own != null) TextButton(onPressed: () => set(() => own = null), child: const Text('Сбросить')),
                    IconButton.filledTonal(
                      tooltip: tr('Меньше'),
                      onPressed: km <= .5 ? null : () => set(() => own = _stepKm(km, -1)),
                      icon: const Icon(Icons.remove),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: tr('Больше'),
                      onPressed: km >= 100 ? null : () => set(() => own = _stepKm(km, 1)),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                if (isRun && longest != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Самая длинная пробежка за 30 дней: ${fmt(longest)} км. Без скачка до ${fmt(noSpikeKm(longest))} км.',
                      style: c.tt.bodySmall,
                    ),
                  ),
                if (spike != Spike.none) ...[
                  const SizedBox(height: 12),
                  Warn([spikeText(km, longest!)]),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      final w = Workout(DateTime.now(), kind, 'walk', min.round() * 60, kcal, [], km: own ?? 0);
                      Store.I.addWorkout(w);
                      Navigator.pop(c);
                      undo(context, 'Записано', () => Store.I.deleteWorkout(w));
                    },
                    child: const Text('Записать'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
