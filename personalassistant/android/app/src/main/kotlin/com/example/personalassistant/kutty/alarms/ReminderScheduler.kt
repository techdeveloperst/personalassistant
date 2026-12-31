
package com.example.personalassistant.kutty.alarms

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log

class ReminderScheduler(context: Context) {

    companion object {
        private const val TAG = "KuttyReminderScheduler"

        const val ACTION_REMINDER =
            "com.example.personalassistant.kutty.ACTION_REMINDER"

        const val EXTRA_REMINDER_ID = "kutty_reminder_id"
        const val EXTRA_REMINDER_TITLE = "kutty_reminder_title"
        const val EXTRA_REMINDER_MESSAGE = "kutty_reminder_message"
        const val EXTRA_REMINDER_TRIGGER_TIME = "kutty_reminder_trigger_time"

        private const val DEFAULT_MESSAGE = "Your reminder is due"
    }

    private val appContext = context.applicationContext

    private val alarmManager: AlarmManager? =
        appContext.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

    data class ReminderResult(
        val success: Boolean,
        val reminderId: Long,
        val message: String,
        val requiresExactAlarmPermission: Boolean = false
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "success" to success,
            "reminderId" to reminderId,
            "message" to message,
            "requiresExactAlarmPermission" to requiresExactAlarmPermission
        )
    }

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
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true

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

    fun scheduleExactReminder(
        reminderId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String = DEFAULT_MESSAGE
    ): ReminderResult {

        if (reminderId <= 0L) {
            return failure(reminderId, "Invalid reminder ID.")
        }

        if (triggerAtMillis <= System.currentTimeMillis()) {
            return failure(reminderId, "Reminder time must be in the future.")
        }

        if (title.isBlank()) {
            return failure(reminderId, "Reminder title cannot be empty.")
        }

        val manager = alarmManager
            ?: return failure(reminderId, "Alarm service is unavailable.")

        if (!canScheduleExactAlarms()) {
            return ReminderResult(
                success = false,
                reminderId = reminderId,
                message = "Exact alarm permission is required. Please enable it in Android settings.",
                requiresExactAlarmPermission = true
            )
        }

        return try {
            val pendingIntent = createPendingIntent(
                reminderId,
                triggerAtMillis,
                title,
                message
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

            Log.d(TAG, "Exact reminder scheduled: $reminderId")

            ReminderResult(
                success = true,
                reminderId = reminderId,
                message = "Exact reminder scheduled successfully."
            )
        } catch (exception: SecurityException) {
            Log.e(TAG, "Exact reminder permission denied", exception)

            ReminderResult(
                success = false,
                reminderId = reminderId,
                message = "Android denied exact reminder scheduling permission.",
                requiresExactAlarmPermission = true
            )
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to schedule exact reminder", exception)
            failure(
                reminderId,
                "Unable to schedule reminder: ${exception.message ?: "Unknown error"}"
            )
        }
    }

    fun scheduleInexactReminder(
        reminderId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String = DEFAULT_MESSAGE
    ): ReminderResult {

        if (reminderId <= 0L) {
            return failure(reminderId, "Invalid reminder ID.")
        }

        if (triggerAtMillis <= System.currentTimeMillis()) {
            return failure(reminderId, "Reminder time must be in the future.")
        }

        if (title.isBlank()) {
            return failure(reminderId, "Reminder title cannot be empty.")
        }

        val manager = alarmManager
            ?: return failure(reminderId, "Alarm service is unavailable.")

        return try {
            val pendingIntent = createPendingIntent(
                reminderId,
                triggerAtMillis,
                title,
                message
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

            Log.d(TAG, "Inexact reminder scheduled: $reminderId")

            ReminderResult(
                success = true,
                reminderId = reminderId,
                message = "Inexact reminder scheduled successfully."
            )
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to schedule inexact reminder", exception)
            failure(
                reminderId,
                "Unable to schedule reminder: ${exception.message ?: "Unknown error"}"
            )
        }
    }

    fun cancelReminder(reminderId: Long): Boolean {
        if (reminderId <= 0L) return false

        val manager = alarmManager ?: return false

        return try {
            val pendingIntent = getExistingPendingIntent(reminderId)
                ?: return false

            manager.cancel(pendingIntent)
            pendingIntent.cancel()

            Log.d(TAG, "Reminder cancelled: $reminderId")
            true
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel reminder", exception)
            false
        }
    }

    fun cancelReminders(reminderIds: List<Long>): Int {
        var cancelledCount = 0

        reminderIds.distinct().forEach { id ->
            if (cancelReminder(id)) cancelledCount++
        }

        return cancelledCount
    }

    fun isReminderScheduled(reminderId: Long): Boolean {
        if (reminderId <= 0L) return false

        return try {
            getExistingPendingIntent(reminderId) != null
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to check reminder", exception)
            false
        }
    }

    fun getReminderStatus(): Map<String, Any?> = mapOf(
        "available" to (alarmManager != null),
        "exactAlarmPermissionGranted" to canScheduleExactAlarms(),
        "androidVersion" to Build.VERSION.SDK_INT
    )

    private fun createPendingIntent(
        reminderId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String
    ): PendingIntent {

        val intent = Intent(
            appContext,
            ReminderReceiver::class.java
        ).apply {
            action = ACTION_REMINDER
            data = Uri.parse("kutty://reminder/$reminderId")

            putExtra(EXTRA_REMINDER_ID, reminderId)
            putExtra(EXTRA_REMINDER_TITLE, title.trim())
            putExtra(
                EXTRA_REMINDER_MESSAGE,
                message.ifBlank { DEFAULT_MESSAGE }
            )
            putExtra(EXTRA_REMINDER_TRIGGER_TIME, triggerAtMillis)
        }

        var flags = PendingIntent.FLAG_UPDATE_CURRENT

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }

        return PendingIntent.getBroadcast(
            appContext,
            pendingIntentRequestCode(reminderId),
            intent,
            flags
        )
    }

    private fun getExistingPendingIntent(reminderId: Long): PendingIntent? {
        val intent = Intent(
            appContext,
            ReminderReceiver::class.java
        ).apply {
            action = ACTION_REMINDER
            data = Uri.parse("kutty://reminder/$reminderId")
        }

        var flags = PendingIntent.FLAG_NO_CREATE

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }

        return PendingIntent.getBroadcast(
            appContext,
            pendingIntentRequestCode(reminderId),
            intent,
            flags
        )
    }

    private fun pendingIntentRequestCode(reminderId: Long): Int {
        return (reminderId xor (reminderId ushr 32)).toInt() and Int.MAX_VALUE
    }

    private fun failure(
        reminderId: Long,
        message: String
    ) = ReminderResult(
        success = false,
        reminderId = reminderId,
        message = message
    )
}
