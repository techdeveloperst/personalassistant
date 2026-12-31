
package com.example.personalassistant.kutty.notifications

import android.app.Notification
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.ConcurrentHashMap

class AssistantNotificationListener : NotificationListenerService() {

    companion object {

        private const val TAG = "KuttyNotificationListener"

        private const val EXTRA_TITLE = "android.title"
        private const val EXTRA_TEXT = "android.text"
        private const val EXTRA_BIG_TEXT = "android.bigText"
        private const val EXTRA_SUB_TEXT = "android.subText"
        private const val EXTRA_INFO_TEXT = "android.infoText"
        private const val EXTRA_SUMMARY_TEXT = "android.summaryText"
        private const val EXTRA_TEXT_LINES = "android.textLines"

        @Volatile
        private var listenerInstance: AssistantNotificationListener? = null

        @Volatile
        private var notificationCallback:
                ((Map<String, Any?>) -> Unit)? = null

        @Volatile
        private var removalCallback:
                ((Map<String, Any?>) -> Unit)? = null

        private val trackedNotifications =
            ConcurrentHashMap<String, Map<String, Any?>>()

        /**
         * Check whether the user granted notification access.
         */
        fun hasNotificationAccess(context: Context): Boolean {

            val component = ComponentName(
                context,
                AssistantNotificationListener::class.java
            )

            val enabledListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false

            return enabledListeners.split(":").any { entry ->
                ComponentName.unflattenFromString(entry) == component
            }
        }

        /**
         * Set callback for newly posted notifications.
         */
        fun setNotificationCallback(
            callback: ((Map<String, Any?>) -> Unit)?
        ) {
            notificationCallback = callback
        }

        /**
         * Set callback for removed notifications.
         */
        fun setRemovalCallback(
            callback: ((Map<String, Any?>) -> Unit)?
        ) {
            removalCallback = callback
        }

        /**
         * Get currently tracked notifications.
         *
         * This is an in-memory snapshot, not a complete historical archive.
         */
        fun getActiveNotificationsList(): List<Map<String, Any?>> {
            return trackedNotifications.values.toList()
        }

        /**
         * Clear the in-memory notification snapshot.
         */
        fun clearNotificationData() {
            trackedNotifications.clear()
        }

        /**
         * Check whether the service is currently connected.
         */
        fun isServiceConnected(): Boolean {
            return listenerInstance != null
        }
    }

    // ---------------------------------------------------------
    // SERVICE CONNECTION
    // ---------------------------------------------------------

    override fun onListenerConnected() {
        super.onListenerConnected()

        listenerInstance = this

        Log.d(TAG, "Notification listener connected")

        try {
            trackedNotifications.clear()

            activeNotifications.orEmpty().forEach { notification ->
                val data = extractNotification(notification)

                if (data != null) {
                    trackedNotifications[notification.key] = data
                }
            }
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to load active notifications", exception)
        }
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()

        if (listenerInstance === this) {
            listenerInstance = null
        }

        Log.d(TAG, "Notification listener disconnected")
    }

    // ---------------------------------------------------------
    // NEW NOTIFICATION
    // ---------------------------------------------------------

    override fun onNotificationPosted(
        sbn: StatusBarNotification
    ) {
        super.onNotificationPosted(sbn)

        try {

            val notificationData = extractNotification(sbn)
                ?: return

            trackedNotifications[sbn.key] = notificationData

            notificationCallback?.invoke(notificationData)

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to process posted notification", exception)
        }
    }

    // ---------------------------------------------------------
    // REMOVED NOTIFICATION
    // ---------------------------------------------------------

    override fun onNotificationRemoved(
        sbn: StatusBarNotification
    ) {
        super.onNotificationRemoved(sbn)

        try {

            val notificationData =
                trackedNotifications.remove(sbn.key)
                    ?: extractNotification(sbn)
                    ?: return

            removalCallback?.invoke(notificationData)

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to process removed notification", exception)
        }
    }

    // ---------------------------------------------------------
    // EXTRACT NOTIFICATION DATA
    // ---------------------------------------------------------

    private fun extractNotification(
        sbn: StatusBarNotification
    ): Map<String, Any?>? {

        val notification = sbn.notification ?: return null

        val extras = notification.extras ?: return null

        val packageName = sbn.packageName ?: return null

        val title = extras.getCharSequence(EXTRA_TITLE)
            ?.toString()
            ?.trim()
            .orEmpty()

        val text = extractNotificationText(extras)

        val subText = extras.getCharSequence(EXTRA_SUB_TEXT)
            ?.toString()
            ?.trim()
            .orEmpty()

        val category = notification.category.orEmpty()

        val channelId = if (android.os.Build.VERSION.SDK_INT >= 26) {
            notification.channelId
        } else {
            null
        }

        val appName = getApplicationName(packageName)

        return mapOf(
            "id" to sbn.id,
            "key" to sbn.key,
            "packageName" to packageName,
            "appName" to appName,
            "title" to title,
            "text" to text,
            "subText" to subText,
            "category" to category,
            "channelId" to channelId,
            "postTime" to sbn.postTime,
            "isOngoing" to
                    (notification.flags and Notification.FLAG_ONGOING_EVENT != 0),
            "isClearable" to sbn.isClearable,
            "isGroup" to sbn.isGroup,
            "groupKey" to sbn.groupKey
        )
    }

    // ---------------------------------------------------------
    // EXTRACT TEXT
    // ---------------------------------------------------------

    private fun extractNotificationText(
        extras: android.os.Bundle
    ): String {

        val bigText = extras.getCharSequence(EXTRA_BIG_TEXT)
            ?.toString()
            ?.trim()
            .orEmpty()

        if (bigText.isNotEmpty()) {
            return bigText
        }

        val text = extras.getCharSequence(EXTRA_TEXT)
            ?.toString()
            ?.trim()
            .orEmpty()

        if (text.isNotEmpty()) {
            return text
        }

        val summary = extras.getCharSequence(EXTRA_SUMMARY_TEXT)
            ?.toString()
            ?.trim()
            .orEmpty()

        if (summary.isNotEmpty()) {
            return summary
        }

        val info = extras.getCharSequence(EXTRA_INFO_TEXT)
            ?.toString()
            ?.trim()
            .orEmpty()

        if (info.isNotEmpty()) {
            return info
        }

        val lines = extras.getCharSequenceArray(EXTRA_TEXT_LINES)

        if (!lines.isNullOrEmpty()) {
            return lines.joinToString("\n") { it.toString() }
        }

        return ""
    }

    // ---------------------------------------------------------
    // GET APPLICATION NAME
    // ---------------------------------------------------------

    private fun getApplicationName(packageName: String): String {

        return try {

            val applicationInfo =
                if (android.os.Build.VERSION.SDK_INT >= 33) {
                    packageManager.getApplicationInfo(
                        packageName,
                        android.content.pm.PackageManager.ApplicationInfoFlags.of(0)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getApplicationInfo(packageName, 0)
                }

            packageManager.getApplicationLabel(applicationInfo).toString()

        } catch (exception: Exception) {

            packageName
        }
    }

    // ---------------------------------------------------------
    // NOTIFICATION ACCESS STATUS
    // ---------------------------------------------------------

    fun getListenerStatus(): Map<String, Any?> {

        return mapOf(
            "connected" to (listenerInstance === this),
            "notificationAccessGranted" to hasNotificationAccess(this),
            "activeNotificationCount" to trackedNotifications.size
        )
    }

    // ---------------------------------------------------------
    // CANCEL NOTIFICATION
    // ---------------------------------------------------------

    /**
     * Cancels a notification only when Android allows it.
     * This does not send a reply or interact with its source app.
     */
    fun dismissNotification(key: String): Boolean {

        if (key.isBlank()) return false

        val sbn = try {
            activeNotifications.orEmpty().firstOrNull { it.key == key }
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to find notification", exception)
            null
        } ?: return false

        if (!sbn.isClearable) {
            return false
        }

        return try {

            cancelNotification(key)
            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to dismiss notification", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    override fun onDestroy() {
        super.onDestroy()

        if (listenerInstance === this) {
            listenerInstance = null
        }

        Log.d(TAG, "Notification listener destroyed")
    }
}
