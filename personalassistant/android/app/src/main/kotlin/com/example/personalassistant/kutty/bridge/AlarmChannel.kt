
package com.example.personalassistant.kutty.bridge

import android.app.Activity
import android.content.Context
import android.util.Log
import com.example.personalassistant.kutty.alarms.AlarmNotificationManager
import com.example.personalassistant.kutty.alarms.AlarmScheduler
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class AlarmChannel(
    private val context: Context,
    private val activityProvider: () -> Activity? = { null }
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "KuttyAlarmChannel"

        const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/alarms"
    }

    private val alarmScheduler = AlarmScheduler(context)

    private val notificationManager =
        AlarmNotificationManager(context)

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

        Log.d(TAG, "Alarm channel registered")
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

                "scheduleExactAlarm" -> {
                    handleScheduleExactAlarm(call, result)
                }

                "scheduleInexactAlarm" -> {
                    handleScheduleInexactAlarm(call, result)
                }

                "cancelAlarm" -> {
                    handleCancelAlarm(call, result)
                }

                "cancelAlarms" -> {
                    handleCancelAlarms(call, result)
                }

                "isAlarmScheduled" -> {
                    handleIsAlarmScheduled(call, result)
                }

                "canScheduleExactAlarms" -> {
                    result.success(
                        alarmScheduler.canScheduleExactAlarms()
                    )
                }

                "openExactAlarmSettings" -> {
                    result.success(
                        alarmScheduler.openExactAlarmSettings()
                    )
                }

                "getAlarmStatus" -> {
                    result.success(
                        alarmScheduler.getAlarmStatus()
                    )
                }

                "showAlarmNotification" -> {
                    handleShowAlarmNotification(call, result)
                }

                "updateAlarmNotification" -> {
                    handleUpdateAlarmNotification(call, result)
                }

                "cancelAlarmNotification" -> {
                    handleCancelAlarmNotification(call, result)
                }

                "cancelAllAlarmNotifications" -> {
                    result.success(
                        notificationManager
                            .cancelAllAlarmNotifications()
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

            Log.e(TAG, "Alarm channel error: ${call.method}", exception)

            result.error(
                "ALARM_CHANNEL_ERROR",
                exception.message ?: "Unable to execute alarm operation.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // SCHEDULE EXACT ALARM
    // ---------------------------------------------------------

    private fun handleScheduleExactAlarm(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()
        val triggerAtMillis =
            call.argument<Number>("triggerAtMillis")?.toLong()

        val title = call.argument<String>("title")
        val message = call.argument<String>("message")
            ?: "Your alarm is ringing"

        if (alarmId == null ||
            triggerAtMillis == null ||
            title == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId, triggerAtMillis and title are required.",
                null
            )
            return
        }

        val alarmResult = alarmScheduler.scheduleExactAlarm(
            alarmId = alarmId,
            triggerAtMillis = triggerAtMillis,
            title = title,
            message = message
        )

        result.success(alarmResult.toMap())
    }

    // ---------------------------------------------------------
    // SCHEDULE INEXACT ALARM
    // ---------------------------------------------------------

    private fun handleScheduleInexactAlarm(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()
        val triggerAtMillis =
            call.argument<Number>("triggerAtMillis")?.toLong()

        val title = call.argument<String>("title")
        val message = call.argument<String>("message")
            ?: "Your reminder is due"

        if (alarmId == null ||
            triggerAtMillis == null ||
            title == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId, triggerAtMillis and title are required.",
                null
            )
            return
        }

        val alarmResult = alarmScheduler.scheduleInexactAlarm(
            alarmId = alarmId,
            triggerAtMillis = triggerAtMillis,
            title = title,
            message = message
        )

        result.success(alarmResult.toMap())
    }

    // ---------------------------------------------------------
    // CANCEL ONE ALARM
    // ---------------------------------------------------------

    private fun handleCancelAlarm(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()

        if (alarmId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId is required.",
                null
            )
            return
        }

        val cancelled = alarmScheduler.cancelAlarm(alarmId)

        val notificationCancelled =
            notificationManager.cancelAlarmNotification(alarmId)

        result.success(
            mapOf(
                "success" to cancelled,
                "notificationCancelled" to notificationCancelled,
                "alarmId" to alarmId
            )
        )
    }

    // ---------------------------------------------------------
    // CANCEL MULTIPLE ALARMS
    // ---------------------------------------------------------

    private fun handleCancelAlarms(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmIds = call.argument<List<Number>>("alarmIds")

        if (alarmIds == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmIds list is required.",
                null
            )
            return
        }

        val ids = alarmIds.map { it.toLong() }.distinct()

        val cancelledCount = alarmScheduler.cancelAlarms(ids)

        ids.forEach { id ->
            notificationManager.cancelAlarmNotification(id)
        }

        result.success(
            mapOf(
                "success" to true,
                "cancelledCount" to cancelledCount
            )
        )
    }

    // ---------------------------------------------------------
    // CHECK ALARM
    // ---------------------------------------------------------

    private fun handleIsAlarmScheduled(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()

        if (alarmId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId is required.",
                null
            )
            return
        }

        result.success(
            alarmScheduler.isAlarmScheduled(alarmId)
        )
    }

    // ---------------------------------------------------------
    // SHOW ALARM NOTIFICATION
    // ---------------------------------------------------------

    private fun handleShowAlarmNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()
        val title = call.argument<String>("title")
        val message = call.argument<String>("message")
            ?: "Your alarm is ringing"

        if (alarmId == null || title == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId and title are required.",
                null
            )
            return
        }

        result.success(
            notificationManager.showAlarmNotification(
                alarmId,
                title,
                message
            )
        )
    }

    // ---------------------------------------------------------
    // UPDATE ALARM NOTIFICATION
    // ---------------------------------------------------------

    private fun handleUpdateAlarmNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()
        val title = call.argument<String>("title")
        val message = call.argument<String>("message")

        if (alarmId == null ||
            title == null ||
            message == null
        ) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId, title and message are required.",
                null
            )
            return
        }

        result.success(
            notificationManager.updateAlarmNotification(
                alarmId,
                title,
                message
            )
        )
    }

    // ---------------------------------------------------------
    // CANCEL ALARM NOTIFICATION
    // ---------------------------------------------------------

    private fun handleCancelAlarmNotification(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val alarmId = call.argument<Number>("alarmId")?.toLong()

        if (alarmId == null) {
            result.error(
                "INVALID_ARGUMENTS",
                "alarmId is required.",
                null
            )
            return
        }

        result.success(
            notificationManager.cancelAlarmNotification(alarmId)
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun unregister() {

        if (::methodChannel.isInitialized) {
            methodChannel.setMethodCallHandler(null)
        }

        Log.d(TAG, "Alarm channel unregistered")
    }
}
