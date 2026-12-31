
package com.example.personalassistant.kutty.device

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.util.Log

class DndManager(
    private val context: Context
) {

    companion object {
        private const val TAG = "KuttyDndManager"
    }

    private val notificationManager: NotificationManager? =
        context.getSystemService(
            Context.NOTIFICATION_SERVICE
        ) as? NotificationManager

    // ---------------------------------------------------------
    // DND SUPPORT
    // ---------------------------------------------------------

    fun isDndSupported(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                notificationManager != null
    }

    // ---------------------------------------------------------
    // POLICY ACCESS
    // ---------------------------------------------------------

    /**
     * Checks whether the user has granted notification-policy access.
     *
     * This is special access and cannot be granted using the
     * normal runtime permission dialog.
     */
    fun hasNotificationPolicyAccess(): Boolean {

        if (!isDndSupported()) return false

        return try {
            notificationManager?.isNotificationPolicyAccessGranted
                ?: false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to check DND access", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // CURRENT DND STATUS
    // ---------------------------------------------------------

    fun isDndEnabled(): Boolean {

        if (!isDndSupported()) return false

        return try {
            notificationManager?.currentInterruptionFilter !=
                    NotificationManager.INTERRUPTION_FILTER_ALL
        } catch (exception: SecurityException) {
            Log.e(TAG, "DND status access denied", exception)
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to get DND status", exception)
            false
        }
    }

    fun getDndMode(): String {

        if (!isDndSupported()) return "unsupported"

        return try {

            when (
                notificationManager?.currentInterruptionFilter
                    ?: NotificationManager.INTERRUPTION_FILTER_UNKNOWN
            ) {

                NotificationManager.INTERRUPTION_FILTER_ALL ->
                    "off"

                NotificationManager.INTERRUPTION_FILTER_PRIORITY ->
                    "priority"

                NotificationManager.INTERRUPTION_FILTER_NONE ->
                    "total_silence"

                NotificationManager.INTERRUPTION_FILTER_ALARMS ->
                    "alarms_only"

                NotificationManager.INTERRUPTION_FILTER_UNKNOWN ->
                    "unknown"

                else -> "unknown"
            }

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to determine DND mode", exception)
            "unknown"
        }
    }

    // ---------------------------------------------------------
    // ENABLE DND
    // ---------------------------------------------------------

    /**
     * Enables Priority-only DND mode.
     */
    fun enableDnd(): Boolean {
        return setDndMode("priority")
    }

    /**
     * Enables total silence mode.
     *
     * This can silence alarms and other important interruptions.
     * Use only after clearly informing and confirming with the user.
     */
    fun enableTotalSilence(): Boolean {
        return setDndMode("total_silence")
    }

    /**
     * Enables alarms-only DND mode.
     */
    fun enableAlarmsOnly(): Boolean {
        return setDndMode("alarms_only")
    }

    // ---------------------------------------------------------
    // DISABLE DND
    // ---------------------------------------------------------

    fun disableDnd(): Boolean {
        return setDndMode("off")
    }

    // ---------------------------------------------------------
    // SET DND MODE
    // ---------------------------------------------------------

    fun setDndMode(mode: String): Boolean {

        if (!isDndSupported()) {
            Log.e(TAG, "DND is not supported")
            return false
        }

        if (!hasNotificationPolicyAccess()) {
            Log.e(TAG, "Notification policy access is required")
            return false
        }

        val interruptionFilter = when (mode.lowercase()) {

            "off",
            "normal" ->
                NotificationManager.INTERRUPTION_FILTER_ALL

            "priority",
            "priority_only" ->
                NotificationManager.INTERRUPTION_FILTER_PRIORITY

            "total_silence",
            "none" ->
                NotificationManager.INTERRUPTION_FILTER_NONE

            "alarms_only",
            "alarms" ->
                NotificationManager.INTERRUPTION_FILTER_ALARMS

            else -> {
                Log.e(TAG, "Invalid DND mode: $mode")
                return false
            }
        }

        return try {

            notificationManager?.setInterruptionFilter(
                interruptionFilter
            )

            Log.d(TAG, "DND mode changed to $mode")

            true

        } catch (exception: SecurityException) {

            Log.e(TAG, "DND permission denied", exception)
            false

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to change DND mode", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // REQUEST SPECIAL ACCESS
    // ---------------------------------------------------------

    /**
     * Opens Android's notification-policy access settings.
     * The user must manually approve Kutty.
     */
    fun openDndAccessSettings(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return false
        }

        return try {

            val intent = Intent(
                Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (intent.resolveActivity(context.packageManager) == null) {
                return false
            }

            context.startActivity(intent)

            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open DND access settings", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // OPEN DND SETTINGS
    // ---------------------------------------------------------

    /**
     * Opens Android's general Do Not Disturb settings.
     */
    fun openDndSettings(): Boolean {

        return try {

            val intent = Intent(
                "android.settings.ZEN_MODE_SETTINGS"
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (intent.resolveActivity(context.packageManager) == null) {
                return openDndAccessSettings()
            }

            context.startActivity(intent)

            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open DND settings", exception)

            openDndAccessSettings()
        }
    }

    // ---------------------------------------------------------
    // DND STATUS SUMMARY
    // ---------------------------------------------------------

    fun getDndStatus(): Map<String, Any> {

        val supported = isDndSupported()
        val accessGranted = hasNotificationPolicyAccess()

        return mapOf(
            "supported" to supported,
            "accessGranted" to accessGranted,
            "enabled" to isDndEnabled(),
            "mode" to getDndMode(),
            "requiresSpecialAccess" to true,
            "androidVersion" to Build.VERSION.SDK_INT
        )
    }

    // ---------------------------------------------------------
    // VALIDATION
    // ---------------------------------------------------------

    fun getPermissionMessage(): String? {

        if (!isDndSupported()) {
            return "Do Not Disturb is not supported on this device."
        }

        if (!hasNotificationPolicyAccess()) {
            return "Please allow Kutty to manage Do Not Disturb in Android Settings."
        }

        return null
    }
}
