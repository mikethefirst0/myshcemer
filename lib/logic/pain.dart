import '../data/content.dart';
import 'models.dart';

/// Зоны дневника боли: те же, что «беречь» в профиле, без общих состояний.
const painZones = ['neck', 'shoulder', 'wrist', 'back', 'hip', 'groin', 'knee', 'ankle', 'heel'];

/// mild: до 2, нагрузка прежняя. reduce: 3–5, доза меньше. stop: от 6 или боль растёт.
enum PainState { none, mild, reduce, stop }

/// Сколько дней действует отметка. Потом приложение спросит заново.
const _holdReduce = 3, _holdStop = 7;

class ZonePain {
  final String zone;
  final int level;
  final DateTime date;
  final PainState state;

  /// Среднее за 7 дней выше, чем за предыдущие 7.
  final bool rising;

  /// Сколько разных дней за две недели боль была от 3.
  final int days;

  /// Отметка ещё влияет на план.
  final bool active;
  const ZonePain(this.zone, this.level, this.date, this.state, this.rising, this.days, this.active);
  String get name => cautionNames[zone]!;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
// Сутки при переводе часов длятся 23 или 25 часов, поэтому округляем.
int _ago(DateTime d, DateTime now) => (_day(now).difference(_day(d)).inHours / 24).round();

/// Модель контроля боли (Silbernagel и др., 2007): до 5 из 10 допустимо, если боль
/// утихает к утру и не растёт от недели к неделе. Изучена на ахилловом сухожилии.
Map<String, ZonePain> painNow(List<PainNote> notes, DateTime now) {
  final out = <String, ZonePain>{};
  for (final z in painZones) {
    final l = notes.where((n) => n.zone == z && !n.date.isAfter(now)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (l.isEmpty) continue;
    final last = l.last, age = _ago(last.date, now);
    double? mean(int from, int to) {
      final v = l.where((n) => _ago(n.date, now) >= from && _ago(n.date, now) < to).map((n) => n.level);
      return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }

    final cur = mean(0, 7), prev = mean(7, 14);
    final rising = cur != null && prev != null && cur >= 3 && cur >= prev + 1;
    final days = {
      for (final n in l)
        if (n.level >= 3 && _ago(n.date, now) < 14) _day(n.date),
    }.length;
    final raw = last.level >= 6 || rising && last.level >= 3
        ? PainState.stop
        : last.level >= 3
        ? PainState.reduce
        : last.level >= 1
        ? PainState.mild
        : PainState.none;
    final active = age < (raw == PainState.stop ? _holdStop : _holdReduce);
    out[z] = ZonePain(z, last.level, last.date, active ? raw : PainState.none, rising, days, active);
  }
  return out;
}

/// Зоны, о которых стоит спросить сегодня: недавно болело, а свежей отметки нет.
List<String> painAsk(List<PainNote> notes, DateTime now) => [
  for (final z in painZones)
    if (notes.any((n) => n.zone == z && n.level >= 3 && _ago(n.date, now) < 14) &&
        !notes.any((n) => n.zone == z && _ago(n.date, now) == 0))
      z,
];

String painText(ZonePain p) => switch (p.state) {
  PainState.stop =>
    p.rising && p.level < 6
        ? 'Боль растёт от недели к неделе. Упражнения с нагрузкой на эту зону убраны на неделю.'
        : 'Боль от 6 из 10. Упражнения с нагрузкой на эту зону убраны на неделю.',
  PainState.reduce => 'Боль 3–5 из 10. Оставили простые варианты, на подход меньше.',
  PainState.mild => 'Боль до 2 из 10. Нагрузка прежняя.',
  PainState.none => p.level == 0 ? 'Боли нет.' : 'Отметка устарела. Оцените заново.',
};
