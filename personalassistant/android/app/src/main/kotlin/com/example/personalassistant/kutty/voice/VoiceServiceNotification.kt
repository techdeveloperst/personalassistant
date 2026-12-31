package com.example.personalassistant.kutty.voice

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.personalassistant.MainActivity

/**
 * Builds and updates the persistent notification used by Kutty's foreground
 * voice service.
 *
 * The foreground service remains responsible for starting/stopping itself and
 * owning the microphone. This class only owns notification presentation/state.
 */
class VoiceServiceNotification(context: Context) {

    companion object {
        private const val TAG = "KuttyVoiceNotification"

        const val CHANNEL_ID = "kutty_voice_service_channel"
        const val CHANNEL_NAME = "Kutty Voice Assistant"
        const val CHANNEL_DESCRIPTION =
            "Shows the current status of Kutty voice assistant"

        const val NOTIFICATION_ID = 7001

        const val ACTION_STOP_VOICE =
            "com.example.personalassistant.kutty.voice.STOP_VOICE"

        const val ACTION_OPEN_ASSISTANT =
            "com.example.personalassistant.kutty.voice.OPEN_ASSISTANT"

        const val EXTRA_VOICE_STATE = "voice_state"

        const val STATE_STANDBY = "standby"
        const val STATE_LISTENING = "listening"
        const val STATE_PROCESSING = "processing"
        const val STATE_SPEAKING = "speaking"
        const val STATE_PAUSED = "paused"
        const val STATE_ERROR = "error"

        private const val REQUEST_OPEN_ASSISTANT = 7002
        private const val REQUEST_STOP_VOICE = 7003
    }

    private val appContext = context.applicationContext

    private val notificationManager: NotificationManager =
        appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    @Volatile
    private var currentState: String = STATE_STANDBY

    @Volatile
    private var currentMessage: String = getStateMessage(STATE_STANDBY)

    init {
        createNotificationChannel()
    }

    // -------------------------------------------------------------------------
    // PERMISSION AND CHANNEL
    // -------------------------------------------------------------------------

    fun hasNotificationPermission(): Boolean {
        return try {
            val appNotificationsEnabled =
                NotificationManagerCompat.from(appContext).areNotificationsEnabled()

            if (!appNotificationsEnabled) {
                false
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ContextCompat.checkSelfPermission(
                    appContext,
                    Manifest.permission.POST_NOTIFICATIONS
                ) == PackageManager.PERMISSION_GRANTED
            } else {
                true
            }
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to check notification permission", exception)
            false
        }
    }

    private fun canPostNotification(): Boolean = hasNotificationPermission()

    fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        try {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = CHANNEL_DESCRIPTION
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }

            notificationManager.createNotificationChannel(channel)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to create voice notification channel", exception)
        }
    }

    fun isChannelEnabled(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return canPostNotification()
        }

        return try {
            val channel = notificationManager.getNotificationChannel(CHANNEL_ID)
            channel != null &&
                    channel.importance != NotificationManager.IMPORTANCE_NONE
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to read voice notification channel status", exception)
            false
        }
    }

    // -------------------------------------------------------------------------
    // PENDING INTENTS
    // -------------------------------------------------------------------------

    private fun createOpenAssistantIntent(): PendingIntent {
        val intent = Intent(appContext, MainActivity::class.java).apply {
            action = ACTION_OPEN_ASSISTANT
            putExtra(EXTRA_VOICE_STATE, currentState)
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        return PendingIntent.getActivity(
            appContext,
            REQUEST_OPEN_ASSISTANT,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun createStopIntent(): PendingIntent {
        val intent = Intent(
            appContext,
            VoiceForegroundService::class.java
        ).apply {
            action = VoiceForegroundService.ACTION_STOP_VOICE_SERVICE
        }

        return PendingIntent.getService(
            appContext,
            REQUEST_STOP_VOICE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    // -------------------------------------------------------------------------
    // STATE PRESENTATION
    // -------------------------------------------------------------------------

    private fun normalizeState(state: String): String {
        return when (state.lowercase()) {
            STATE_STANDBY,
            STATE_LISTENING,
            STATE_PROCESSING,
            STATE_SPEAKING,
            STATE_PAUSED,
            STATE_ERROR -> state.lowercase()
            else -> STATE_STANDBY
        }
    }

    private fun getStateTitle(state: String): String {
        return when (state) {
            STATE_STANDBY -> "Kutty is active"
            STATE_LISTENING -> "Kutty is listening"
            STATE_PROCESSING -> "Kutty is processing"
            STATE_SPEAKING -> "Kutty is speaking"
            STATE_PAUSED -> "Kutty is paused"
            STATE_ERROR -> "Kutty needs attention"
            else -> "Kutty Voice Assistant"
        }
    }

    private fun getStateMessage(state: String): String {
        return when (state) {
            STATE_STANDBY -> "Voice assistant is ready."
            STATE_LISTENING -> "Listening for your voice command."
            STATE_PROCESSING -> "Processing your command."
            STATE_SPEAKING -> "Speaking a response."
            STATE_PAUSED -> "Voice assistant is paused."
            STATE_ERROR -> "Voice assistant encountered an error."
            else -> "Voice assistant is ready."
        }
    }

    private fun getStateIcon(state: String): Int {
        return when (state) {
            STATE_LISTENING -> android.R.drawable.ic_btn_speak_now
            STATE_PROCESSING -> android.R.drawable.ic_popup_sync
            STATE_SPEAKING -> android.R.drawable.ic_lock_silent_mode_off
            STATE_PAUSED -> android.R.drawable.ic_media_pause
            STATE_ERROR -> android.R.drawable.ic_dialog_alert
            else -> android.R.drawable.ic_btn_speak_now
        }
    }

    @Synchronized
    private fun updateStateLocally(state: String, message: String?) {
        currentState = normalizeState(state)
        currentMessage = message
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: getStateMessage(currentState)
    }

    // -------------------------------------------------------------------------
    // BUILD NOTIFICATION
    // -------------------------------------------------------------------------

    private fun buildNotification(
        state: String,
        message: String,
        customTitle: String? = null
    ): Notification {
        val normalizedState = normalizeState(state)
        val title = customTitle?.takeIf { it.isNotBlank() }
            ?: getStateTitle(normalizedState)
        val content = message.ifBlank { getStateMessage(normalizedState) }

        return NotificationCompat.Builder(appContext, CHANNEL_ID)
            .setSmallIcon(getStateIcon(normalizedState))
            .setContentTitle(title)
            .setContentText(content)
            .setStyle(NotificationCompat.BigTextStyle().bigText(content))
            .setContentIntent(createOpenAssistantIntent())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setAutoCancel(false)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Stop",
                createStopIntent()
            )
            .build()
    }

    /**
     * Always returns a notification suitable for Service.startForeground().
     *
     * Do not gate this method on POST_NOTIFICATIONS. A foreground service must
     * supply its notification even when Android hides it from the notification
     * drawer because the user denied notification permission.
     */
    fun buildForegroundNotification(): Notification {
        return buildNotification(
            state = currentState,
            message = currentMessage
        )
    }

    // -------------------------------------------------------------------------
    // POST / UPDATE NOTIFICATION
    // -------------------------------------------------------------------------

    @SuppressLint("MissingPermission")
    fun showNotification(
        state: String = STATE_STANDBY,
        message: String? = null
    ): Boolean {
        updateStateLocally(state, message)

        if (!canPostNotification()) {
            Log.d(TAG, "Notification not posted: permission or app notifications disabled")
            return false
        }

        return try {
            notificationManager.notify(
                NOTIFICATION_ID,
                buildForegroundNotification()
            )
            true
        } catch (exception: SecurityException) {
            Log.w(TAG, "Notification posting was denied by Android", exception)
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to show voice notification", exception)
            false
        }
    }

    fun updateNotification(
        state: String,
        message: String? = null
    ): Boolean = showNotification(state, message)

    // -------------------------------------------------------------------------
    // CONVENIENCE STATE METHODS
    // -------------------------------------------------------------------------

    fun showListening(): Boolean = updateNotification(STATE_LISTENING)

    fun showProcessing(): Boolean = updateNotification(STATE_PROCESSING)

    fun showSpeaking(): Boolean = updateNotification(STATE_SPEAKING)

    fun showStandby(): Boolean = updateNotification(STATE_STANDBY)

    fun showPaused(): Boolean = updateNotification(STATE_PAUSED)

    fun showError(message: String): Boolean =
        updateNotification(STATE_ERROR, message)

    // -------------------------------------------------------------------------
    // CUSTOM STATUS
    // -------------------------------------------------------------------------

    @SuppressLint("MissingPermission")
    fun showCustomStatus(
        title: String,
        message: String
    ): Boolean {
        if (title.isBlank()) {
            Log.w(TAG, "Custom notification title cannot be blank")
            return false
        }

        // Keep the public status snapshot consistent with the visible text.
        updateStateLocally(currentState, message)

        if (!canPostNotification()) {
            Log.d(TAG, "Custom notification not posted: notifications are disabled")
            return false
        }

        return try {
            notificationManager.notify(
                NOTIFICATION_ID,
                buildNotification(
                    state = currentState,
                    message = currentMessage,
                    customTitle = title
                )
            )
            true
        } catch (exception: SecurityException) {
            Log.w(TAG, "Custom notification posting was denied", exception)
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to show custom status notification", exception)
            false
        }
    }

    // -------------------------------------------------------------------------
    // STATUS
    // -------------------------------------------------------------------------

    fun getNotificationStatus(): Map<String, Any?> {
        val permissionGranted = hasNotificationPermission()
        val notificationsEnabled = try {
            NotificationManagerCompat.from(appContext).areNotificationsEnabled()
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to read app notification status", exception)
            false
        }

        return mapOf(
            "notificationPermissionGranted" to permissionGranted,
            "notificationsEnabled" to notificationsEnabled,
            "channelEnabled" to isChannelEnabled(),
            "channelId" to CHANNEL_ID,
            "notificationId" to NOTIFICATION_ID,
            "currentState" to currentState,
            "currentMessage" to currentMessage
        )
    }

    // -------------------------------------------------------------------------
    // CANCEL / RELEASE
    // -------------------------------------------------------------------------

    fun cancelNotification() {
        try {
            notificationManager.cancel(NOTIFICATION_ID)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel voice notification", exception)
        }
    }

    fun release() {
        // This class holds no recorder, service, thread, or other resource.
        // Do not cancel the foreground notification here: the service controls
        // when its foreground notification is removed.
    }
}
