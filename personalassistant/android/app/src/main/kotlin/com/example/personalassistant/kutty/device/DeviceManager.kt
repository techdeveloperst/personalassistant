
package com.example.personalassistant.kutty.device

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.hardware.camera2.CameraManager
import androidx.core.content.ContextCompat

class DeviceManager(
    private val context: Context
) {

    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private val connectivityManager =
        context.getSystemService(Context.CONNECTIVITY_SERVICE)
                as ConnectivityManager

    private val batteryManager =
        context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager

    private val powerManager =
        context.getSystemService(Context.POWER_SERVICE) as PowerManager

    private val cameraManager =
        context.getSystemService(Context.CAMERA_SERVICE) as CameraManager

    // ---------------------------------------------------------
    // DEVICE INFORMATION
    // ---------------------------------------------------------

    fun getDeviceInfo(): Map<String, Any> {
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
            "device" to Build.DEVICE,
            "product" to Build.PRODUCT,
            "androidVersion" to Build.VERSION.RELEASE,
            "sdkVersion" to Build.VERSION.SDK_INT,
            "deviceName" to getDeviceName()
        )
    }

    private fun getDeviceName(): String {
        return try {
            Settings.Global.getString(
                context.contentResolver,
                Settings.Global.DEVICE_NAME
            ) ?: Build.MODEL
        } catch (_: Exception) {
            Build.MODEL
        }
    }

    // ---------------------------------------------------------
    // BATTERY INFORMATION
    // ---------------------------------------------------------

    fun getBatteryInfo(): Map<String, Any> {
        val percentage = batteryManager.getIntProperty(
            BatteryManager.BATTERY_PROPERTY_CAPACITY
        )

        val batteryPercentage =
            if (percentage in 0..100) percentage else -1

        val isCharging =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                batteryManager.isCharging
            } else {
                false
            }

        val batteryIntent = context.registerReceiver(
            null,
            android.content.IntentFilter(
                Intent.ACTION_BATTERY_CHANGED
            )
        )

        val status = batteryIntent?.getIntExtra(
            BatteryManager.EXTRA_STATUS,
            -1
        ) ?: -1

        val health = batteryIntent?.getIntExtra(
            BatteryManager.EXTRA_HEALTH,
            -1
        ) ?: -1

        val temperature = batteryIntent?.getIntExtra(
            BatteryManager.EXTRA_TEMPERATURE,
            -1
        ) ?: -1

        val voltage = batteryIntent?.getIntExtra(
            BatteryManager.EXTRA_VOLTAGE,
            -1
        ) ?: -1

        val plugged = batteryIntent?.getIntExtra(
            BatteryManager.EXTRA_PLUGGED,
            0
        ) ?: 0

        return mapOf(
            "percentage" to batteryPercentage,
            "isCharging" to isCharging,
            "status" to getBatteryStatus(status),
            "health" to getBatteryHealth(health),
            "temperatureCelsius" to
                    if (temperature >= 0) temperature / 10.0 else -1.0,
            "voltageMillivolts" to voltage,
            "plugged" to getChargingSource(plugged),
            "isPowerSaveMode" to powerManager.isPowerSaveMode
        )
    }

    private fun getBatteryStatus(status: Int): String {
        return when (status) {
            BatteryManager.BATTERY_STATUS_CHARGING -> "charging"
            BatteryManager.BATTERY_STATUS_DISCHARGING -> "discharging"
            BatteryManager.BATTERY_STATUS_FULL -> "full"
            BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "not_charging"
            else -> "unknown"
        }
    }

    private fun getBatteryHealth(health: Int): String {
        return when (health) {
            BatteryManager.BATTERY_HEALTH_GOOD -> "good"
            BatteryManager.BATTERY_HEALTH_OVERHEAT -> "overheat"
            BatteryManager.BATTERY_HEALTH_DEAD -> "dead"
            BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "over_voltage"
            BatteryManager.BATTERY_HEALTH_UNSPECIFIED_FAILURE -> "failure"
            BatteryManager.BATTERY_HEALTH_COLD -> "cold"
            else -> "unknown"
        }
    }

    private fun getChargingSource(plugged: Int): String {
        return when (plugged) {
            BatteryManager.BATTERY_PLUGGED_AC -> "ac"
            BatteryManager.BATTERY_PLUGGED_USB -> "usb"
            BatteryManager.BATTERY_PLUGGED_WIRELESS -> "wireless"
            else -> "none"
        }
    }

    // ---------------------------------------------------------
    // NETWORK INFORMATION
    // ---------------------------------------------------------

    fun getNetworkStatus(): Map<String, Any> {
        return try {
            val network = connectivityManager.activeNetwork

            if (network == null) {
                return mapOf(
                    "connected" to false,
                    "type" to "none",
                    "hasInternet" to false,
                    "isValidated" to false
                )
            }

            val capabilities =
                connectivityManager.getNetworkCapabilities(network)

            if (capabilities == null) {
                return mapOf(
                    "connected" to false,
                    "type" to "unknown",
                    "hasInternet" to false,
                    "isValidated" to false
                )
            }

            val type = when {
                capabilities.hasTransport(
                    NetworkCapabilities.TRANSPORT_WIFI
                ) -> "wifi"

                capabilities.hasTransport(
                    NetworkCapabilities.TRANSPORT_CELLULAR
                ) -> "mobile"

                capabilities.hasTransport(
                    NetworkCapabilities.TRANSPORT_ETHERNET
                ) -> "ethernet"

                capabilities.hasTransport(
                    NetworkCapabilities.TRANSPORT_BLUETOOTH
                ) -> "bluetooth"

                else -> "other"
            }

            mapOf(
                "connected" to true,
                "type" to type,
                "hasInternet" to capabilities.hasCapability(
                    NetworkCapabilities.NET_CAPABILITY_INTERNET
                ),
                "isValidated" to capabilities.hasCapability(
                    NetworkCapabilities.NET_CAPABILITY_VALIDATED
                ),
                "isMetered" to connectivityManager.isActiveNetworkMetered
            )

        } catch (_: Exception) {
            mapOf(
                "connected" to false,
                "type" to "unknown",
                "hasInternet" to false,
                "isValidated" to false
            )
        }
    }

    // ---------------------------------------------------------
    // VOLUME INFORMATION
    // ---------------------------------------------------------

    fun getVolumeInfo(): Map<String, Any> {
        return mapOf(
            "media" to getVolume(AudioManager.STREAM_MUSIC),
            "ring" to getVolume(AudioManager.STREAM_RING),
            "alarm" to getVolume(AudioManager.STREAM_ALARM),
            "notification" to getVolume(AudioManager.STREAM_NOTIFICATION),
            "voiceCall" to getVolume(AudioManager.STREAM_VOICE_CALL),
            "ringerMode" to getRingerMode()
        )
    }

    private fun getVolume(streamType: Int): Map<String, Int> {
        val current = audioManager.getStreamVolume(streamType)
        val maximum = audioManager.getStreamMaxVolume(streamType)

        return mapOf(
            "current" to current,
            "maximum" to maximum,
            "percentage" to if (maximum > 0) {
                (current * 100) / maximum
            } else {
                0
            }
        )
    }

    fun setMediaVolume(level: Int): Boolean {
        return setVolume(AudioManager.STREAM_MUSIC, level)
    }

    fun setRingVolume(level: Int): Boolean {
        return setVolume(AudioManager.STREAM_RING, level)
    }

    fun setAlarmVolume(level: Int): Boolean {
        return setVolume(AudioManager.STREAM_ALARM, level)
    }

    fun setNotificationVolume(level: Int): Boolean {
        return setVolume(AudioManager.STREAM_NOTIFICATION, level)
    }

    private fun setVolume(
        streamType: Int,
        level: Int
    ): Boolean {
        return try {
            val maximum = audioManager.getStreamMaxVolume(streamType)
            val safeLevel = level.coerceIn(0, maximum)

            audioManager.setStreamVolume(
                streamType,
                safeLevel,
                0
            )

            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun getRingerMode(): String {
        return when (audioManager.ringerMode) {
            AudioManager.RINGER_MODE_NORMAL -> "normal"
            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            AudioManager.RINGER_MODE_SILENT -> "silent"
            else -> "unknown"
        }
    }

    // ---------------------------------------------------------
    // FLASHLIGHT
    // ---------------------------------------------------------

    fun isFlashlightAvailable(): Boolean {
        return try {
            cameraManager.cameraIdList.any { cameraId ->
                val characteristics =
                    cameraManager.getCameraCharacteristics(cameraId)

                characteristics.get(
                    android.hardware.camera2.CameraCharacteristics
                        .FLASH_INFO_AVAILABLE
                ) == true
            }
        } catch (_: Exception) {
            false
        }
    }

    fun setFlashlight(enabled: Boolean): Boolean {
        if (!hasCameraPermission()) {
            return false
        }

        return try {
            val cameraId = getFlashlightCameraId()
                ?: return false

            cameraManager.setTorchMode(cameraId, enabled)
            true

        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun getFlashlightCameraId(): String? {
        return try {
            cameraManager.cameraIdList.firstOrNull { cameraId ->
                val characteristics =
                    cameraManager.getCameraCharacteristics(cameraId)

                characteristics.get(
                    android.hardware.camera2.CameraCharacteristics
                        .FLASH_INFO_AVAILABLE
                ) == true
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun hasCameraPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // SETTINGS SHORTCUTS
    // ---------------------------------------------------------

    fun openWifiSettings(): Boolean {
        return openSettings(Settings.ACTION_WIFI_SETTINGS)
    }

    fun openBluetoothSettings(): Boolean {
        return openSettings(Settings.ACTION_BLUETOOTH_SETTINGS)
    }

    fun openSoundSettings(): Boolean {
        return openSettings(Settings.ACTION_SOUND_SETTINGS)
    }

    fun openDisplaySettings(): Boolean {
        return openSettings(Settings.ACTION_DISPLAY_SETTINGS)
    }

    fun openBatterySettings(): Boolean {
        return openSettings(Settings.ACTION_BATTERY_SAVER_SETTINGS)
    }

    fun openAppSettings(): Boolean {
        return openSettings(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${context.packageName}")
        )
    }

    fun openGeneralSettings(): Boolean {
        return openSettings(Settings.ACTION_SETTINGS)
    }

    private fun openSettings(
        action: String,
        uri: Uri? = null
    ): Boolean {
        return try {
            val intent = if (uri != null) {
                Intent(action, uri)
            } else {
                Intent(action)
            }.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (intent.resolveActivity(context.packageManager) == null) {
                return false
            }

            context.startActivity(intent)
            true

        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------
    // DEVICE CAPABILITIES
    // ---------------------------------------------------------

    fun getDeviceCapabilities(): Map<String, Any> {
        return mapOf(
            "hasFlashlight" to isFlashlightAvailable(),
            "hasBluetooth" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_BLUETOOTH
            ),
            "hasCamera" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_CAMERA_ANY
            ),
            "hasTelephony" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_TELEPHONY
            ),
            "hasNfc" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_NFC
            ),
            "hasFingerprint" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_FINGERPRINT
            ),
            "hasLocation" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_LOCATION
            ),
            "hasMicrophone" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_MICROPHONE
            )
        )
    }
}
