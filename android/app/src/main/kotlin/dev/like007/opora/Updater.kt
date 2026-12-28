package dev.like007.opora

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Downloads a release APK from our GitHub repository and hands it to the system installer.
 * FileProvider exposes only the app's private updates directory.
 */
object Updater {
    private const val ALLOWED_PREFIX = "https://github.com/mikethefirst0/myshcemer/releases/"
    private const val MAX_REDIRECTS = 5
    private val busy = AtomicBoolean(false)

    @Volatile
    private var pending: File? = null

    fun hasPending(): Boolean = pending?.exists() == true

    fun download(context: Context, url: String, done: (String) -> Unit) {
        if (!url.startsWith(ALLOWED_PREFIX) || url.contains("..")) {
            done("failed")
            return
        }
        if (!busy.compareAndSet(false, true)) {
            done("busy")
            return
        }
        val appContext = context.applicationContext
        Thread {
            var status = "failed"
            try {
                val dir = File(appContext.getExternalFilesDir(null) ?: appContext.filesDir, "updates").apply { mkdirs() }
                dir.listFiles()?.filter { it.isFile && it.extension == "apk" }?.forEach { it.delete() }
                val file = File(dir, "update.apk")
                val tmp = File(dir, "update.apk.part")
                if (tmp.exists()) tmp.delete()
                var current = URL(url)
                var redirects = 0
                while (true) {
                    val conn = (current.openConnection() as HttpURLConnection).apply {
                        connectTimeout = 20000
                        readTimeout = 30000
                        instanceFollowRedirects = false
                        setRequestProperty("User-Agent", "Myshcemer")
                        setRequestProperty("Accept", "application/octet-stream")
                    }
                    try {
                        val code = conn.responseCode
                        if (code in 300..399 && redirects < MAX_REDIRECTS) {
                            val location = conn.getHeaderField("Location")
                                ?: throw IOException("Redirect without location")
                            current = URL(current, location)
                            redirects++
                            continue
                        }
                        if (code != HttpURLConnection.HTTP_OK) throw IOException("HTTP $code")
                        conn.inputStream.use { input ->
                            tmp.outputStream().use { output -> input.copyTo(output, 64 * 1024) }
                        }
                        break
                    } finally {
                        conn.disconnect()
                    }
                }
                if (tmp.length() < 1024) throw IOException("Empty update")
                val pm = appContext.packageManager
                val info = if (Build.VERSION.SDK_INT >= 33) {
                    pm.getPackageArchiveInfo(tmp.absolutePath, PackageManager.PackageInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    pm.getPackageArchiveInfo(tmp.absolutePath, 0)
                }
                if (info?.packageName != appContext.packageName) throw IOException("Not our package")
                if (file.exists()) file.delete()
                if (!tmp.renameTo(file)) throw IOException("Cannot store update")
                pending = file
                status = "downloaded"
            } catch (_: Exception) {
                pending = null
            } finally {
                busy.set(false)
                Handler(Looper.getMainLooper()).post { done(status) }
            }
        }.start()
    }

    /** Starts the installer or opens the "install unknown apps" screen. Call on the main thread. */
    fun install(activity: Activity): String {
        val file = pending
        if (file == null || !file.exists()) {
            pending = null
            return "missing"
        }
        if (!activity.packageManager.canRequestPackageInstalls()) {
            return try {
                activity.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}"))
                )
                "permission"
            } catch (_: Exception) {
                "failed"
            }
        }
        return try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            pending = null
            activity.startActivity(intent)
            "started"
        } catch (_: Exception) {
            "failed"
        }
    }
}
