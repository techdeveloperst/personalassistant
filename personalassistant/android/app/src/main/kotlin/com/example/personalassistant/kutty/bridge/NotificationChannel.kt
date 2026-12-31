package com.example.personalassistant.kutty.bridge

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel as AndroidNotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.net.toUri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.personalassistant.MainActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Handles general and legacy one-off notification requests from Flutter.
 *
 * Scheduled reminders and alarms must continue to use their dedicated
 * ReminderChannel/ReminderNotificationManager and AlarmChannel/
 * AlarmNotificationManager implementations.
 */
class NotificationChannel(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/notifications"

        const val GENERAL_CHANNEL_ID = "kutty_general"
        const val REMINDER_CHANNEL_ID = "kutty_reminders"
        const val ALARM_CHANNEL_ID = "kutty_alarms"

        private const val GENERAL_CHANNEL_NAME = "Kutty Notifications"
        private const val REMINDER_CHANNEL_NAME = "Kutty Reminders (Legacy)"
        private const val ALARM_CHANNEL_NAME = "Kutty Alarms (Legacy)"

        private const val METHOD_CREATE_CHANNELS = "createNotificationChannels"
        private const val METHOD_SHOW_NOTIFICATION = "showNotification"
        private const val METHOD_SHOW_REMINDER = "showReminder"
        private const val METHOD_CANCEL_NOTIFICATION = "cancelNotification"
        private const val METHOD_CANCEL_ALL = "cancelAllNotifications"
        private const val METHOD_CHECK_PERMISSION = "checkNotificationPermission"
        private const val METHOD_IS_ENABLED = "areNotificationsEnabled"

        // A private tag ensures cancelAllNotifications() only cancels items
        // posted by this class, never alarms/reminders from their own managers.
        private const val NOTIFICATION_TAG = "kutty_general_bridge"
        private const val DEFAULT_NOTIFICATION_ID = 1001
        private const val DEFAULT_REMINDER_ID = 1002
        private const val PREFERENCES_NAME = "kutty_notification_channel"
        private const val PREF_NOTIFICATION_IDS = "posted_notification_ids"
    }

    private val notificationIdsLock = Any()
    private var methodChannel: MethodChannel? = null

    init {
        createNotificationChannels()
    }

    fun register(flutterEngine: FlutterEngine) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).also { it.setMethodCallHandler(this) }
    }

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        try {
            when (call.method) {
                METHOD_CREATE_CHANNELS -> {
                    createNotificationChannels()
                    result.success(true)
                }

                METHOD_SHOW_NOTIFICATION -> {
                    val id = readNotificationId(call)
                        ?: DEFAULT_NOTIFICATION_ID
                    val title = call.argument<String>("title")
                    val message = call.argument<String>("message")
                    val channelId = call.argument<String>("channelId")
                        ?: GENERAL_CHANNEL_ID

                    if (title.isNullOrBlank() || message.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Notification title and message are required.",
                            null
                        )
                        return
                    }

                    result.success(
                        showNotification(id, title, message, channelId)
                    )
                }

                // Kept for compatibility with existing Flutter callers.
                // New scheduled reminders must use ReminderChannel instead.
                METHOD_SHOW_REMINDER -> {
                    val id = readNotificationId(call)
                        ?: DEFAULT_REMINDER_ID
                    val title = call.argument<String>("title")
                        ?: "Kutty Reminder"
                    val message = call.argument<String>("message")

                    if (message.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Reminder message is required.",
                            null
                        )
                        return
                    }

                    result.success(
                        showNotification(
                            id,
                            title,
                            message,
                            REMINDER_CHANNEL_ID
                        )
                    )
                }

                METHOD_CANCEL_NOTIFICATION -> {
                    val id = readNotificationId(call)
                    if (id == null) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "A valid notification ID is required.",
                            null
                        )
                        return
                    }

                    cancelNotification(id)
                    result.success(true)
                }

                METHOD_CANCEL_ALL -> {
                    cancelAllNotifications()
                    result.success(true)
                }

                METHOD_CHECK_PERMISSION -> {
                    result.success(hasNotificationPermission())
                }

                METHOD_IS_ENABLED -> {
                    result.success(areNotificationsEnabled())
                }

                else -> result.notImplemented()
            }
        } catch (exception: SecurityException) {
            result.error(
                "NOTIFICATION_PERMISSION_DENIED",
                exception.message ?: "Notification permission denied.",
                null
            )
        } catch (exception: Exception) {
            result.error(
                "NOTIFICATION_ERROR",
                exception.message ?: "Unable to process notification.",
                null
            )
        }
    }

    /**
     * Read numeric IDs robustly from Flutter's StandardMessageCodec.
     * Rejects values outside Android's positive Int notification ID range.
     */
    private fun readNotificationId(call: MethodCall): Int? {
        val raw = call.argument<Number>("id") ?: return null
        val value = raw.toLong()
        if (value <= 0L || value > Int.MAX_VALUE) return null
        return value.toInt()
    }

    /**
     * Create notification channels. These reminder/alarm IDs are retained
     * only for compatibility with older one-off Flutter calls; scheduled
     * reminders and alarms use their dedicated native notification managers.
     */
    fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        try {
            val manager = context.getSystemService(
                Context.NOTIFICATION_SERVICE
            ) as? NotificationManager ?: return

            val channels = listOf(
                AndroidNotificationChannel(
                    GENERAL_CHANNEL_ID,
                    GENERAL_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "General notifications from Kutty"
                },
                AndroidNotificationChannel(
                    REMINDER_CHANNEL_ID,
                    REMINDER_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Legacy one-off reminder notifications"
                    enableVibration(true)
                },
                AndroidNotificationChannel(
                    ALARM_CHANNEL_ID,
                    ALARM_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Legacy one-off alarm notifications"
                    enableVibration(true)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
            )

            manager.createNotificationChannels(channels)
        } catch (_: SecurityException) {
            // Channel creation is best-effort. Posting checks permission.
        } catch (_: Exception) {
            // Do not crash app initialization for channel creation failures.
        }
    }

    @SuppressLint("MissingPermission")
    private fun showNotification(
        id: Int,
        title: String,
        message: String,
        requestedChannelId: String
    ): Boolean {
        if (!hasNotificationPermission()) return false

        val channelId = when (requestedChannelId) {
            GENERAL_CHANNEL_ID,
            REMINDER_CHANNEL_ID,
            ALARM_CHANNEL_ID -> requestedChannelId
            else -> GENERAL_CHANNEL_ID
        }

        return try {
            val launchIntent = Intent(
                context,
                MainActivity::class.java
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP
                // Distinct PendingIntent identity for each notification.
                data = "kutty://notification/$id".toUri()
            }

            val pendingIntent = PendingIntent.getActivity(
                context,
                id,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or
                        PendingIntent.FLAG_IMMUTABLE
            )

            val notification = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(title)
                .setContentText(message)
                .setStyle(NotificationCompat.BigTextStyle().bigText(message))
                .setPriority(
                    if (channelId == GENERAL_CHANNEL_ID) {
                        NotificationCompat.PRIORITY_DEFAULT
                    } else {
                        NotificationCompat.PRIORITY_HIGH
                    }
                )
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            if (!hasNotificationPermission()) return false

            NotificationManagerCompat.from(context).notify(
                NOTIFICATION_TAG,
                id,
                notification
            )
            rememberNotificationId(id)
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun cancelNotification(id: Int) {
        try {
            NotificationManagerCompat.from(context).cancel(
                NOTIFICATION_TAG,
                id
            )
            forgetNotificationId(id)
        } catch (_: SecurityException) {
            // Cancellation is best-effort.
        } catch (_: Exception) {
            // Ignore notification manager failures during cancellation.
        }
    }

    /**
     * Cancels only notifications posted by this NotificationChannel instance.
     * It does not cancel notifications posted by alarm/reminder managers.
     */
    private fun cancelAllNotifications() {
        try {
            val ids = synchronized(notificationIdsLock) {
                readNotificationIds().mapNotNull { it.toIntOrNull() }
            }

            ids.forEach { id ->
                NotificationManagerCompat.from(context).cancel(
                    NOTIFICATION_TAG,
                    id
                )
            }

            synchronized(notificationIdsLock) {
                context.getSharedPreferences(
                    PREFERENCES_NAME,
                    Context.MODE_PRIVATE
                ).edit().remove(PREF_NOTIFICATION_IDS).apply()
            }
        } catch (_: SecurityException) {
            // Cancellation is best-effort.
        } catch (_: Exception) {
            // Ignore notification manager failures during cancellation.
        }
    }

    private fun rememberNotificationId(id: Int) {
        synchronized(notificationIdsLock) {
            val ids = readNotificationIds().toMutableSet()
            ids.add(id.toString())
            context.getSharedPreferences(
                PREFERENCES_NAME,
                Context.MODE_PRIVATE
            ).edit().putStringSet(PREF_NOTIFICATION_IDS, ids).apply()
        }
    }

    private fun forgetNotificationId(id: Int) {
        synchronized(notificationIdsLock) {
            val ids = readNotificationIds().toMutableSet()
            ids.remove(id.toString())
            context.getSharedPreferences(
                PREFERENCES_NAME,
                Context.MODE_PRIVATE
            ).edit().putStringSet(PREF_NOTIFICATION_IDS, ids).apply()
        }
    }

    private fun readNotificationIds(): Set<String> {
        return context.getSharedPreferences(
            PREFERENCES_NAME,
            Context.MODE_PRIVATE
        ).getStringSet(PREF_NOTIFICATION_IDS, emptySet())?.toSet()
            ?: emptySet()
    }

    fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val permissionGranted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED

            if (!permissionGranted) return false
        }

        return areNotificationsEnabled()
    }

    fun areNotificationsEnabled(): Boolean {
        return try {
            NotificationManagerCompat.from(context).areNotificationsEnabled()
        } catch (_: Exception) {
            false
        }
    }

    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }
}
