
package com.example.personalassistant.kutty.alarms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.ParsePosition
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * Restores Kutty alarms after device reboot and application updates.
 *
 * Reads the existing Drift SQLite database.
 * Does not create another database.
 */
class BootReceiver : BroadcastReceiver() {

    companion object {

        private const val TAG = "KuttyBootReceiver"

        private const val DATABASE_NAME = "kutty_database.sqlite"
        private const val TABLE_NAME = "organizer_alarms"

        private const val ACTION_BOOT_COMPLETED =
            Intent.ACTION_BOOT_COMPLETED

        private const val ACTION_MY_PACKAGE_REPLACED =
            Intent.ACTION_MY_PACKAGE_REPLACED

        private const val DEFAULT_MESSAGE = "Your alarm is ringing"
    }

    override fun onReceive(
        context: Context,
        intent: Intent?
    ) {

        val action = intent?.action ?: return

        if (
            action != ACTION_BOOT_COMPLETED &&
            action != ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }

        Log.d(TAG, "Received system event: $action")

        val pendingResult = goAsync()
        val appContext = context.applicationContext

        val executor = Executors.newSingleThreadExecutor()

        executor.execute {

            try {

                restoreScheduledAlarms(appContext)

            } catch (exception: Exception) {

                Log.e(
                    TAG,
                    "Alarm restoration failed",
                    exception
                )

            } finally {

                pendingResult.finish()
                executor.shutdown()
            }
        }
    }

    // ---------------------------------------------------------
    // RESTORE SCHEDULED ALARMS
    // ---------------------------------------------------------

    private fun restoreScheduledAlarms(context: Context) {

        /*
         * Android's path_provider application documents directory
         * maps to the application's files directory.
         *
         * This is the same location used by the existing Drift
         * database configuration.
         */

        val databaseFile = File(
            context.filesDir,
            DATABASE_NAME
        )

        if (!databaseFile.exists()) {

            Log.w(
                TAG,
                "Kutty database does not exist yet: ${databaseFile.absolutePath}"
            )

            return
        }

        var database: SQLiteDatabase? = null

        try {

            database = SQLiteDatabase.openDatabase(
                databaseFile.absolutePath,
                null,
                SQLiteDatabase.OPEN_READONLY
            )

            val cursor = database.rawQuery(
                """
                SELECT id, payload
                FROM $TABLE_NAME
                """.trimIndent(),
                null
            )

            var restoredCount = 0
            var skippedCount = 0

            cursor.use {

                while (it.moveToNext()) {

                    val recordId = it.getString(0)
                    val payload = it.getString(1)

                    try {

                        val alarm = JSONObject(payload)

                        val restored = restoreSingleAlarm(
                            context = context,
                            recordId = recordId,
                            alarm = alarm
                        )

                        if (restored) {
                            restoredCount++
                        } else {
                            skippedCount++
                        }

                    } catch (exception: Exception) {

                        skippedCount++

                        Log.e(
                            TAG,
                            "Unable to restore alarm record: $recordId",
                            exception
                        )
                    }
                }
            }

            Log.i(
                TAG,
                "Alarm restoration completed. Restored=$restoredCount, Skipped=$skippedCount"
            )

        } finally {

            database?.close()
        }
    }

    // ---------------------------------------------------------
    // RESTORE INDIVIDUAL ALARM
    // ---------------------------------------------------------

    private fun restoreSingleAlarm(
        context: Context,
        recordId: String,
        alarm: JSONObject
    ): Boolean {

        val alarmId = alarm.optString("id", recordId)

        if (alarmId.isBlank()) {
            Log.w(TAG, "Skipping alarm with empty ID")
            return false
        }

        // Ignore deleted alarms.
        if (alarm.optBoolean("isDeleted", false)) {
            Log.d(TAG, "Skipping deleted alarm: $alarmId")
            return false
        }

        val status = alarm.optString(
            "status",
            "active"
        )

        // Only active and snoozed alarms should be restored.
        if (status != "active" && status != "snoozed") {

            Log.d(
                TAG,
                "Skipping alarm $alarmId with status $status"
            )

            return false
        }

        /*
         * IMPORTANT:
         * platformAlarmId is the existing native scheduling ID.
         * Never generate a new ID from the String alarm ID.
         */

        val platformAlarmId = alarm.optLong(
            "platformAlarmId",
            -1L
        )

        if (platformAlarmId <= 0L) {

            Log.w(
                TAG,
                "Skipping alarm $alarmId: platformAlarmId is missing or invalid"
            )

            return false
        }

        val title = alarm.optString(
            "title",
            "Kutty Alarm"
        ).ifBlank {
            "Kutty Alarm"
        }

        val description = alarm.optString(
            "description",
            ""
        )

        val message = description.ifBlank {
            DEFAULT_MESSAGE
        }

        val triggerAtMillis: Long

        if (status == "snoozed") {

            // Restore the existing snooze occurrence.
            val snoozeTime = parseIsoDate(
                alarm.optString("nextOccurrenceAt", "")
            ) ?: return false

            if (snoozeTime <= System.currentTimeMillis()) {
                Log.d(TAG, "Expired snooze skipped: $alarmId")
                return false
            }

            triggerAtMillis = snoozeTime

        } else {

            val repeatType = alarm.optString(
                "repeatType",
                "once"
            )

            val scheduledAt = parseIsoDate(
                alarm.optString("scheduledAt", "")
            ) ?: return false

            triggerAtMillis = when (repeatType) {

                "once" -> {

                    if (scheduledAt <= System.currentTimeMillis()) {
                        Log.d(TAG, "Expired one-time alarm skipped: $alarmId")
                        return false
                    }

                    scheduledAt
                }

                "daily",
                "weekdays",
                "weekends",
                "custom" -> {

                    val repeatDays = readRepeatDays(
                        alarm.optJSONArray("repeatDays")
                    )

                    calculateNextRepeatOccurrence(
                        scheduledAt = scheduledAt,
                        repeatType = repeatType,
                        repeatDays = repeatDays
                    ) ?: return false
                }

                else -> {
                    Log.w(
                        TAG,
                        "Unknown repeat type for alarm: $alarmId"
                    )
                    return false
                }
            }
        }

        return scheduleRestoredAlarm(
            context = context,
            alarmId = platformAlarmId,
            triggerAtMillis = triggerAtMillis,
            title = title,
            message = message
        )
    }

    // ---------------------------------------------------------
    // SCHEDULE RESTORED ALARM
    // ---------------------------------------------------------

    private fun scheduleRestoredAlarm(
        context: Context,
        alarmId: Long,
        triggerAtMillis: Long,
        title: String,
        message: String
    ): Boolean {

        if (triggerAtMillis <= System.currentTimeMillis()) {
            return false
        }

        val scheduler = AlarmScheduler(context)

        return try {

            val result = if (scheduler.canScheduleExactAlarms()) {

                val exactResult = scheduler.scheduleExactAlarm(
                    alarmId = alarmId,
                    triggerAtMillis = triggerAtMillis,
                    title = title,
                    message = message
                )

                // Fall back to inexact scheduling if exact scheduling fails.
                if (exactResult.success) {
                    exactResult
                } else {
                    scheduler.scheduleInexactAlarm(
                        alarmId = alarmId,
                        triggerAtMillis = triggerAtMillis,
                        title = title,
                        message = message
                    )
                }

            } else {

                scheduler.scheduleInexactAlarm(
                    alarmId = alarmId,
                    triggerAtMillis = triggerAtMillis,
                    title = title,
                    message = message
                )
            }

            if (result.success) {

                Log.i(
                    TAG,
                    "Restored alarm successfully: $alarmId at $triggerAtMillis"
                )

                true

            } else {

                Log.e(
                    TAG,
                    "Unable to restore alarm $alarmId: ${result.message}"
                )

                false
            }

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Scheduling failed for alarm $alarmId",
                exception
            )

            false
        }
    }

    // ---------------------------------------------------------
    // REPEATING ALARM CALCULATION
    // ---------------------------------------------------------

    private fun calculateNextRepeatOccurrence(
        scheduledAt: Long,
        repeatType: String,
        repeatDays: Set<Int>
    ): Long? {

        val now = System.currentTimeMillis()

        val originalCalendar = Calendar.getInstance().apply {
            timeInMillis = scheduledAt
        }

        val hour = originalCalendar.get(Calendar.HOUR_OF_DAY)
        val minute = originalCalendar.get(Calendar.MINUTE)
        val second = originalCalendar.get(Calendar.SECOND)

        for (offset in 0..7) {

            val candidate = Calendar.getInstance().apply {

                timeInMillis = now

                add(Calendar.DAY_OF_YEAR, offset)

                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, second)
                set(Calendar.MILLISECOND, 0)
            }

            val candidateTime = candidate.timeInMillis

            if (candidateTime <= now) {
                continue
            }

            val dayOfWeek = candidate.get(
                Calendar.DAY_OF_WEEK
            )

            // Convert Android Calendar weekday to Dart weekday.
            // Monday = 1, Sunday = 7.
            val dartWeekday = when (dayOfWeek) {
                Calendar.SUNDAY -> 7
                else -> dayOfWeek - 1
            }

            val matches = when (repeatType) {

                "daily" -> true

                "weekdays" ->
                    dartWeekday in 1..5

                "weekends" ->
                    dartWeekday == 6 || dartWeekday == 7

                "custom" ->
                    repeatDays.contains(dartWeekday)

                else -> false
            }

            if (matches) {
                return candidateTime
            }
        }

        return null
    }

    // ---------------------------------------------------------
    // READ REPEAT DAYS
    // ---------------------------------------------------------

    private fun readRepeatDays(
        array: JSONArray?
    ): Set<Int> {

        if (array == null) {
            return emptySet()
        }

        val days = mutableSetOf<Int>()

        for (index in 0 until array.length()) {

            val day = array.optInt(index, -1)

            if (day in 1..7) {
                days.add(day)
            }
        }

        return days
    }

    // ---------------------------------------------------------
    // PARSE ISO DATE
    // ---------------------------------------------------------

    private fun parseIsoDate(value: String): Long? {

        if (value.isBlank()) {
            return null
        }

        /*
         * Dart DateTime.toIso8601String() may produce:
         *
         * 2026-12-06T18:30:00.000
         * 2026-12-06T18:30:00.000Z
         * 2026-12-06T18:30:00.000+05:30
         *
         * Convert timezone offsets to the format understood by
         * SimpleDateFormat, while keeping local timestamps local.
         */

        var normalized = value.trim()

        if (normalized.endsWith("Z", ignoreCase = true)) {
            normalized = normalized.dropLast(1) + "+0000"
        } else {
            normalized = normalized.replace(
                Regex("([+-]\\d{2}):(\\d{2})$"),
                "$1$2"
            )
        }

        val patterns = listOf(
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss"
        )

        for (pattern in patterns) {

            try {

                val formatter = SimpleDateFormat(
                    pattern,
                    Locale.US
                ).apply {
                    isLenient = false
                    timeZone = TimeZone.getDefault()
                }

                val position = ParsePosition(0)
                val date: Date? = formatter.parse(
                    normalized,
                    position
                )

                if (
                    date != null &&
                    position.index == normalized.length
                ) {
                    return date.time
                }

            } catch (exception: Exception) {

                Log.d(
                    TAG,
                    "Date parsing pattern failed: $pattern"
                )
            }
        }

        Log.e(TAG, "Invalid alarm date: $value")

        return null
    }
}
