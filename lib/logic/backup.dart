/// Когда напоминать о копии данных. Автокопирование Android выключено, и файл копии остаётся
/// единственной защитой истории от удаления приложения и потери телефона.
class Backup {
  /// Сколько новых записей жалко потерять.
  static const enough = 5;

  /// Как часто обновлять уже сделанную копию.
  static const every = Duration(days: 30);

  /// На сколько молчать после «Позже».
  static const pause = Duration(days: 14);

  /// Последняя копия, сохранённая в файл. null: копии ещё не было.
  final DateTime? copied;

  /// Записей в истории, которых нет в копии.
  final int fresh;

  /// Пора предложить сохранить копию.
  final bool due;
  const Backup._(this.copied, this.fresh, this.due);

  /// records: даты всех записей истории. later: когда нажали «Позже».
  factory Backup.of(Iterable<DateTime> records, DateTime now, {DateTime? copied, DateTime? later}) {
    // Часы перевели назад: отметка «из будущего» не должна отключить напоминание навсегда.
    final from = copied == null || copied.isAfter(now) ? null : copied;
    final fresh = from == null ? records.length : records.where((d) => d.isAfter(from)).length;
    final quiet = later != null && !later.isAfter(now) && now.difference(later) < pause;
    final old = from == null || now.difference(from) >= every;
    return Backup._(from, fresh, old && !quiet && fresh >= enough);
  }
}
