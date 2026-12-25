package dev.like007.opora

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.units.Energy
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId

/** Запись тренировок в Health Connect. Приложение только пишет, ничего не читает. */
object Health {
    const val REQUEST = 8
    private const val PROVIDER = "com.google.android.apps.healthdata"
    private val scope = MainScope()
    private val contract by lazy { PermissionController.createRequestPermissionResultContract() }

    val permissions = setOf(
        HealthPermission.getWritePermission(ExerciseSessionRecord::class),
        HealthPermission.getWritePermission(ActiveCaloriesBurnedRecord::class),
    )

    private fun available(c: Context) = HealthConnectClient.getSdkStatus(c, PROVIDER)

    /** none: службы нет. update: её нужно обновить. off: нет разрешений. on: можно писать. */
    fun status(c: Context, f: (String) -> Unit) {
        when (available(c)) {
            HealthConnectClient.SDK_AVAILABLE -> {}
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> return f("update")
            else -> return f("none")
        }
        scope.launch {
            f(
                try {
                    val got = HealthConnectClient.getOrCreate(c).permissionController.getGrantedPermissions()
                    if (got.containsAll(permissions)) "on" else "off"
                } catch (e: Exception) {
                    Log.w("opora", "health status", e)
                    "none"
                }
            )
        }
    }

    /** С Android 14 это обычные разрешения системы, раньше их выдаёт приложение Health Connect. */
    fun ask(a: Activity) {
        if (Build.VERSION.SDK_INT >= 34) a.requestPermissions(permissions.toTypedArray(), REQUEST)
        else a.startActivityForResult(contract.createIntent(a, permissions), REQUEST)
    }

    fun granted(code: Int, data: Intent?) = contract.parseResult(code, data).containsAll(permissions)

    fun open(a: Activity) = try {
        a.startActivity(HealthConnectClient.getHealthConnectManageDataIntent(a, PROVIDER))
        true
    } catch (e: Exception) {
        false
    }

    private fun meta(id: String, manual: Boolean) =
        if (manual) Metadata.manualEntry(id, 1) else Metadata.activelyRecorded(Device(type = Device.TYPE_PHONE), id, 1)

    fun write(c: Context, json: String, f: (Boolean) -> Unit) {
        if (available(c) != HealthConnectClient.SDK_AVAILABLE) return f(false)
        scope.launch {
            f(
                try {
                    val j = JSONObject(json)
                    val id = j.getString("id")
                    val manual = j.getBoolean("manual")
                    val start = Instant.ofEpochMilli(j.getLong("start"))
                    val end = Instant.ofEpochMilli(j.getLong("end"))
                    val zone = ZoneId.systemDefault().rules
                    val list = mutableListOf<Record>(
                        ExerciseSessionRecord(
                            startTime = start,
                            startZoneOffset = zone.getOffset(start),
                            endTime = end,
                            endZoneOffset = zone.getOffset(end),
                            metadata = meta(id, manual),
                            exerciseType = when (j.getString("type")) {
                                "run" -> ExerciseSessionRecord.EXERCISE_TYPE_RUNNING
                                "walk" -> ExerciseSessionRecord.EXERCISE_TYPE_WALKING
                                else -> ExerciseSessionRecord.EXERCISE_TYPE_CALISTHENICS
                            },
                            title = j.getString("title"),
                        )
                    )
                    val kcal = j.getDouble("kcal")
                    if (kcal >= 1) {
                        list += ActiveCaloriesBurnedRecord(
                            startTime = start,
                            startZoneOffset = zone.getOffset(start),
                            endTime = end,
                            endZoneOffset = zone.getOffset(end),
                            energy = Energy.kilocalories(kcal),
                            metadata = meta("$id-kcal", manual),
                        )
                    }
                    HealthConnectClient.getOrCreate(c).insertRecords(list)
                    true
                } catch (e: Exception) {
                    Log.w("opora", "health write", e)
                    false
                }
            )
        }
    }

    fun delete(c: Context, id: String, f: (Boolean) -> Unit) {
        if (available(c) != HealthConnectClient.SDK_AVAILABLE) return f(false)
        scope.launch {
            f(
                try {
                    val client = HealthConnectClient.getOrCreate(c)
                    client.deleteRecords(ExerciseSessionRecord::class, emptyList(), listOf(id))
                    client.deleteRecords(ActiveCaloriesBurnedRecord::class, emptyList(), listOf("$id-kcal"))
                    true
                } catch (e: Exception) {
                    Log.w("opora", "health delete", e)
                    false
                }
            )
        }
    }
}
