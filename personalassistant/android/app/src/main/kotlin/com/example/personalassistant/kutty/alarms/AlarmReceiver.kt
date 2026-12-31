
package com.example.personalassistant.kutty.alarms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Receives scheduled Kutty alarm broadcasts.
 *
 * AlarmScheduler creates the broadcast.
 * AlarmNotificationManager handles notification delivery.
 */
class AlarmReceiver : BroadcastReceiver() {

    companion object {

        private const val TAG = "KuttyAlarmReceiver"

        // Maintain compatibility with existing references.
        const val ACTION_ALARM = AlarmScheduler.ACTION_ALARM

        const val EXTRA_ALARM_ID = AlarmScheduler.EXTRA_ALARM_ID
        const val EXTRA_ALARM_TITLE = AlarmScheduler.EXTRA_ALARM_TITLE
        const val EXTRA_ALARM_MESSAGE = AlarmScheduler.EXTRA_ALARM_MESSAGE
        const val EXTRA_TRIGGER_TIME = AlarmScheduler.EXTRA_TRIGGER_TIME

        const val CHANNEL_ID =
            AlarmNotificationManager.ALARM_CHANNEL_ID

        const val CHANNEL_NAME =
            AlarmNotificationManager.ALARM_CHANNEL_NAME

        private const val DEFAULT_TITLE = "Kutty Alarm"
        private const val DEFAULT_MESSAGE = "It's time!"

        // Legacy compatibility.
        private const val LEGACY_EXTRA_ALARM_ID = "alarm_id"
        private const val LEGACY_EXTRA_ALARM_TITLE = "alarm_title"
        private const val LEGACY_EXTRA_ALARM_MESSAGE = "alarm_message"
    }

    override fun onReceive(
        context: Context,
        intent: Intent
    ) {

        if (intent.action != ACTION_ALARM) {
            Log.w(TAG, "Ignoring unknown alarm action: ${intent.action}")
            return
        }

        try {

            // Read the persisted alarm ID as Long.
            val alarmId = readAlarmId(intent)

            if (alarmId <= 0L) {
                Log.e(TAG, "Invalid alarm ID received")
                return
            }

            // Read alarm title.
            val title =
                intent.getStringExtra(EXTRA_ALARM_TITLE)
                    ?.takeIf { it.isNotBlank() }
                    ?: intent.getStringExtra(LEGACY_EXTRA_ALARM_TITLE)
                        ?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_TITLE

            // Read alarm message.
            val message =
                intent.getStringExtra(EXTRA_ALARM_MESSAGE)
                    ?.takeIf { it.isNotBlank() }
                    ?: intent.getStringExtra(LEGACY_EXTRA_ALARM_MESSAGE)
                        ?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_MESSAGE

            Log.d(
                TAG,
                "Alarm received: ID=$alarmId, Title=$title"
            )

            // Delegate all notification work to one manager.
            val notificationManager =
                AlarmNotificationManager(context.applicationContext)

            val displayed =
                notificationManager.showAlarmNotification(
                    alarmId = alarmId,
                    title = title,
                    message = message
                )

            if (displayed) {

                Log.d(
                    TAG,
                    "Alarm notification successfully delivered: $alarmId"
                )

            } else {

                Log.w(
                    TAG,
                    "Alarm notification could not be displayed: $alarmId"
                )
            }

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Error while processing alarm broadcast",
                exception
            )
        }
    }

    // ---------------------------------------------------------
    // READ ALARM ID
    // ---------------------------------------------------------

    private fun readAlarmId(intent: Intent): Long {

        val longId = intent.getLongExtra(
            EXTRA_ALARM_ID,
            Long.MIN_VALUE
        )

        if (longId != Long.MIN_VALUE) {
            return longId
        }

        // Support broadcasts created by older app versions.
        return intent.getIntExtra(
            LEGACY_EXTRA_ALARM_ID,
            0
        ).toLong()
    }
}
