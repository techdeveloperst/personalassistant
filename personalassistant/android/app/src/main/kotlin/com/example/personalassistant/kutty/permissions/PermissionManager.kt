
package com.example.personalassistant.kutty.permissions

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

class PermissionManager(
    private val context: Context
) {

    companion object {
        const val REQUEST_CONTACTS = 1001
        const val REQUEST_CALL_PHONE = 1002
        const val REQUEST_SEND_SMS = 1003
        const val REQUEST_CAMERA = 1004
        const val REQUEST_MICROPHONE = 1005
        const val REQUEST_NOTIFICATIONS = 1006
        const val REQUEST_BLUETOOTH = 1007
        const val REQUEST_LOCATION = 1008
    }

    enum class PermissionStatus {
        GRANTED,
        DENIED,
        PERMANENTLY_DENIED,
        NOT_REQUIRED,
        NOT_SUPPORTED
    }

    data class PermissionInfo(
        val permission: String,
        val title: String,
        val description: String,
        val status: PermissionStatus,
        val isRequired: Boolean
    ) {
        fun toMap(): Map<String, Any> {
            return mapOf(
                "permission" to permission,
                "title" to title,
                "description" to description,
                "status" to status.name.lowercase(),
                "isRequired" to isRequired
            )
        }
    }

    // ---------------------------------------------------------
    // BASIC PERMISSION CHECK
    // ---------------------------------------------------------

    fun isGranted(permission: String): Boolean {
        return try {
            ContextCompat.checkSelfPermission(
                context,
                permission
            ) == PackageManager.PERMISSION_GRANTED
        } catch (_: Exception) {
            false
        }
    }

    fun areGranted(permissions: Array<String>): Boolean {
        return permissions.all { isGranted(it) }
    }

    fun getPermissionStatus(permission: String): PermissionStatus {
        if (!isRuntimePermissionSupported(permission)) {
            return PermissionStatus.NOT_SUPPORTED
        }

        if (isGranted(permission)) {
            return PermissionStatus.GRANTED
        }

        val activity = context as? Activity
            ?: return PermissionStatus.DENIED

        return if (
            !ActivityCompat.shouldShowRequestPermissionRationale(
                activity,
                permission
            )
        ) {
            // This can also mean the permission has never been requested.
            // Do not label it permanently denied without request history.
            PermissionStatus.DENIED
        } else {
            PermissionStatus.DENIED
        }
    }

    private fun isRuntimePermissionSupported(permission: String): Boolean {
        return when (permission) {
            Manifest.permission.POST_NOTIFICATIONS ->
                Build.VERSION.SDK_INT >= 33

            Manifest.permission.BLUETOOTH_CONNECT,
            Manifest.permission.BLUETOOTH_SCAN ->
                Build.VERSION.SDK_INT >= 31

            Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VIDEO,
            Manifest.permission.READ_MEDIA_AUDIO ->
                Build.VERSION.SDK_INT >= 33

            Manifest.permission.READ_EXTERNAL_STORAGE ->
                Build.VERSION.SDK_INT < 33

            else -> true
        }
    }

    // ---------------------------------------------------------
    // PERMISSION REQUEST
    // ---------------------------------------------------------

    /**
     * Requests one permission.
     *
     * Call this only from an Activity or through an Activity-aware
     * Flutter permission bridge.
     */
    fun requestPermission(
        activity: Activity,
        permission: String,
        requestCode: Int
    ): Boolean {
        if (!isRuntimePermissionSupported(permission)) {
            return false
        }

        if (isGranted(permission)) {
            return true
        }

        ActivityCompat.requestPermissions(
            activity,
            arrayOf(permission),
            requestCode
        )

        return true
    }

    /**
     * Requests multiple permissions together.
     */
    fun requestPermissions(
        activity: Activity,
        permissions: Array<String>,
        requestCode: Int
    ): Boolean {
        val requiredPermissions = permissions
            .distinct()
            .filter { isRuntimePermissionSupported(it) }
            .filterNot { isGranted(it) }

        if (requiredPermissions.isEmpty()) {
            return true
        }

        ActivityCompat.requestPermissions(
            activity,
            requiredPermissions.toTypedArray(),
            requestCode
        )

        return true
    }

    // ---------------------------------------------------------
    // COMMON PERMISSIONS
    // ---------------------------------------------------------

    fun hasMicrophonePermission(): Boolean {
        return isGranted(Manifest.permission.RECORD_AUDIO)
    }

    fun hasContactsPermission(): Boolean {
        return isGranted(Manifest.permission.READ_CONTACTS)
    }

    fun hasCallPermission(): Boolean {
        return isGranted(Manifest.permission.CALL_PHONE)
    }

    fun hasSmsPermission(): Boolean {
        return isGranted(Manifest.permission.SEND_SMS)
    }

    fun hasCameraPermission(): Boolean {
        return isGranted(Manifest.permission.CAMERA)
    }

    fun hasNotificationPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= 33) {
            isGranted(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            true
        }
    }

    fun hasBluetoothConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= 31) {
            isGranted(Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            true
        }
    }

    fun hasLocationPermission(): Boolean {
        return isGranted(Manifest.permission.ACCESS_FINE_LOCATION) ||
                isGranted(Manifest.permission.ACCESS_COARSE_LOCATION)
    }

    // ---------------------------------------------------------
    // PERMISSION INFORMATION
    // ---------------------------------------------------------

    fun getAllPermissionInfo(): List<PermissionInfo> {
        val permissions = mutableListOf(
            PermissionInfo(
                permission = Manifest.permission.RECORD_AUDIO,
                title = "Microphone",
                description = "Allows Kutty to hear voice commands.",
                status = getPermissionStatus(
                    Manifest.permission.RECORD_AUDIO
                ),
                isRequired = true
            ),
            PermissionInfo(
                permission = Manifest.permission.READ_CONTACTS,
                title = "Contacts",
                description = "Allows Kutty to find contacts by name or number.",
                status = getPermissionStatus(
                    Manifest.permission.READ_CONTACTS
                ),
                isRequired = false
            ),
            PermissionInfo(
                permission = Manifest.permission.CALL_PHONE,
                title = "Phone calls",
                description = "Allows Kutty to place direct calls after confirmation.",
                status = getPermissionStatus(
                    Manifest.permission.CALL_PHONE
                ),
                isRequired = false
            ),
            PermissionInfo(
                permission = Manifest.permission.SEND_SMS,
                title = "SMS",
                description = "Allows Kutty to send SMS directly after confirmation.",
                status = getPermissionStatus(
                    Manifest.permission.SEND_SMS
                ),
                isRequired = false
            ),
            PermissionInfo(
                permission = Manifest.permission.CAMERA,
                title = "Camera",
                description = "Allows Kutty to control the flashlight on supported devices.",
                status = getPermissionStatus(
                    Manifest.permission.CAMERA
                ),
                isRequired = false
            )
        )

        if (Build.VERSION.SDK_INT >= 33) {
            permissions.add(
                PermissionInfo(
                    permission = Manifest.permission.POST_NOTIFICATIONS,
                    title = "Notifications",
                    description = "Allows Kutty to display reminders and service notifications.",
                    status = getPermissionStatus(
                        Manifest.permission.POST_NOTIFICATIONS
                    ),
                    isRequired = false
                )
            )
        }

        if (Build.VERSION.SDK_INT >= 31) {
            permissions.add(
                PermissionInfo(
                    permission = Manifest.permission.BLUETOOTH_CONNECT,
                    title = "Bluetooth",
                    description = "Allows Kutty to access permitted Bluetooth device information.",
                    status = getPermissionStatus(
                        Manifest.permission.BLUETOOTH_CONNECT
                    ),
                    isRequired = false
                )
            )
        }

        return permissions
    }

    // ---------------------------------------------------------
    // PERMISSION RESULT
    // ---------------------------------------------------------

    fun getPermissionResult(
        permissions: Array<out String>,
        grantResults: IntArray
    ): Map<String, Boolean> {
        val result = mutableMapOf<String, Boolean>()

        permissions.forEachIndexed { index, permission ->
            result[permission] =
                grantResults.getOrNull(index) ==
                        PackageManager.PERMISSION_GRANTED
        }

        return result
    }

    // ---------------------------------------------------------
    // SETTINGS
    // ---------------------------------------------------------

    fun openAppSettings(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", context.packageName, null)
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun openNotificationSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= 26) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(
                        Settings.EXTRA_APP_PACKAGE,
                        context.packageName
                    )
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts(
                        "package",
                        context.packageName,
                        null
                    )
                }
            }

            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            openAppSettings()
        }
    }

    // ---------------------------------------------------------
    // SPECIAL ACCESS SETTINGS
    // ---------------------------------------------------------

    /**
     * Notification-listener access is special access.
     * It cannot be granted using requestPermissions().
     */
    fun openNotificationListenerSettings(): Boolean {
        return openSystemSettings(
            Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS
        )
    }

    /**
     * Opens Android's battery optimization settings.
     * The user decides whether to change the setting.
     */
    fun openBatteryOptimizationSettings(): Boolean {
        return openSystemSettings(
            Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS
        )
    }

    private fun openSystemSettings(action: String): Boolean {
        return try {
            val intent = Intent(action).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------
    // PERMISSION SUMMARY
    // ---------------------------------------------------------

    fun getPermissionSummary(): Map<String, Any> {
        return mapOf(
            "microphone" to hasMicrophonePermission(),
            "contacts" to hasContactsPermission(),
            "callPhone" to hasCallPermission(),
            "sendSms" to hasSmsPermission(),
            "camera" to hasCameraPermission(),
            "notifications" to hasNotificationPermission(),
            "bluetoothConnect" to hasBluetoothConnectPermission(),
            "location" to hasLocationPermission()
        )
    }
}
