package dev.like007.opora

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import java.util.Calendar

/** Срабатывание будильника, перезагрузка, обновление приложения, смена времени: везде пересчёт. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        Reminders.schedule(c)
        TodayWidget.refresh(c)
    }
}

/**
 * Напоминания о комплексах. Заведён один точный будильник на ближайший срок.
 * Обычный система вправе сдвинуть на час, поэтому он только запасной, если точные запрещены.
 */
object Reminders {
    private const val CHANNEL = "routines"
    private const val BREAKS = "breaks"
    private const val LATE = 2 * 3600_000L

    private fun prefs(c: Context) = c.getSharedPreferences("reminders", Context.MODE_PRIVATE)

    fun save(c: Context, json: String) {
        prefs(c).edit().putString("list", json).commit()
        schedule(c)
    }

    fun schedule(c: Context) {
        val p = prefs(c)
        val list = JSONArray(p.getString("list", "[]"))
        val now = System.currentTimeMillis()
        val due = p.getLong("at", 0)
        val at = next(list, now)
        p.edit().putLong("at", at ?: 0).commit()
        val am = c.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(
            c, 1, Intent(c, ReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        when {
            at == null -> am.cancel(pi)
            Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms() ->
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            else -> am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
        if (due in (now - LATE)..now) show(c, list, due)
    }

    private fun weekday(t: Calendar) = (t.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1

    private fun has(days: JSONArray, d: Int) = (0 until days.length()).any { days.getInt(it) == d }

    private fun next(list: JSONArray, now: Long): Long? {
        var best: Long? = null
        for (n in 0 until list.length()) {
            val r = list.getJSONObject(n)
            // on: разовое напоминание на дату «год-месяц-день», иначе по дням недели.
            val on = r.optString("on")
            for (shift in 0..if (on.isEmpty()) 7 else 0) {
                val t = Calendar.getInstance().apply {
                    timeInMillis = now
                    if (on.isEmpty()) add(Calendar.DAY_OF_YEAR, shift)
                    else on.split("-").let { set(it[0].toInt(), it[1].toInt() - 1, it[2].toInt()) }
                    set(Calendar.HOUR_OF_DAY, r.getInt("t") / 60)
                    set(Calendar.MINUTE, r.getInt("t") % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val at = t.timeInMillis
                if (at > now && (on.isNotEmpty() || has(r.getJSONArray("d"), weekday(t)))) {
                    if (best == null || at < best) best = at
                    break
                }
            }
        }
        return best
    }

    private fun show(c: Context, list: JSONArray, at: Long) {
        val t = Calendar.getInstance().apply { timeInMillis = at }
        val minute = t.get(Calendar.HOUR_OF_DAY) * 60 + t.get(Calendar.MINUTE)
        val today = "${t.get(Calendar.YEAR)}-${t.get(Calendar.MONTH) + 1}-${t.get(Calendar.DAY_OF_MONTH)}"
        val nm = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, c.getString(R.string.channel_routines), NotificationManager.IMPORTANCE_DEFAULT)
            )
            nm.createNotificationChannel(
                NotificationChannel(BREAKS, c.getString(R.string.channel_breaks), NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        for (n in 0 until list.length()) {
            val r = list.getJSONObject(n)
            val on = r.optString("on")
            val day = if (on.isEmpty()) has(r.getJSONArray("d"), weekday(t)) else on == today
            if (r.getInt("t") != minute || !day || r.optString("done") == today) continue
            // x: через сколько минут напоминание теряет смысл. q: до этого момента молчать, человек только что двигался.
            val x = r.optLong("x") * 60_000
            if (x > 0 && System.currentTimeMillis() - at > x || r.optLong("q") > at) continue
            val id = r.getString("id")
            val channel = if (id == "@desk") BREAKS else CHANNEL
            val open = Intent(c, HostActivity::class.java)
                .setAction("open:$id")
                .putExtra("routine", id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            val pi = PendingIntent.getActivity(
                c, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channel) else Notification.Builder(c)
            if (x > 0 && Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(x)
            nm.notify(
                id.hashCode(),
                b.setSmallIcon(R.drawable.ic_stat)
                    .setContentTitle(r.getString("n"))
                    .setContentText(r.getString("s"))
                    .setContentIntent(pi)
                    .setAutoCancel(true)
                    .build(),
            )
        }
    }
}
