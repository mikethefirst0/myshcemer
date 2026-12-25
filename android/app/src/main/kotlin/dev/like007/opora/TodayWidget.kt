package dev.like007.opora

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Calendar

/**
 * Виджет «Тренировка дня». Тексты готовит приложение и кладёт в настройки: виджет их только показывает.
 * Вместе с сегодняшним планом приложение кладёт планы на неделю вперёд: без его открытия они не меняются.
 * Если подходящего дня нет, вместо плана стоит приглашение открыть приложение.
 */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = ids.forEach { m.updateAppWidget(it, views(c)) }

    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("widget", Context.MODE_PRIVATE)

        fun save(c: Context, json: String) {
            prefs(c).edit().putString("data", json).commit()
            refresh(c)
        }

        fun refresh(c: Context) {
            val m = AppWidgetManager.getInstance(c) ?: return
            val ids = m.getAppWidgetIds(ComponentName(c, TodayWidget::class.java))
            if (ids.isNotEmpty()) m.updateAppWidget(ids, views(c))
        }

        private fun open(c: Context, id: String, code: Int) = PendingIntent.getActivity(
            c, code,
            Intent(c, HostActivity::class.java)
                .setAction("open:$id")
                .putExtra("routine", id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun views(c: Context): RemoteViews {
            val j = try {
                JSONObject(prefs(c).getString("data", "{}")!!)
            } catch (_: Exception) {
                JSONObject()
            }
            val t = Calendar.getInstance()
            val today = "${t.get(Calendar.YEAR)}-${t.get(Calendar.MONTH) + 1}-${t.get(Calendar.DAY_OF_MONTH)}"
            val d = if (j.optString("day") == today) j else j.optJSONArray("days")?.let { a ->
                (0 until a.length()).mapNotNull { a.optJSONObject(it) }.firstOrNull { it.optString("day") == today }
            }
            fun text(key: String, res: Int) = j.optString(key).ifEmpty { c.getString(res) }
            return RemoteViews(c.packageName, R.layout.widget_today).apply {
                setTextViewText(
                    R.id.title,
                    d?.optString("title")?.ifEmpty { null } ?: text("staleTitle", R.string.widget_title),
                )
                setTextViewText(R.id.text, d?.optString("text") ?: text("stale", R.string.widget_stale))
                setTextViewText(R.id.sub, d?.optString("sub") ?: "")
                setTextViewText(R.id.rest, text("rest", R.string.widget_break))
                setOnClickPendingIntent(R.id.root, open(c, "@today", 11))
                setOnClickPendingIntent(R.id.rest, open(c, "@desk", 12))
            }
        }
    }
}
