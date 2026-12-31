
package com.example.personalassistant.kutty.alarms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class ReminderReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "KuttyReminderReceiver"
    }

    override fun onReceive(context: Context, intent: Intent?) {

        if (intent == null) {
            Log.w(TAG, "Received empty reminder intent")
            return
        }

        if (intent.action != ReminderScheduler.ACTION_REMINDER) {
            Log.w(TAG, "Ignoring unsupported action: ${intent.action}")
            return
        }

        val reminderId = intent.getLongExtra(
            ReminderScheduler.EXTRA_REMINDER_ID,
            -1L
        )

        if (reminderId <= 0L) {
            Log.e(TAG, "Invalid reminder ID received")
            return
        }

        val title = intent.getStringExtra(
            ReminderScheduler.EXTRA_REMINDER_TITLE
        )?.takeIf { it.isNotBlank() } ?: "Kutty Reminder"

        val message = intent.getStringExtra(
            ReminderScheduler.EXTRA_REMINDER_MESSAGE
        )?.takeIf { it.isNotBlank() } ?: "Your reminder is due"

        Log.d(TAG, "Reminder received: $reminderId")

        try {
            val reminderNotificationManager =
                ReminderNotificationManager(context.applicationContext)

            val displayed =
                reminderNotificationManager.showReminderNotification(
                    reminderId = reminderId,
                    title = title,
                    message = message
                )

            if (!displayed) {
                Log.w(
                    TAG,
                    "Reminder notification could not be displayed: $reminderId"
                )
            }
        } catch (exception: Exception) {
            Log.e(TAG, "Error processing reminder: $reminderId", exception)
        }
    }
}
