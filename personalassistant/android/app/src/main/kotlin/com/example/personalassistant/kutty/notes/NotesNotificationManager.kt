package com.example.personalassistant.kutty.notifications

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

class NotesNotificationManager(context: Context) {

    companion object {
        private const val TAG = "KuttyNotesNotification"

        const val CHANNEL_ID = "kutty_notes_channel"
        const val CHANNEL_NAME = "Notes and Reminders"
        const val CHANNEL_DESCRIPTION =
            "Notifications for saved notes and note reminders"

        const val ACTION_OPEN_NOTE =
            "com.example.personalassistant.OPEN_NOTE"

        const val EXTRA_NOTE_ID = "note_id"
        const val EXTRA_NOTE_TITLE = "note_title"
        const val EXTRA_NOTE_CONTENT = "note_content"

        private const val NOTIFICATION_ID_BASE = 50000
    }

    private val appContext = context.applicationContext

    private val notificationManager: NotificationManager? =
        appContext.getSystemService(
            Context.NOTIFICATION_SERVICE
        ) as? NotificationManager

    init {
        createNotificationChannel()
    }

    // ---------------------------------------------------------
    // NOTIFICATION PERMISSION
    // ---------------------------------------------------------

    fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val permissionGranted = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED

            if (!permissionGranted) {
                return false
            }
        }

        return areNotificationsEnabled()
    }

    fun areNotificationsEnabled(): Boolean {
        return try {
            NotificationManagerCompat
                .from(appContext)
                .areNotificationsEnabled()
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------
    // CREATE NOTIFICATION CHANNEL
    // ---------------------------------------------------------

    fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }

        try {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = CHANNEL_DESCRIPTION
                enableVibration(true)
                setShowBadge(true)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }

            notificationManager?.createNotificationChannel(channel)
        } catch (exception: SecurityException) {
            Log.w(TAG, "Unable to create notes notification channel", exception)
        } catch (exception: Exception) {
            Log.e(TAG, "Notification channel creation failed", exception)
        }
    }

    // ---------------------------------------------------------
    // OPEN NOTES SCREEN INTENT
    // ---------------------------------------------------------

    private fun createNotePendingIntent(
        noteId: Long,
        title: String,
        content: String
    ): PendingIntent {
        val intent = Intent(
            appContext,
            MainActivity::class.java
        ).apply {
            action = ACTION_OPEN_NOTE
            putExtra(EXTRA_NOTE_ID, noteId)
            putExtra(EXTRA_NOTE_TITLE, title)
            putExtra(EXTRA_NOTE_CONTENT, content)
            flags =
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        return PendingIntent.getActivity(
            appContext,
            getNotificationId(noteId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or
                    PendingIntent.FLAG_IMMUTABLE
        )
    }

    // ---------------------------------------------------------
    // BUILD NOTE NOTIFICATION
    // ---------------------------------------------------------

    private fun buildNoteNotification(
        noteId: Long,
        title: String,
        content: String,
        isReminder: Boolean
    ): Notification {
        val notificationTitle = if (isReminder) {
            "Note Reminder: $title"
        } else {
            title
        }

        val notificationContent = content.ifBlank {
            "You have a saved note."
        }

        val pendingIntent = createNotePendingIntent(
            noteId = noteId,
            title = title,
            content = content
        )

        return NotificationCompat.Builder(
            appContext,
            CHANNEL_ID
        )
            .setSmallIcon(android.R.drawable.ic_menu_edit)
            .setContentTitle(notificationTitle)
            .setContentText(notificationContent)
            .setStyle(
                NotificationCompat.BigTextStyle()
                    .bigText(notificationContent)
            )
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .build()
    }

    // ---------------------------------------------------------
    // SHOW NOTE NOTIFICATION
    // ---------------------------------------------------------

    fun showNoteNotification(
        noteId: Long,
        title: String,
        content: String
    ): Boolean {
        return showNotification(
            noteId = noteId,
            title = title,
            content = content,
            isReminder = false
        )
    }

    // ---------------------------------------------------------
    // SHOW NOTE REMINDER
    // ---------------------------------------------------------

    fun showNoteReminder(
        noteId: Long,
        title: String,
        content: String
    ): Boolean {
        return showNotification(
            noteId = noteId,
            title = title,
            content = content,
            isReminder = true
        )
    }

    // ---------------------------------------------------------
    // INTERNAL NOTIFICATION DISPLAY
    // ---------------------------------------------------------

    /**
     * Permission is checked before and immediately before notify().
     * The narrow lint suppression is limited to this guarded method.
     */
    @SuppressLint("MissingPermission")
    private fun showNotification(
        noteId: Long,
        title: String,
        content: String,
        isReminder: Boolean
    ): Boolean {
        if (noteId <= 0L) {
            Log.w(TAG, "Invalid note ID")
            return false
        }

        if (title.isBlank()) {
            Log.w(TAG, "Note title cannot be empty")
            return false
        }

        if (!hasNotificationPermission()) {
            Log.w(TAG, "Notification permission is unavailable")
            return false
        }

        return try {
            val notification = buildNoteNotification(
                noteId = noteId,
                title = title,
                content = content,
                isReminder = isReminder
            )

            // Recheck in case permission or app notification settings changed.
            if (!hasNotificationPermission()) {
                Log.w(TAG, "Notification permission was revoked before posting")
                return false
            }

            NotificationManagerCompat
                .from(appContext)
                .notify(
                    getNotificationId(noteId),
                    notification
                )

            true
        } catch (exception: SecurityException) {
            Log.e(TAG, "Notification permission denied", exception)
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to show note notification", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // UPDATE NOTE NOTIFICATION
    // ---------------------------------------------------------

    fun updateNoteNotification(
        noteId: Long,
        title: String,
        content: String
    ): Boolean {
        return showNoteNotification(
            noteId = noteId,
            title = title,
            content = content
        )
    }

    // ---------------------------------------------------------
    // CANCEL ONE NOTE NOTIFICATION
    // ---------------------------------------------------------

    fun cancelNoteNotification(noteId: Long) {
        if (noteId <= 0L) return

        try {
            NotificationManagerCompat
                .from(appContext)
                .cancel(getNotificationId(noteId))
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel note notification", exception)
        }
    }

    // ---------------------------------------------------------
    // CANCEL ALL NOTE NOTIFICATIONS
    // ---------------------------------------------------------

    /**
     * Cancels only notifications using this manager's notification ID range.
     * It does not cancel other Kutty notifications.
     */
    fun cancelAllNoteNotifications() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            Log.w(TAG, "Active notification inspection is unavailable")
            return
        }

        try {
            val activeNotifications =
                notificationManager?.activeNotifications ?: return

            activeNotifications
                .filter { it.id >= NOTIFICATION_ID_BASE }
                .forEach { notification ->
                    notificationManager?.cancel(notification.id)
                }
        } catch (exception: SecurityException) {
            Log.e(TAG, "Unable to inspect or cancel active notifications", exception)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to cancel note notifications", exception)
        }
    }

    // ---------------------------------------------------------
    // NOTIFICATION ID
    // ---------------------------------------------------------

    private fun getNotificationId(noteId: Long): Int {
        val offset = (noteId % 100000000L).toInt()
        return NOTIFICATION_ID_BASE + offset
    }

    // ---------------------------------------------------------
    // CHANNEL STATUS
    // ---------------------------------------------------------

    fun isNotesChannelEnabled(): Boolean {
        if (!areNotificationsEnabled()) {
            return false
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }

        return try {
            val channel = notificationManager?.getNotificationChannel(CHANNEL_ID)
            channel != null &&
                    channel.importance != NotificationManager.IMPORTANCE_NONE
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------
    // NOTIFICATION STATUS
    // ---------------------------------------------------------

    fun getNotificationStatus(): Map<String, Any?> {
        return mapOf(
            "notificationPermissionGranted" to hasNotificationPermission(),
            "notificationsEnabled" to areNotificationsEnabled(),
            "notesChannelEnabled" to isNotesChannelEnabled(),
            "channelId" to CHANNEL_ID
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun release() {
        // No persistent resources need to be released.
    }
}
