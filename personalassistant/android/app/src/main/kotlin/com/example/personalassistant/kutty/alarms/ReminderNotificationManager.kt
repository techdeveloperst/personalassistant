
package com.example.personalassistant.kutty.alarms

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat

class ReminderNotificationManager(context: Context) {

    companion object {
        private const val TAG = "KuttyReminderNotification"

        const val REMINDER_CHANNEL_ID = "kutty_reminder_channel"
        const val REMINDER_CHANNEL_NAME = "Kutty Reminders"

        const val EXTRA_REMINDER_ID = "kutty_reminder_id"
        const val EXTRA_OPEN_REMINDER = "open_reminder_screen"

        private const val NOTIFICATION_TAG_PREFIX = "kutty_reminder_"
        private const val DEFAULT_TITLE = "Kutty Reminder"
        private const val DEFAULT_MESSAGE = "Your reminder is due"
    }

    private val appContext = context.applicationContext

    private val notificationManager =
        appContext.getSystemService(
            Context.NOTIFICATION_SERVICE
        ) as NotificationManager

    fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true
        }

        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun areNotificationsEnabled(): Boolean {
        return notificationManager.areNotificationsEnabled()
    }

    fun createNotificationChannel(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }

        return try {
            val soundUri = RingtoneManager.getDefaultUri(
                RingtoneManager.TYPE_NOTIFICATION
            )

            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val channel = NotificationChannel(
                REMINDER_CHANNEL_ID,
                REMINDER_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Notifications for reminders scheduled by Kutty."
                enableVibration(true)
                vibrationPattern = longArrayOf(0L, 250L, 150L, 250L)
                setSound(soundUri, audioAttributes)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }

            notificationManager.createNotificationChannel(channel)
            true
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to create reminder notification channel", exception)
            false
        }
    }

    fun showReminderNotification(
        reminderId: Long,
        title: String,
        message: String = DEFAULT_MESSAGE
    ): Boolean {

        if (reminderId <= 0L) {
            Log.e(TAG, "Invalid reminder ID: $reminderId")
            return false
        }

        if (!hasNotificationPermission()) {
            Log.w(TAG, "Notification permission not granted")
            return false
        }

        if (!areNotificationsEnabled()) {
            Log.w(TAG, "Notifications are disabled")
            return false
        }

        return try {
            if (!createNotificationChannel()) {
                return false
            }

            if (!isReminderChannelEnabled()) {
                Log.w(TAG, "Reminder notification channel is disabled")
                return false
            }

            val contentIntent = createContentPendingIntent(reminderId)

            val notification = buildNotification(
                title = title,
                message = message,
                contentIntent = contentIntent
            )

            notificationManager.notify(
                getNotificationTag(reminderId),
                getNotificationId(reminderId),
                notification
            )

            Log.d(TAG, "Reminder notification displayed: $reminderId")
            true
        } catch (exception: SecurityException) {
            Log.e(TAG, "Notification permission denied", exception)
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to show reminder notification", exception)
            false
        }
    }

    fun updateReminderNotification(
        reminderId: Long,
        title: String,
        message: String
    ): Boolean {
        return showReminderNotification(
            reminderId = reminderId,
            title = title,
            message = message
        )
    }

    fun cancelReminderNotification(reminderId: Long): Boolean {
        if (reminderId <= 0L) return false

        return try {
            notificationManager.cancel(
                getNotificationTag(reminderId),
                getNotificationId(reminderId)
            )

            Log.d(TAG, "Reminder notification cancelled: $reminderId")
            true
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel reminder notification", exception)
            false
        }
    }

    fun cancelAllReminderNotifications(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                Log.w(TAG, "Selective reminder notification cancellation requires Android M or later")
                return false
            }

            notificationManager.activeNotifications
                .filter { it.tag?.startsWith(NOTIFICATION_TAG_PREFIX) == true }
                .forEach {
                    notificationManager.cancel(it.tag, it.id)
                }

            true
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel reminder notifications", exception)
            false
        }
    }

    fun isReminderChannelEnabled(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return areNotificationsEnabled()
        }

        val channel = notificationManager.getNotificationChannel(
            REMINDER_CHANNEL_ID
        ) ?: return false

        return channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun getNotificationStatus(): Map<String, Any?> {
        return mapOf(
            "notificationPermissionGranted" to hasNotificationPermission(),
            "notificationsEnabled" to areNotificationsEnabled(),
            "reminderChannelEnabled" to isReminderChannelEnabled(),
            "channelId" to REMINDER_CHANNEL_ID
        )
    }

    private fun buildNotification(
        title: String,
        message: String,
        contentIntent: PendingIntent
    ): Notification {

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appContext, REMINDER_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(appContext)
        }

        return builder
            .setSmallIcon(getNotificationIcon())
            .setContentTitle(title.ifBlank { DEFAULT_TITLE })
            .setContentText(message.ifBlank { DEFAULT_MESSAGE })
            .setStyle(
                Notification.BigTextStyle()
                    .bigText(message.ifBlank { DEFAULT_MESSAGE })
            )
            .setContentIntent(contentIntent)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setPriority(Notification.PRIORITY_DEFAULT)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setOngoing(false)
            .setOnlyAlertOnce(false)
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .setDefaults(
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE
                } else {
                    0
                }
            )
            .build()
    }

    private fun createContentPendingIntent(reminderId: Long): PendingIntent {
        val launchIntent =
            appContext.packageManager.getLaunchIntentForPackage(
                appContext.packageName
            ) ?: Intent(appContext, ReminderReceiver::class.java)

        launchIntent.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP

            putExtra(EXTRA_REMINDER_ID, reminderId)
            putExtra(EXTRA_OPEN_REMINDER, true)
        }

        // Use a unique data URI so each reminder has its own PendingIntent.
        launchIntent.data = android.net.Uri.parse(
            "kutty://open-reminder/$reminderId"
        )

        var flags = PendingIntent.FLAG_UPDATE_CURRENT

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }

        return PendingIntent.getActivity(
            appContext,
            pendingIntentRequestCode(reminderId),
            launchIntent,
            flags
        )
    }

    private fun getNotificationIcon(): Int {
        val applicationIcon = appContext.applicationInfo.icon

        return if (applicationIcon != 0) {
            applicationIcon
        } else {
            android.R.drawable.ic_dialog_info
        }
    }

    private fun getNotificationId(reminderId: Long): Int {
        return reminderId.hashCode() and Int.MAX_VALUE
    }

    private fun getNotificationTag(reminderId: Long): String {
        return "$NOTIFICATION_TAG_PREFIX$reminderId"
    }

    private fun pendingIntentRequestCode(reminderId: Long): Int {
        return (reminderId xor (reminderId ushr 32)).toInt() and Int.MAX_VALUE
    }
}
