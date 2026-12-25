package dev.like007.opora

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Ярлыки в лаунчере живут отдельно, в activity-alias: так меняется название приложения. */
class HostActivity : FlutterActivity() {
    private val aliases = mapOf(
        "sys" to MAIN,
        "ru" to "NameRu",
        "myo" to "NameMyo",
        "muscle" to "NameMuscle",
        "strong" to "NameStrong",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "opora/host")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "name" -> try {
                    setName(call.arguments as String)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("name", e.message, null)
                }
                "accent" -> result.success(
                    if (Build.VERSION.SDK_INT >= 31) getColor(android.R.color.system_accent1_600) else null
                )
                "remind" -> {
                    Reminders.save(applicationContext, call.arguments as String)
                    result.success(null)
                }
                "say" -> {
                    Voice.say(this, call.arguments as String)
                    result.success(null)
                }
                "beep" -> {
                    Voice.beep(call.arguments == true)
                    result.success(null)
                }
                "hush" -> {
                    Voice.hush()
                    result.success(null)
                }
                "voice" -> Voice.check(this) { result.success(it) }
                "opened" -> result.success(
                    if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) null else take(intent)
                )
                "askNotify" -> when {
                    getSystemService(NotificationManager::class.java).areNotificationsEnabled() -> result.success(true)
                    Build.VERSION.SDK_INT >= 33 && asked == null -> {
                        asked = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
                    }
                    else -> result.success(false)
                }
                else -> result.notImplemented()
            }
        }
    }

    private var channel: MethodChannel? = null
    private var asked: MethodChannel.Result? = null

    /** Комплекс из уведомления. Читается один раз. */
    private fun take(i: Intent): String? = i.getStringExtra("routine").also { i.removeExtra("routine") }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        take(intent)?.let { channel?.invokeMethod("open", it) }
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, granted: IntArray) {
        super.onRequestPermissionsResult(code, names, granted)
        if (code == 7) {
            asked?.success(granted.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            asked = null
        }
    }

    /**
     * Android закрывает окно, если его ярлык отключить явно. Возврат к состоянию из манифеста (там все,
     * кроме основного, выключены) окно не трогает. Основной приходится отключать явно, поэтому он гаснет
     * позже, когда приложение свернут.
     */
    private fun setName(id: String) {
        val target = aliases.getValue(id)
        prefs.edit().putString("alias", target).commit()
        set(target, if (target == MAIN) PackageManager.COMPONENT_ENABLED_STATE_DEFAULT else PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
        aliases.values.filter { it != target && it != MAIN }.forEach { set(it, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT) }
    }

    override fun onDestroy() {
        Voice.release()
        super.onDestroy()
    }

    override fun onStop() {
        super.onStop()
        if ((prefs.getString("alias", null) ?: MAIN) != MAIN) set(MAIN, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
    }

    private val prefs get() = getSharedPreferences("host", MODE_PRIVATE)

    private fun set(name: String, want: Int) {
        val c = ComponentName(packageName, "dev.like007.opora.$name")
        if (packageManager.getComponentEnabledSetting(c) != want) {
            packageManager.setComponentEnabledSetting(c, want, PackageManager.DONT_KILL_APP)
        }
    }

    private companion object {
        const val MAIN = "MainActivity"
    }
}
