
package com.example.personalassistant.kutty.permissions

import android.Manifest
import android.app.AlarmManager
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import android.util.Log

class BackgroundPermissionManager(context: Context) {

    companion object {
        private const val TAG = "KuttyBackgroundPermission"
    }

    private val appContext = context.applicationContext

    private val packageName: String
        get() = appContext.packageName

    // ---------------------------------------------------------
    // BASIC PERMISSION CHECK
    // ---------------------------------------------------------

    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            permission
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // MICROPHONE PERMISSION
    // ---------------------------------------------------------

    fun hasMicrophonePermission(): Boolean {
        return hasPermission(Manifest.permission.RECORD_AUDIO)
    }

    // ---------------------------------------------------------
    // NOTIFICATION PERMISSION
    // ---------------------------------------------------------

    fun hasNotificationPermission(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true
        }

        return hasPermission(
            Manifest.permission.POST_NOTIFICATIONS
        )
    }

    // ---------------------------------------------------------
    // FOREGROUND SERVICE PERMISSION
    // ---------------------------------------------------------

    fun hasForegroundServicePermission(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return true
        }

        return hasPermission(
            Manifest.permission.FOREGROUND_SERVICE
        )
    }

    // ---------------------------------------------------------
    // MICROPHONE FOREGROUND SERVICE PERMISSION
    // ---------------------------------------------------------

    fun hasMicrophoneForegroundServicePermission(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            return true
        }

        return hasPermission(
            Manifest.permission.FOREGROUND_SERVICE_MICROPHONE
        )
    }

    // ---------------------------------------------------------
    // BATTERY OPTIMIZATION
    // ---------------------------------------------------------

    fun isIgnoringBatteryOptimizations(): Boolean {

        val powerManager =
            appContext.getSystemService(
                Context.POWER_SERVICE
            ) as? PowerManager ?: return false

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            powerManager.isIgnoringBatteryOptimizations(packageName)
        } else {
            true
        }
    }

    fun openBatteryOptimizationSettings(): Boolean {

        return openSettingsIntent(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        )
    }

    fun openAppBatterySettings(): Boolean {

        return openSettingsIntent(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
        )
    }

    // ---------------------------------------------------------
    // EXACT ALARM ACCESS
    // ---------------------------------------------------------

    fun canScheduleExactAlarms(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        val alarmManager =
            appContext.getSystemService(
                Context.ALARM_SERVICE
            ) as? AlarmManager ?: return false

        return alarmManager.canScheduleExactAlarms()
    }

    fun openExactAlarmSettings(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        val intent = Intent(
            Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM
        ).apply {
            data = Uri.parse("package:$packageName")
        }

        return openSettingsIntent(intent)
    }

    // ---------------------------------------------------------
    // NOTIFICATION LISTENER ACCESS
    // ---------------------------------------------------------

    fun hasNotificationListenerAccess(): Boolean {

        return try {

            val enabledListeners =
                Settings.Secure.getString(
                    appContext.contentResolver,
                    "enabled_notification_listeners"
                ) ?: return false

            enabledListeners
                .split(":")
                .any { component ->
                    component.equals(
                        "$packageName/${packageName}.kutty.notifications.AssistantNotificationListener",
                        ignoreCase = true
                    )
                }

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to check notification listener access", exception)
            false
        }
    }

    fun openNotificationListenerSettings(): Boolean {

        return openSettingsIntent(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        )
    }

    // ---------------------------------------------------------
    // DO NOT DISTURB ACCESS
    // ---------------------------------------------------------

    fun hasNotificationPolicyAccess(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true
        }

        val notificationManager =
            appContext.getSystemService(
                Context.NOTIFICATION_SERVICE
            ) as? android.app.NotificationManager
                ?: return false

        return notificationManager.isNotificationPolicyAccessGranted
    }

    fun openNotificationPolicySettings(): Boolean {

        return openSettingsIntent(
            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
        )
    }

    // ---------------------------------------------------------
    // APP OVERLAY PERMISSION
    // ---------------------------------------------------------

    fun hasOverlayPermission(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true
        }

        return Settings.canDrawOverlays(appContext)
    }

    fun openOverlaySettings(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true
        }

        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION
        ).apply {
            data = Uri.parse("package:$packageName")
        }

        return openSettingsIntent(intent)
    }

    // ---------------------------------------------------------
    // BACKGROUND DATA STATUS
    // ---------------------------------------------------------

    fun isBackgroundDataRestricted(): Boolean {

        return try {

            val connectivityManager =
                appContext.getSystemService(
                    Context.CONNECTIVITY_SERVICE
                ) as? android.net.ConnectivityManager
                    ?: return false

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                connectivityManager.restrictBackgroundStatus ==
                        android.net.ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED
            } else {
                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to check background data status", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // APP OPERATIONS STATUS
    // ---------------------------------------------------------

    fun isBackgroundExecutionRestricted(): Boolean {

        return try {

            val appOpsManager =
                appContext.getSystemService(
                    Context.APP_OPS_SERVICE
                ) as? AppOpsManager ?: return false

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {

                val mode = appOpsManager.unsafeCheckOpNoThrow(
                    "android:run_in_background",
                    android.os.Process.myUid(),
                    packageName
                )

                mode != AppOpsManager.MODE_ALLOWED

            } else {
                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to check background execution", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // OPEN APP SETTINGS
    // ---------------------------------------------------------

    fun openAppSettings(): Boolean {

        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS
        ).apply {
            data = Uri.parse("package:$packageName")
        }

        return openSettingsIntent(intent)
    }

    // ---------------------------------------------------------
    // OPEN SETTINGS SAFELY
    // ---------------------------------------------------------

    private fun openSettingsIntent(intent: Intent): Boolean {

        return try {

            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

            if (intent.resolveActivity(appContext.packageManager) == null) {
                return false
            }

            appContext.startActivity(intent)
            true

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open settings", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // COMPLETE PERMISSION STATUS
    // ---------------------------------------------------------

    fun getBackgroundPermissionStatus(): Map<String, Any?> {

        return mapOf(

            "microphonePermission" to
                    hasMicrophonePermission(),

            "notificationPermission" to
                    hasNotificationPermission(),

            "foregroundServicePermission" to
                    hasForegroundServicePermission(),

            "microphoneForegroundServicePermission" to
                    hasMicrophoneForegroundServicePermission(),

            "batteryOptimizationIgnored" to
                    isIgnoringBatteryOptimizations(),

            "exactAlarmPermission" to
                    canScheduleExactAlarms(),

            "notificationListenerAccess" to
                    hasNotificationListenerAccess(),

            "notificationPolicyAccess" to
                    hasNotificationPolicyAccess(),

            "overlayPermission" to
                    hasOverlayPermission(),

            "backgroundDataRestricted" to
                    isBackgroundDataRestricted(),

            "backgroundExecutionRestricted" to
                    isBackgroundExecutionRestricted(),

            "androidVersion" to
                    Build.VERSION.SDK_INT,

            "packageName" to packageName
        )
    }

    // ---------------------------------------------------------
    // FEATURE READINESS
    // ---------------------------------------------------------

    fun isVoiceBackgroundReady(): Boolean {

        return hasMicrophonePermission() &&
                hasForegroundServicePermission() &&
                hasMicrophoneForegroundServicePermission()
    }

    fun isReminderReady(): Boolean {

        return hasNotificationPermission()
    }

    fun isExactReminderReady(): Boolean {

        return hasNotificationPermission() &&
                canScheduleExactAlarms()
    }

    fun isNotificationReadingReady(): Boolean {

        return hasNotificationListenerAccess()
    }

    fun isDndControlReady(): Boolean {

        return hasNotificationPolicyAccess()
    }

    // ---------------------------------------------------------
    // PERMISSION SUMMARY
    // ---------------------------------------------------------

    fun getPermissionSummary(): Map<String, Any?> {

        val status = getBackgroundPermissionStatus()

        val grantedCount = status.values.count {
            it == true
        }

        val totalCount = status.values.count {
            it is Boolean
        }

        return mapOf(
            "grantedCount" to grantedCount,
            "totalCount" to totalCount,
            "allGranted" to (grantedCount == totalCount),
            "permissions" to status
        )
    }
}
