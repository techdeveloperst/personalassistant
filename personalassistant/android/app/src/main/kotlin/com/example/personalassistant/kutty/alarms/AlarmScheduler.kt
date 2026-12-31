

package com.example.personalassistant.kutty.alarms

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log

class AlarmScheduler(context: Context) {

    companion object {
        private const val TAG = "KuttyAlarmScheduler"

        const val EXTRA_ALARM_ID = "kutty_alarm_id"
        const val EXTRA_ALARM_TITLE = "kutty_alarm_title"
        const val EXTRA_ALARM_MESSAGE = "kutty_alarm_message"
        const val EXTRA_TRIGGER_TIME = "kutty_trigger_time"

         const val ACTION_ALARM =
            "com.example.personalassistant.kutty.ACTION_ALARM"
    }

    private val appContext = context.applicationContext

    private val alarmManager: AlarmManager? =
        appContext.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

    data class AlarmResult(
        val success: Boolean,
        val alarmId: Long,
        val message: String,
        val requiresExactAlarmPermission: Boolean = false
    ) {
        fun toMap(): Map<String, Any?> {
            return mapOf(
                "success" to success,
                "alarmId" to alarmId,
                "message" to message,
                "requiresExactAlarmPermission" to
                        requiresExactAlarmPermission
            )
        }
    }

    // ---------------------------------------------------------
    // EXACT ALARM PERMISSION
    // ---------------------------------------------------------

    fun canScheduleExactAlarms(): Boolean {

        val manager = alarmManager ?: return false

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                manager.canScheduleExactAlarms()
            } catch (exception: Exception) {
                Log.e(TAG, "Unable to check exact alarm permission", exception)
                false
            }
        } else {
            true
        }
    }

    fun openExactAlarmSettings(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        return try {

            val intent = Intent(
                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM
            ).apply {
                data = Uri.parse("package:${appContext.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            appContext.startActivity(intent)
            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open exact alarm settings", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // SCHEDULE EXACT ALARM
    // ---------------------------------------------------------

    fun scheduleExactAlarm(
        alarmId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String = "Your alarm is ringing"
    ): AlarmResult {

        if (alarmId <= 0L) {
            return failure(alarmId, "Invalid alarm ID.")
        }

        if (triggerAtMillis <= System.currentTimeMillis()) {
            return failure(
                alarmId,
                "Alarm time must be in the future."
            )
        }

        if (title.isBlank()) {
            return failure(alarmId, "Alarm title cannot be empty.")
        }

        val manager = alarmManager
            ?: return failure(alarmId, "Alarm service is unavailable.")

        if (!canScheduleExactAlarms()) {
            return AlarmResult(
                success = false,
                alarmId = alarmId,
                message = "Exact alarm permission is required. Please enable it in Android settings.",
                requiresExactAlarmPermission = true
            )
        }

        return try {

            val pendingIntent = createPendingIntent(
                alarmId = alarmId,
                title = title,
                message = message,
                triggerAtMillis = triggerAtMillis
            )

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {

                manager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )

            } else {

                manager.setExact(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )
            }

            Log.d(TAG, "Exact alarm scheduled: $alarmId")

            AlarmResult(
                success = true,
                alarmId = alarmId,
                message = "Exact alarm scheduled successfully."
            )

        } catch (exception: SecurityException) {

            Log.e(TAG, "Exact alarm permission denied", exception)

            AlarmResult(
                success = false,
                alarmId = alarmId,
                message = "Android denied exact alarm scheduling permission.",
                requiresExactAlarmPermission = true
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to schedule exact alarm", exception)

            failure(
                alarmId,
                "Unable to schedule alarm: ${exception.message ?: "Unknown error"}"
            )
        }
    }

    // ---------------------------------------------------------
    // SCHEDULE INEXACT ALARM
    // ---------------------------------------------------------

    fun scheduleInexactAlarm(
        alarmId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String = "Your reminder is due"
    ): AlarmResult {

        if (alarmId <= 0L) {
            return failure(alarmId, "Invalid alarm ID.")
        }

        if (triggerAtMillis <= System.currentTimeMillis()) {
            return failure(
                alarmId,
                "Alarm time must be in the future."
            )
        }

        if (title.isBlank()) {
            return failure(alarmId, "Alarm title cannot be empty.")
        }

        val manager = alarmManager
            ?: return failure(alarmId, "Alarm service is unavailable.")

        return try {

            val pendingIntent = createPendingIntent(
                alarmId = alarmId,
                title = title,
                message = message,
                triggerAtMillis = triggerAtMillis
            )

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {

                manager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )

            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT) {

                manager.setWindow(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    60_000L,
                    pendingIntent
                )

            } else {

                manager.set(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )
            }

            Log.d(TAG, "Inexact alarm scheduled: $alarmId")

            AlarmResult(
                success = true,
                alarmId = alarmId,
                message = "Inexact alarm scheduled successfully."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to schedule inexact alarm", exception)

            failure(
                alarmId,
                "Unable to schedule alarm: ${exception.message ?: "Unknown error"}"
            )
        }
    }

    // ---------------------------------------------------------
    // CREATE PENDING INTENT
    // ---------------------------------------------------------

    private fun createPendingIntent(
        alarmId: Long,
        title: String,
        message: String,
        triggerAtMillis: Long
    ): PendingIntent {

        val intent = Intent(
            appContext,
            AlarmReceiver::class.java
        ).apply {

            action = ACTION_ALARM

            data = Uri.parse(
                "kutty://alarm/$alarmId"
            )

            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_ALARM_TITLE, title.trim())
            putExtra(
                EXTRA_ALARM_MESSAGE,
                message.ifBlank { "Your alarm is ringing" }
            )
            putExtra(EXTRA_TRIGGER_TIME, triggerAtMillis)
        }

        var flags = PendingIntent.FLAG_UPDATE_CURRENT

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }

        return PendingIntent.getBroadcast(
            appContext,
            pendingIntentRequestCode(alarmId),
            intent,
            flags
        )
    }

    // ---------------------------------------------------------
    // CANCEL ALARM
    // ---------------------------------------------------------

    fun cancelAlarm(alarmId: Long): Boolean {

        if (alarmId <= 0L) return false

        val manager = alarmManager ?: return false

        return try {

            val intent = Intent(
                appContext,
                AlarmReceiver::class.java
            ).apply {
                action = ACTION_ALARM
                data = Uri.parse("kutty://alarm/$alarmId")
            }

            var flags = PendingIntent.FLAG_NO_CREATE

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = flags or PendingIntent.FLAG_IMMUTABLE
            }

            val pendingIntent = PendingIntent.getBroadcast(
                appContext,
                pendingIntentRequestCode(alarmId),
                intent,
                flags
            )

            if (pendingIntent == null) {
                return false
            }

            manager.cancel(pendingIntent)
            pendingIntent.cancel()

            Log.d(TAG, "Alarm cancelled: $alarmId")
            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to cancel alarm", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // CHECK ALARM EXISTENCE
    // ---------------------------------------------------------

    fun isAlarmScheduled(alarmId: Long): Boolean {

        if (alarmId <= 0L) return false

        return try {

            val intent = Intent(
                appContext,
                AlarmReceiver::class.java
            ).apply {
                action = ACTION_ALARM
                data = Uri.parse("kutty://alarm/$alarmId")
            }

            var flags = PendingIntent.FLAG_NO_CREATE

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = flags or PendingIntent.FLAG_IMMUTABLE
            }

            val pendingIntent = PendingIntent.getBroadcast(
                appContext,
                pendingIntentRequestCode(alarmId),
                intent,
                flags
            )

            pendingIntent != null

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to check alarm", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // CANCEL ALL ALARMS
    // ---------------------------------------------------------

    /**
     * Cancels alarms whose IDs are supplied by your local database.
     *
     * AlarmManager does not provide a general API to enumerate
     * all PendingIntents created by this application.
     */
    fun cancelAlarms(alarmIds: List<Long>): Int {

        var cancelledCount = 0

        alarmIds.distinct().forEach { alarmId ->
            if (cancelAlarm(alarmId)) {
                cancelledCount++
            }
        }

        return cancelledCount
    }

    // ---------------------------------------------------------
    // ALARM STATUS
    // ---------------------------------------------------------

    fun getAlarmStatus(): Map<String, Any?> {

        return mapOf(
            "available" to (alarmManager != null),
            "exactAlarmPermissionGranted" to
                    canScheduleExactAlarms(),
            "androidVersion" to Build.VERSION.SDK_INT
        )
    }

    // ---------------------------------------------------------
    // HELPER
    // ---------------------------------------------------------

    /**
     * PendingIntent request codes are Ints, while persisted alarm IDs are Longs.
     * Keep a deterministic request code; the unique data URI in each Intent is
     * also part of PendingIntent identity and prevents alarms sharing a token.
     */
    private fun pendingIntentRequestCode(alarmId: Long): Int {
        return (alarmId xor (alarmId ushr 32)).toInt() and Int.MAX_VALUE
    }

    private fun failure(
        alarmId: Long,
        message: String
    ): AlarmResult {

        return AlarmResult(
            success = false,
            alarmId = alarmId,
            message = message
        )
    }
}

