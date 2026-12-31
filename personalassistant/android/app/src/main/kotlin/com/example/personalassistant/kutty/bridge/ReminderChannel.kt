
package com.example.personalassistant.kutty.bridge

import android.content.Context
import android.util.Log
import com.example.personalassistant.kutty.alarms.ReminderNotificationManager
import com.example.personalassistant.kutty.alarms.ReminderScheduler
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class ReminderChannel(
    context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "KuttyReminderChannel"

        const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/reminders"
    }

    private val appContext = context.applicationContext

    // Independent reminder scheduler.
    private val reminderScheduler =
        ReminderScheduler(appContext)

    // Independent reminder notification manager.
    private val notificationManager =
        ReminderNotificationManager(appContext)

    private lateinit var methodChannel: MethodChannel

    // ---------------------------------------------------------
    // REGISTER CHANNEL
    // ---------------------------------------------------------

    fun register(flutterEngine: FlutterEngine) {

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        )

        methodChannel.setMethodCallHandler(this)

        Log.d(TAG, "Reminder channel registered")
    }

    // ---------------------------------------------------------
    // HANDLE FLUTTER METHODS
    // ---------------------------------------------------------

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        try {

            when (call.method) {

                "scheduleReminder" -> {
                    handleScheduleReminder(call, result)
                }

                "scheduleExactReminder" -> {
                    handleScheduleExactReminder(call, result)
                }

                "scheduleInexactReminder" -> {
                    handleScheduleInexactReminder(call, result)
                }

                "cancelReminder" -> {
                    handleCancelReminder(call, result)
                }

                "cancelReminders" -> {
                    handleCancelReminders(call, result)
                }

                "isReminderScheduled" -> {
                    handleIsReminderScheduled(call, result)
                }

                "showReminderNotification" -> {
                    handleShowReminderNotification(call, result)
                }

                "updateReminderNotification" -> {
                    handleUpdateReminderNotification(call, result)
                }

                "cancelReminderNotification" -> {
                    handleCancelReminderNotification(call, result)
                }

                "getReminderStatus" -> {
                    handleGetReminderStatus(result)
                }

                "canScheduleExactAlarms" -> {
                    result.success(
                        reminderScheduler.canScheduleExactAlarms()
                    )
                }

                "openExactAlarmSettings" -> {
                    result.success(
                        reminderScheduler.openExactAlarmSettings()
                    )
                }

                "getNotificationStatus" -> {
                    result.success(
                        notificationManager.getNotificationStatus()
                    )
                }

                else -> {
                    result.notImplemented()
                }
            }

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Reminder operation failed: ${call.method}",
                exception
            )

            result.error(
                "REMINDER_ERROR",
                exception.message
                    ?: "Unable to perform reminder operation.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // SCHEDULE REMINDER
    // ---------------------------------------------------------

    private fun handleScheduleReminder(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        val triggerAtMillis =
            call.argument<Number>("triggerAtMillis")?.toLong()

        val title =
            call.argument<String>("title")

        val message =
            call.argument<String>("message")
                ?: "Your reminder is due"

        val exact =
            call.argument<Boolean>("exact") ?: false

        if (
            reminderId == null ||
            triggerAtMillis == null ||
            title == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId, triggerAtMillis and title are required.",
                null
            )
            return
        }

        val scheduleResult = if (exact) {

            reminderScheduler.scheduleExactReminder(
                reminderId = reminderId,
                triggerAtMillis = triggerAtMillis,
                title = title,
                message = message
            )

        } else {

            reminderScheduler.scheduleInexactReminder(
                reminderId = reminderId,
                triggerAtMillis = triggerAtMillis,
                title = title,
                message = message
            )
        }

        result.success(scheduleResult.toMap())
    }

    // ---------------------------------------------------------
    // SCHEDULE EXACT REMINDER
    // ---------------------------------------------------------

    private fun handleScheduleExactReminder(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        val triggerAtMillis =
            call.argument<Number>("triggerAtMillis")?.toLong()

        val title =
            call.argument<String>("title")

        val message =
            call.argument<String>("message")
                ?: "Your reminder is due"

        if (
            reminderId == null ||
            triggerAtMillis == null ||
            title == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId, triggerAtMillis and title are required.",
                null
            )
            return
        }

        val scheduleResult =
            reminderScheduler.scheduleExactReminder(
                reminderId = reminderId,
                triggerAtMillis = triggerAtMillis,
                title = title,
                message = message
            )

        result.success(scheduleResult.toMap())
    }

    // ---------------------------------------------------------
    // SCHEDULE INEXACT REMINDER
    // ---------------------------------------------------------

    private fun handleScheduleInexactReminder(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        val triggerAtMillis =
            call.argument<Number>("triggerAtMillis")?.toLong()

        val title =
            call.argument<String>("title")

        val message =
            call.argument<String>("message")
                ?: "Your reminder is due"

        if (
            reminderId == null ||
            triggerAtMillis == null ||
            title == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId, triggerAtMillis and title are required.",
                null
            )
            return
        }

        val scheduleResult =
            reminderScheduler.scheduleInexactReminder(
                reminderId = reminderId,
                triggerAtMillis = triggerAtMillis,
                title = title,
                message = message
            )

        result.success(scheduleResult.toMap())
    }

    // ---------------------------------------------------------
    // CANCEL REMINDER
    // ---------------------------------------------------------

    private fun handleCancelReminder(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        if (reminderId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId is required.",
                null
            )
            return
        }

        val cancelled =
            reminderScheduler.cancelReminder(reminderId)

        val notificationCancelled =
            notificationManager.cancelReminderNotification(reminderId)

        result.success(
            mapOf(
                "success" to cancelled,
                "reminderId" to reminderId,
                "notificationCancelled" to notificationCancelled
            )
        )
    }

    // ---------------------------------------------------------
    // CANCEL MULTIPLE REMINDERS
    // ---------------------------------------------------------

    private fun handleCancelReminders(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderIds =
            call.argument<List<Number>>("reminderIds")

        if (reminderIds == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderIds list is required.",
                null
            )
            return
        }

        val ids = reminderIds
            .map { it.toLong() }
            .distinct()

        val cancelledCount =
            reminderScheduler.cancelReminders(ids)

        var notificationsCancelled = 0

        ids.forEach { reminderId ->

            if (
                notificationManager.cancelReminderNotification(
                    reminderId
                )
            ) {
                notificationsCancelled++
            }
        }

        result.success(
            mapOf(
                "success" to true,
                "cancelledCount" to cancelledCount,
                "notificationsCancelled" to notificationsCancelled
            )
        )
    }

    // ---------------------------------------------------------
    // CHECK REMINDER
    // ---------------------------------------------------------

    private fun handleIsReminderScheduled(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        if (reminderId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId is required.",
                null
            )
            return
        }

        result.success(
            reminderScheduler.isReminderScheduled(reminderId)
        )
    }

    // ---------------------------------------------------------
    // SHOW REMINDER NOTIFICATION
    // ---------------------------------------------------------

    private fun handleShowReminderNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        val title =
            call.argument<String>("title")

        val message =
            call.argument<String>("message")
                ?: "Your reminder is due"

        if (reminderId == null || title == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId and title are required.",
                null
            )
            return
        }

        result.success(
            notificationManager.showReminderNotification(
                reminderId = reminderId,
                title = title,
                message = message
            )
        )
    }

    // ---------------------------------------------------------
    // UPDATE REMINDER NOTIFICATION
    // ---------------------------------------------------------

    private fun handleUpdateReminderNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        val title =
            call.argument<String>("title")

        val message =
            call.argument<String>("message")

        if (
            reminderId == null ||
            title == null ||
            message == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId, title and message are required.",
                null
            )
            return
        }

        result.success(
            notificationManager.updateReminderNotification(
                reminderId = reminderId,
                title = title,
                message = message
            )
        )
    }

    // ---------------------------------------------------------
    // CANCEL REMINDER NOTIFICATION
    // ---------------------------------------------------------

    private fun handleCancelReminderNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val reminderId =
            call.argument<Number>("reminderId")?.toLong()

        if (reminderId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "reminderId is required.",
                null
            )
            return
        }

        result.success(
            notificationManager.cancelReminderNotification(
                reminderId
            )
        )
    }

    // ---------------------------------------------------------
    // REMINDER STATUS
    // ---------------------------------------------------------

    private fun handleGetReminderStatus(
        result: MethodChannel.Result
    ) {

        result.success(
            mapOf(
                "exactAlarmPermissionGranted" to
                        reminderScheduler.canScheduleExactAlarms(),

                "reminderServiceAvailable" to
                        reminderScheduler.getReminderStatus()["available"],

                "notificationStatus" to
                        notificationManager.getNotificationStatus()
            )
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun unregister() {

        if (::methodChannel.isInitialized) {
            methodChannel.setMethodCallHandler(null)
        }

        Log.d(TAG, "Reminder channel unregistered")
    }
}
