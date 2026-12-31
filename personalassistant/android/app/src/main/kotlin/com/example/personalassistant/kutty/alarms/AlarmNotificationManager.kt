
package com.example.personalassistant.kutty.alarms

import android.Manifest
import android.annotation.SuppressLint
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
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.content.ContextCompat

class AlarmNotificationManager(context: Context) {

    companion object {
        private const val TAG = "KuttyAlarmNotification"

        const val ALARM_CHANNEL_ID = "kutty_alarm_channel"
        const val ALARM_CHANNEL_NAME = "Kutty Alarms"

        const val EXTRA_ALARM_ID = "kutty_alarm_id"

        private const val NOTIFICATION_ID_PREFIX = 100000
        private const val NOTIFICATION_TAG_PREFIX = "kutty_alarm_"

        private const val DEFAULT_TITLE = "Kutty Alarm"
        private const val DEFAULT_MESSAGE = "Your alarm is ringing"

        private const val CHANNEL_DESCRIPTION =
            "Notifications for alarms scheduled by Kutty."
    }

    private val appContext = context.applicationContext

    private val notificationManager =
        appContext.getSystemService(
            Context.NOTIFICATION_SERVICE
        ) as NotificationManager

    // ---------------------------------------------------------
    // NOTIFICATION PERMISSION
    // ---------------------------------------------------------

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

    // ---------------------------------------------------------
    // CREATE NOTIFICATION CHANNEL
    // ---------------------------------------------------------

    fun createNotificationChannel(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }

        return try {

            val alarmSound =
                RingtoneManager.getDefaultUri(
                    RingtoneManager.TYPE_ALARM
                )

            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(
                    AudioAttributes.CONTENT_TYPE_SONIFICATION
                )
                .build()

            val channel = NotificationChannel(
                ALARM_CHANNEL_ID,
                ALARM_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {

                description = CHANNEL_DESCRIPTION

                enableVibration(true)

                vibrationPattern = longArrayOf(
                    0L,
                    500L,
                    300L,
                    500L,
                    300L,
                    700L
                )

                setSound(
                    alarmSound,
                    audioAttributes
                )

                lockscreenVisibility =
                    Notification.VISIBILITY_PRIVATE
            }

            notificationManager.createNotificationChannel(channel)

            Log.d(TAG, "Alarm notification channel created")

            true

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Unable to create alarm notification channel",
                exception
            )

            false
        }
    }

    // ---------------------------------------------------------
    // SHOW ALARM NOTIFICATION
    // ---------------------------------------------------------

    fun showAlarmNotification(
        alarmId: Long,
        title: String,
        message: String = DEFAULT_MESSAGE
    ): Boolean {

        if (alarmId <= 0L) {
            Log.e(TAG, "Invalid alarm ID: $alarmId")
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
                Log.e(TAG, "Alarm notification channel unavailable")
                return false
            }

            if (!isAlarmChannelEnabled()) {
                Log.w(TAG, "Alarm notification channel is disabled")
                return false
            }

            val notificationId = getNotificationId(alarmId)

            val contentIntent =
                createContentPendingIntent(alarmId)

            val notification = buildNotification(
                title = title,
                message = message,
                contentIntent = contentIntent
            )

            notificationManager.notify(
                getNotificationTag(alarmId),
                notificationId,
                notification
            )

            Log.d(
                TAG,
                "Alarm notification displayed. Alarm ID=$alarmId, Notification ID=$notificationId"
            )

            true

        } catch (exception: SecurityException) {

            Log.e(
                TAG,
                "Notification permission denied",
                exception
            )

            false

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Unable to show alarm notification",
                exception
            )

            false
        }
    }

    // ---------------------------------------------------------
    // BUILD NOTIFICATION
    // ---------------------------------------------------------

    private fun buildNotification(
        title: String,
        message: String,
        contentIntent: PendingIntent
    ): Notification {

        val icon = getNotificationIcon()

        val builder =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {

                Notification.Builder(
                    appContext,
                    ALARM_CHANNEL_ID
                )

            } else {

                @Suppress("DEPRECATION")
                Notification.Builder(appContext)
            }

        builder
            .setSmallIcon(icon)
            .setContentTitle(
                title.ifBlank { DEFAULT_TITLE }
            )
            .setContentText(
                message.ifBlank { DEFAULT_MESSAGE }
            )
            .setStyle(
                Notification.BigTextStyle()
                    .bigText(
                        message.ifBlank { DEFAULT_MESSAGE }
                    )
            )
            .setContentIntent(contentIntent)
            .setCategory(Notification.CATEGORY_ALARM)
            .setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(false)
            .setOngoing(true)
            .setOnlyAlertOnce(false)
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .setDefaults(
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    Notification.DEFAULT_SOUND or
                            Notification.DEFAULT_VIBRATE
                } else {
                    0
                }
            )

        return builder.build()
    }

    // ---------------------------------------------------------
    // CONTENT PENDING INTENT
    // ---------------------------------------------------------

    private fun createContentPendingIntent(
        alarmId: Long
    ): PendingIntent {

        val launchIntent =
            appContext.packageManager
                .getLaunchIntentForPackage(
                    appContext.packageName
                )
                ?: throw IllegalStateException(
                    "Kutty launcher activity not found"
                )

        launchIntent.apply {

            flags =
                Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP

            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra("open_alarm_screen", true)
        }

        var pendingFlags =
            PendingIntent.FLAG_UPDATE_CURRENT

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            pendingFlags =
                pendingFlags or PendingIntent.FLAG_IMMUTABLE
        }

        return PendingIntent.getActivity(
            appContext,
            getNotificationId(alarmId),
            launchIntent,
            pendingFlags
        )
    }

    // ---------------------------------------------------------
    // NOTIFICATION ICON
    // ---------------------------------------------------------

    private fun getNotificationIcon(): Int {

        val applicationIcon =
            appContext.applicationInfo.icon

        return if (applicationIcon != 0) {
            applicationIcon
        } else {
            android.R.drawable.ic_lock_idle_alarm
        }
    }

    // ---------------------------------------------------------
    // CANCEL SINGLE ALARM NOTIFICATION
    // ---------------------------------------------------------

    fun cancelAlarmNotification(
        alarmId: Long
    ): Boolean {

        if (alarmId <= 0L) return false

        return try {

            notificationManager.cancel(
                getNotificationTag(alarmId),
                getNotificationId(alarmId)
            )

            Log.d(
                TAG,
                "Alarm notification cancelled: $alarmId"
            )

            true

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Unable to cancel alarm notification",
                exception
            )

            false
        }
    }

    // ---------------------------------------------------------
    // CANCEL ALL ALARM NOTIFICATIONS
    // ---------------------------------------------------------

    fun cancelAllAlarmNotifications(): Boolean {

        return try {

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                Log.w(
                    TAG,
                    "Cannot selectively cancel alarm notifications on this Android version"
                )
                return false
            }

            val activeNotifications =
                notificationManager.activeNotifications

            activeNotifications
                .filter { notification ->
                    notification.tag?.startsWith(
                        NOTIFICATION_TAG_PREFIX
                    ) == true
                }
                .forEach { notification ->

                    notificationManager.cancel(
                        notification.tag,
                        notification.id
                    )
                }

            Log.d(TAG, "All active Kutty alarm notifications cancelled")

            true

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Unable to cancel alarm notifications",
                exception
            )

            false
        }
    }

    // ---------------------------------------------------------
    // UPDATE ALARM NOTIFICATION
    // ---------------------------------------------------------

    fun updateAlarmNotification(
        alarmId: Long,
        title: String,
        message: String
    ): Boolean {

        return showAlarmNotification(
            alarmId = alarmId,
            title = title,
            message = message
        )
    }

    // ---------------------------------------------------------
    // CHECK NOTIFICATION CHANNEL
    // ---------------------------------------------------------

    fun isAlarmChannelEnabled(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return areNotificationsEnabled()
        }

        val channel =
            notificationManager.getNotificationChannel(
                ALARM_CHANNEL_ID
            ) ?: return false

        return channel.importance !=
                NotificationManager.IMPORTANCE_NONE
    }

    // ---------------------------------------------------------
    // NOTIFICATION STATUS
    // ---------------------------------------------------------

    fun getNotificationStatus(): Map<String, Any?> {

        return mapOf(

            "notificationPermissionGranted" to
                    hasNotificationPermission(),

            "notificationsEnabled" to
                    areNotificationsEnabled(),

            "alarmChannelEnabled" to
                    isAlarmChannelEnabled(),

            "channelId" to
                    ALARM_CHANNEL_ID
        )
    }

    // ---------------------------------------------------------
    // NOTIFICATION ID
    // ---------------------------------------------------------

    private fun getNotificationId(
        alarmId: Long
    ): Int {

        val availableRange =
            Int.MAX_VALUE.toLong() -
                    NOTIFICATION_ID_PREFIX

        // Preserve unique IDs for normal positive database IDs.
        if (alarmId <= availableRange) {
            return NOTIFICATION_ID_PREFIX +
                    alarmId.toInt()
        }

        // Fallback for unusually large Long IDs.
        return NOTIFICATION_ID_PREFIX +
                Math.floorMod(
                    alarmId,
                    availableRange
                ).toInt()
    }

    // ---------------------------------------------------------
    // NOTIFICATION TAG
    // ---------------------------------------------------------

    private fun getNotificationTag(
        alarmId: Long
    ): String {

        return "$NOTIFICATION_TAG_PREFIX$alarmId"
    }

    // ---------------------------------------------------------
    // VIBRATION HELPER
    // ---------------------------------------------------------

    /**
     * Optional vibration helper.
     *
     * Use this only when additional vibration is
     * intentionally required outside the notification channel.
     */

    @SuppressLint("MissingPermission")
    fun vibrate() {

        try {

            val vibrator: Vibrator? =

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {

                    val manager =
                        appContext.getSystemService(
                            Context.VIBRATOR_MANAGER_SERVICE
                        ) as? VibratorManager

                    manager?.defaultVibrator

                } else {

                    @Suppress("DEPRECATION")
                    appContext.getSystemService(
                        Context.VIBRATOR_SERVICE
                    ) as? Vibrator
                }

            if (vibrator?.hasVibrator() == true) {

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {

                    vibrator.vibrate(
                        VibrationEffect.createWaveform(
                            longArrayOf(
                                0L,
                                500L,
                                300L,
                                500L
                            ),
                            -1
                        )
                    )

                } else {

                    @Suppress("DEPRECATION")
                    vibrator.vibrate(
                        longArrayOf(
                            0L,
                            500L,
                            300L,
                            500L
                        ),
                        -1
                    )
                }
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Vibration failed", exception)
        }
    }
}
