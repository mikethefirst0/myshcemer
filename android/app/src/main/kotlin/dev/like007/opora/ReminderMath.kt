package dev.like007.opora

import java.util.Calendar
import java.util.TimeZone

/**
 * Напоминание в виде, не зависящем от Android и org.json: расчёт сроков проверяется JVM-тестами.
 * Поля повторяют JSON из Store.reminders (lib/logic/store.dart).
 */
data class ReminderSlot(
    val id: String,
    val minuteOfDay: Int,
    val days: Set<Int> = emptySet(),
    val on: String = "",
    val from: String = "",
    val everyMin: Int = 0,
    val quietUntil: Long = 0,
    val done: String = "",
)

object ReminderMath {
    fun weekday(t: Calendar): Int = (t.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1

    fun dateKey(t: Calendar): String =
        "${t.get(Calendar.YEAR)}-${t.get(Calendar.MONTH) + 1}-${t.get(Calendar.DAY_OF_MONTH)}"

    fun minuteOfDay(t: Calendar): Int = t.get(Calendar.HOUR_OF_DAY) * 60 + t.get(Calendar.MINUTE)

    /** Дата из строки «год-месяц-день» в виде [год, месяц, день]. */
    private fun date(s: String): List<Int> = s.split("-").map { it.toInt() }

    /** Дата календаря [t] раньше даты [d]. Нужна, чтобы `from` начинал повтор не раньше выбранного дня. */
    private fun before(t: Calendar, d: List<Int>): Boolean {
        val y = t.get(Calendar.YEAR)
        val m = t.get(Calendar.MONTH) + 1
        val day = t.get(Calendar.DAY_OF_MONTH)
        return y < d[0] || (y == d[0] && (m < d[1] || (m == d[1] && day < d[2])))
    }

    /** Ближайший срок строго после [now]; null, если напоминаний нет. */
    fun nextAt(slots: List<ReminderSlot>, now: Long, tz: TimeZone = TimeZone.getDefault()): Long? {
        var best: Long? = null
        for (r in slots) {
            val on = r.on
            if (on.isNotEmpty()) {
                // on: разовое напоминание на дату «год-месяц-день».
                val t = Calendar.getInstance(tz).apply {
                    timeInMillis = now
                    val d = date(on)
                    set(d[0], d[1] - 1, d[2])
                    set(Calendar.HOUR_OF_DAY, r.minuteOfDay / 60)
                    set(Calendar.MINUTE, r.minuteOfDay % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val at = t.timeInMillis
                if (at > now && (best == null || at < best)) best = at
                continue
            }
            // Повторяющееся напоминание по дням недели; from, если задан, — первый допустимый день.
            val from = if (r.from.isEmpty()) null else date(r.from)
            val base = Calendar.getInstance(tz).apply {
                timeInMillis = now
                // Срок ещё впереди: поиск стартует с даты from, а не с сегодняшнего дня.
                if (from != null && before(this, from)) set(from[0], from[1] - 1, from[2])
            }
            for (shift in 0..7) {
                val t = (base.clone() as Calendar).apply {
                    add(Calendar.DAY_OF_YEAR, shift)
                    set(Calendar.HOUR_OF_DAY, r.minuteOfDay / 60)
                    set(Calendar.MINUTE, r.minuteOfDay % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val at = t.timeInMillis
                if (at > now && r.days.contains(weekday(t))) {
                    if (best == null || at < best) best = at
                    break
                }
            }
        }
        return best
    }

    /** Должно ли напоминание сработать на срок [at], когда на часах [now]. */
    fun fires(r: ReminderSlot, at: Long, now: Long, tz: TimeZone = TimeZone.getDefault()): Boolean {
        val t = Calendar.getInstance(tz).apply { timeInMillis = at }
        val today = dateKey(t)
        val day = when {
            r.on.isNotEmpty() -> r.on == today
            r.from.isNotEmpty() && before(t, date(r.from)) -> false
            else -> r.days.contains(weekday(t))
        }
        if (r.minuteOfDay != minuteOfDay(t) || !day || r.done == today) return false
        // x: через сколько минут напоминание теряет смысл. q: до этого момента молчать, человек только что двигался.
        val x = r.everyMin * 60_000L
        if (x > 0 && now - at > x || r.quietUntil > at) return false
        return true
    }
}
