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
    val everyMin: Int = 0,
    val quietUntil: Long = 0,
    val done: String = "",
)

object ReminderMath {
    fun weekday(t: Calendar): Int = (t.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1

    fun dateKey(t: Calendar): String =
        "${t.get(Calendar.YEAR)}-${t.get(Calendar.MONTH) + 1}-${t.get(Calendar.DAY_OF_MONTH)}"

    fun minuteOfDay(t: Calendar): Int = t.get(Calendar.HOUR_OF_DAY) * 60 + t.get(Calendar.MINUTE)

    /** Ближайший срок строго после [now]; null, если напоминаний нет. */
    fun nextAt(slots: List<ReminderSlot>, now: Long, tz: TimeZone = TimeZone.getDefault()): Long? {
        var best: Long? = null
        for (r in slots) {
            val on = r.on
            // on: разовое напоминание на дату «год-месяц-день», иначе по дням недели.
            for (shift in 0..if (on.isEmpty()) 7 else 0) {
                val t = Calendar.getInstance(tz).apply {
                    timeInMillis = now
                    if (on.isEmpty()) add(Calendar.DAY_OF_YEAR, shift)
                    else on.split("-").let { set(it[0].toInt(), it[1].toInt() - 1, it[2].toInt()) }
                    set(Calendar.HOUR_OF_DAY, r.minuteOfDay / 60)
                    set(Calendar.MINUTE, r.minuteOfDay % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val at = t.timeInMillis
                if (at > now && (on.isNotEmpty() || r.days.contains(weekday(t)))) {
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
        val day = if (r.on.isEmpty()) r.days.contains(weekday(t)) else r.on == today
        if (r.minuteOfDay != minuteOfDay(t) || !day || r.done == today) return false
        // x: через сколько минут напоминание теряет смысл. q: до этого момента молчать, человек только что двигался.
        val x = r.everyMin * 60_000L
        if (x > 0 && now - at > x || r.quietUntil > at) return false
        return true
    }
}
