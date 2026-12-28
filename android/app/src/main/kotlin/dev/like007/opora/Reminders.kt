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
import org.json.JSONObject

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
    private const val ACTIVE = "active"
    private const val ACTIVE_ID = "@active"
    private const val LATE = 2 * 3600_000L

    private fun prefs(c: Context) = c.getSharedPreferences("reminders", Context.MODE_PRIVATE)

    fun save(c: Context, json: String) {
        prefs(c).edit().putString("list", json).commit()
        // The unfinished workout reminder leaves the status bar as soon as the list stops asking for it.
        val list = try { JSONArray(json) } catch (_: Exception) { JSONArray() }
        val wanted = (0 until list.length()).any { list.optJSONObject(it)?.optString("id") == ACTIVE_ID }
        if (!wanted) c.getSystemService(NotificationManager::class.java)?.cancel(ACTIVE_ID.hashCode())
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

    private fun slot(r: JSONObject): ReminderSlot {
        val d = r.getJSONArray("d")
        return ReminderSlot(
            id = r.getString("id"),
            minuteOfDay = r.getInt("t"),
            days = (0 until d.length()).map { d.getInt(it) }.toSet(),
            on = r.optString("on"),
            from = r.optString("from"),
            everyMin = r.optInt("x"),
            quietUntil = r.optLong("q"),
            done = r.optString("done"),
        )
    }

    private fun next(list: JSONArray, now: Long): Long? =
        ReminderMath.nextAt((0 until list.length()).map { slot(list.getJSONObject(it)) }, now)

    private fun show(c: Context, list: JSONArray, at: Long) {
        val nm = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, c.getString(R.string.channel_routines), NotificationManager.IMPORTANCE_DEFAULT)
            )
            nm.createNotificationChannel(
                NotificationChannel(BREAKS, c.getString(R.string.channel_breaks), NotificationManager.IMPORTANCE_DEFAULT)
            )
            nm.createNotificationChannel(
                NotificationChannel(ACTIVE, c.getString(R.string.channel_active), NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        // now читается один раз на вызов, а не на каждый пункт: на поведение это не влияет.
        val now = System.currentTimeMillis()
        for (n in 0 until list.length()) {
            val r = list.getJSONObject(n)
            val s = slot(r)
            if (!ReminderMath.fires(s, at, now)) continue
            val id = s.id
            val x = s.everyMin * 60_000L
            val channel = when (id) {
                "@desk" -> BREAKS
                ACTIVE_ID -> ACTIVE
                else -> CHANNEL
            }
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
