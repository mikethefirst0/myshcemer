package dev.like007.opora

import android.Manifest
import android.app.LocaleManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.LocaleList
import android.provider.Settings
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
                // С Android 13 язык приложения хранит система: он виден и меняется в её настройках.
                "lang" -> result.success(
                    if (Build.VERSION.SDK_INT >= 33) {
                        getSystemService(LocaleManager::class.java).applicationLocales.toLanguageTags()
                    } else null
                )
                "setLang" -> result.success(Build.VERSION.SDK_INT >= 33 && setLang(call.arguments as String))
                "remind" -> {
                    Reminders.save(applicationContext, call.arguments as String)
                    result.success(null)
                }
                "say" -> {
                    val a = call.arguments as List<*>
                    Voice.say(this, a[0] as String, a[1] as String)
                    result.success(null)
                }
                "health" -> Health.status(applicationContext) { result.success(it) }
                "healthAsk" -> if (healthAsked != null) result.success(false) else try {
                    healthAsked = result
                    Health.ask(this)
                } catch (e: Exception) {
                    healthAsked = null
                    result.success(false)
                }
                "healthOpen" -> result.success(Health.open(this))
                "healthWrite" -> Health.write(applicationContext, call.arguments as String) { result.success(it) }
                "healthDelete" -> Health.delete(applicationContext, call.arguments as String) { result.success(it) }
                "widget" -> {
                    TodayWidget.save(applicationContext, call.arguments as String)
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
                "voice" -> Voice.check(this, call.arguments as String) { result.success(it) }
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
                "notify" -> result.success(
                    getSystemService(NotificationManager::class.java).areNotificationsEnabled()
                )
                "notifyOpen" -> result.success(openNotify())
                "updateInstall" -> {
                    val url = call.arguments as? String
                    if (url == null) {
                        result.success("failed")
                    } else {
                        Updater.download(this, url) { status ->
                            if (status == "downloaded") {
                                result.success(Updater.install(this))
                            } else {
                                result.success(status)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun openNotify(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        )
        true
    } catch (e: Exception) {
        false
    }

    private fun setLang(tag: String) = try {
        if (Build.VERSION.SDK_INT >= 33) {
            getSystemService(LocaleManager::class.java).applicationLocales =
                if (tag.isEmpty()) LocaleList.getEmptyLocaleList() else LocaleList.forLanguageTags(tag)
        }
        true
    } catch (e: Exception) {
        false
    }

    private var channel: MethodChannel? = null
    private var asked: MethodChannel.Result? = null
    private var healthAsked: MethodChannel.Result? = null

    /** Комплекс из уведомления или виджета. Читается один раз. Из настроек здоровья приходит запрос на пояснение. */
    private fun take(i: Intent): String? {
        if (i.action == RATIONALE || i.action == Intent.ACTION_VIEW_PERMISSION_USAGE) {
            i.action = null
            return "@health"
        }
        val id = i.getStringExtra("routine").also { i.removeExtra("routine") }
        // Быстрые действия значка описаны в XML, где знак @ означал бы ссылку на ресурс.
        return if (id != null && id.startsWith("go.")) "@" + id.substring(3) else id
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        super.onActivityResult(code, result, data)
        if (code == Health.REQUEST) {
            healthAsked?.success(Health.granted(result, data))
            healthAsked = null
        }
    }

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
        if (code == Health.REQUEST) {
            healthAsked?.success(granted.isNotEmpty() && granted.all { it == PackageManager.PERMISSION_GRANTED })
            healthAsked = null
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

    override fun onResume() {
        super.onResume()
        // После разрешения «установка из неизвестных источников» продолжаем установку.
        if (Updater.hasPending() && packageManager.canRequestPackageInstalls()) Updater.install(this)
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
        const val RATIONALE = "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"
    }
}
