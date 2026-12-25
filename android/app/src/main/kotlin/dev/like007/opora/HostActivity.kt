package dev.like007.opora

import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Ярлыки в лаунчере живут отдельно, в activity-alias: так меняется название приложения. */
class HostActivity : FlutterActivity() {
    private val aliases = mapOf(
        "sys" to "MainActivity",
        "ru" to "NameRu",
        "myo" to "NameMyo",
        "muscle" to "NameMuscle",
        "strong" to "NameStrong",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "opora/host").setMethodCallHandler { call, result ->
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
                else -> result.notImplemented()
            }
        }
    }

    private fun setName(id: String) {
        val target = aliases.getValue(id)
        // Сначала включаем новый ярлык, потом гасим прежний: приложение не остаётся без иконки.
        set(target, true)
        aliases.values.filter { it != target }.forEach { set(it, false) }
    }

    private fun set(name: String, on: Boolean) {
        val c = ComponentName(packageName, "dev.like007.opora.$name")
        val want = if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        if (packageManager.getComponentEnabledSetting(c) != want) {
            packageManager.setComponentEnabledSetting(c, want, PackageManager.DONT_KILL_APP)
        }
    }
}
