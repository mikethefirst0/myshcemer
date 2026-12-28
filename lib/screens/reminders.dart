import '../ui.dart';

import '../host.dart';
import '../logic/routines.dart';
import '../logic/store.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'routines.dart';

/// Opens system notification settings and explains when the system refused.
Future<void> openNotifySettings(BuildContext c) async {
  if (!await Host.openNotify() && c.mounted) toast(c, 'Открыть настройки уведомлений не удалось');
}

/// Warning shown on Today and Reminders when notification permission is off but reminders are set.
class NotifyBlockedBanner extends StatelessWidget {
  const NotifyBlockedBanner({super.key});

  @override
  Widget build(BuildContext context) => Warn(
    const ['Разрешение на уведомления отключено. Напоминания не придут, пока вы его не включите.'],
    action: Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: () => openNotifySettings(context),
        icon: const Icon(Icons.open_in_new_rounded, size: 19),
        label: const Text('Открыть настройки уведомлений'),
      ),
    ),
  );
}

/// Перерывы от сидения, повторная проверка и сводка напоминаний своих комплексов.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersState();
}

class _RemindersState extends State<RemindersScreen> with WidgetsBindingObserver {
  static const _sources = [
    (
      'Перерывы и дискомфорт у офисных работников',
      'Систематический обзор, Applied Ergonomics, 2018',
      'https://pubmed.ncbi.nlm.nih.gov/29409639/',
    ),
    (
      'Перерывы для профилактики болей в мышцах и суставах',
      'Кокрейновский обзор, 2025',
      'https://www.cochrane.org/evidence/CD012886_work-break-schedules-preventing-musculoskeletal-symptoms-and-disorders-healthy-workers',
    ),
    (
      'Как часто прерывать сидение',
      'Рандомизированный опыт, Medicine & Science in Sports & Exercise, 2023',
      'https://pubmed.ncbi.nlm.nih.gov/36728338/',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Store.I.recheckNotify();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Store.I.recheckNotify();
  }

  Future<bool> _allowed(BuildContext context) async {
    final ok = await Host.askNotify();
    Store.I.notifyResult(ok);
    if (!ok && context.mounted) toast(context, 'Уведомления запрещены. Разрешите их в настройках телефона.');
    return ok;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Напоминания')),
    body: ListenableBuilder(
      listenable: Store.I,
      builder: (context, _) {
        final s = Store.I, b = s.breaks, rd = s.retestDay;
        final own = [
          for (final r in s.routines)
            if (r.time != null && r.days.isNotEmpty && r.items.isNotEmpty) r,
        ];
        void set(VoidCallback f) {
          tick();
          f();
          s.changed();
        }

        Future<void> time(bool from) async {
          final m = await pickClock(context, from ? b.from : b.to, from ? 'Начало рабочего дня' : 'Конец рабочего дня');
          if (m == null) return;
          if (from ? m + b.every > b.to : b.from + b.every > m) {
            if (context.mounted) toast(context, 'Между началом и концом должен помещаться хотя бы один перерыв');
            return;
          }
          set(() => from ? b.from = m : b.to = m);
        }

        final n = b.slots.length;
        return PageBody(
          max: 620,
          children: [
            if (Host.android && s.notifyBlocked && s.hasReminders) const NotifyBlockedBanner(),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PendingSwitchTile(
                    title: Text('Перерывы от сидения', style: context.tt.titleSmall),
                    subtitle: Text(
                      !b.on
                          ? 'Встать и подвигаться пару минут'
                          : n == 0 || b.days.isEmpty
                          ? 'Сейчас не придёт ни одного: проверьте дни и время'
                          : '${plural(n, 'напоминание', 'напоминания', 'напоминаний')} в день, '
                                'первое в ${clock(b.slots.first)}',
                      style: context.tt.bodySmall,
                    ),
                    value: b.on,
                    onChanged: (v) async {
                      if (v && !await _allowed(context)) return;
                      set(() => b.on = v);
                    },
                  ),
                  if (b.on) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                      child: Group(
                        options: const {30: '30 мин', 45: '45 мин', 60: '1 час', 90: '1,5 часа'},
                        value: b.every,
                        onChanged: (v) => set(() => b.every = v),
                      ),
                    ),
                    for (final from in const [true, false])
                      ListTile(
                        title: Text(from ? 'Начало рабочего дня' : 'Конец рабочего дня', style: context.tt.titleSmall),
                        trailing: Text(clock(from ? b.from : b.to), style: context.tt.titleMedium),
                        onTap: () => time(from),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: MultiPick(
                        options: const {1: 'Пн', 2: 'Вт', 3: 'Ср', 4: 'Чт', 5: 'Пт', 6: 'Сб', 7: 'Вс'},
                        value: b.days,
                        onChanged: s.changed,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              'Нажатие на уведомление откроет трёхминутную подборку «За рабочим столом». '
              'После записанной тренировки или прогулки ближайший перерыв пропускается.',
              style: context.tt.bodySmall,
            ),
            const H('Тренировка дня'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PendingSwitchTile(
                    title: Text('Напоминать о тренировке дня', style: context.tt.titleSmall),
                    subtitle: Text(
                      !s.planRemind
                          ? 'Каждый день в выбранное время'
                          : s.redFlags
                          ? 'Напоминания на паузе: отмечены красные флаги'
                          : s.doneToday
                          ? 'Сегодня уже сделано. Следующее напоминание завтра в ${clock(s.planTime)}'
                          : s.todaySession.isEmpty
                          ? 'Сегодня упражнений нет — проверьте ограничения'
                          : 'Каждый день в ${clock(s.planTime)}',
                      style: context.tt.bodySmall,
                    ),
                    value: s.planRemind,
                    onChanged: (v) async {
                      if (v && !await _allowed(context)) return;
                      set(() => s.planRemind = v);
                    },
                  ),
                  if (s.planRemind)
                    ListTile(
                      title: Text('Время напоминания', style: context.tt.titleSmall),
                      trailing: Text(clock(s.planTime), style: context.tt.titleMedium),
                      onTap: () async {
                        final m = await pickClock(context, s.planTime, 'Время напоминания');
                        if (m == null) return;
                        set(() => s.planTime = m);
                      },
                    ),
                ],
              ),
            ),
            Text(
              'Напоминание не придёт, если тренировка дня уже сделана, включены красные флаги или на сегодня '
              'нет упражнений по ограничениям. Пока есть незаконченная тренировка, напоминает она. Нажатие '
              'откроет вкладку «Сегодня».',
              style: context.tt.bodyMedium,
            ),
            const H('Незаконченная тренировка'),
            Text(
              'Если уйти из приложения посреди занятия, через 30 минут придёт напоминание продолжить — '
              'пока занятие можно возобновить (6 часов после последней отметки). С 22:00 до 8:00 напоминание '
              'ждёт утра. Нажатие на него сразу откроет тренировку с того же места.',
              style: context.tt.bodyMedium,
            ),
            const H('Что известно'),
            const Bullet(
              'Активные перерывы со сменой позы уменьшали дискомфорт у офисных работников, '
              'а продуктивность не падала. Качество доказательств умеренное.',
            ),
            const Bullet(
              'Кокрейновский обзор надёжных выводов о профилактике боли сделать не смог: исследований мало.',
            ),
            const Bullet(
              'В опыте на 11 людях пять минут ходьбы каждые полчаса снижали сахар после еды и давление. '
              'Давление снижалось и при одной минуте раз в час.',
            ),
            const SizedBox(height: 6),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final (t, d, u) in _sources)
                    ListTile(
                      title: Text(t, style: context.tt.titleSmall),
                      subtitle: Text(d, style: context.tt.bodySmall),
                      trailing: Icon(Icons.open_in_new, size: 19, color: context.cs.primary),
                      onTap: () => openUrl(context, u),
                    ),
                ],
              ),
            ),
            const H('Проверка мышц'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PendingSwitchTile(
                    title: Text('Напомнить о повторной проверке', style: context.tt.titleSmall),
                    subtitle: Text(
                      rd == null
                          ? 'Через четыре недели после проверки, в ${clock(s.retestTime)}'
                          : s.retestDue
                          ? s.retest
                                ? 'Срок уже подошёл: напоминание каждый день в ${clock(s.retestTime)}'
                                : 'Срок уже подошёл: проверка ждёт на экране «Сегодня»'
                          : '${ruDate(rd)} в ${clock(s.retestTime)}',
                      style: context.tt.bodySmall,
                    ),
                    value: s.retest,
                    onChanged: (v) async {
                      if (v && !await _allowed(context)) return;
                      set(() => s.retest = v);
                    },
                  ),
                  if (s.retest)
                    ListTile(
                      title: Text('Время напоминания о проверке', style: context.tt.titleSmall),
                      trailing: Text(clock(s.retestTime), style: context.tt.titleMedium),
                      onTap: () async {
                        final m = await pickClock(context, s.retestTime, 'Время напоминания о проверке');
                        if (m == null) return;
                        set(() => s.retestTime = m);
                      },
                    ),
                ],
              ),
            ),
            Text(
              'Если проверка не пройдена вовремя, напоминание повторяется каждый день в выбранное время. '
              'После новой короткой проверки оно переносится ещё на четыре недели вперёд.',
              style: context.tt.bodyMedium,
            ),
            const H('Свои комплексы'),
            if (own.isEmpty)
              Text(
                'Напоминание включается в самом комплексе: назначьте ему дни недели и время.',
                style: context.tt.bodyMedium,
              )
            else
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final r in own)
                      ListTile(
                        title: Text(r.name, style: context.tt.titleSmall),
                        subtitle: Text('${daysText(r.days)}, ${clock(r.time!)}', style: context.tt.bodySmall),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => go(context, RoutineScreen(r)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'Если напоминания не приходят, разрешите приложению автозапуск и снимите ограничения батареи '
              'в настройках телефона.',
              style: context.tt.bodySmall,
            ),
          ],
        );
      },
    ),
  );
}
