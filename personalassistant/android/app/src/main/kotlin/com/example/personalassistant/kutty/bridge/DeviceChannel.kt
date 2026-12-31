
package com.example.personalassistant.kutty.bridge

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class DeviceChannel(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/device"

        private const val METHOD_GET_DEVICE_INFO = "getDeviceInfo"
        private const val METHOD_GET_BATTERY_INFO = "getBatteryInfo"
        private const val METHOD_GET_NETWORK_STATUS = "getNetworkStatus"
        private const val METHOD_GET_DEVICE_STATUS = "getDeviceStatus"
        private const val METHOD_GET_VOLUME = "getVolume"
        private const val METHOD_SET_VOLUME = "setVolume"
        private const val METHOD_GET_FLASHLIGHT_STATUS = "getFlashlightStatus"
        private const val METHOD_SET_FLASHLIGHT = "setFlashlight"
        private const val METHOD_OPEN_SETTINGS = "openSettings"
        private const val METHOD_GET_CAPABILITIES = "getDeviceCapabilities"
    }

    private var methodChannel: MethodChannel? = null

    private val audioManager: AudioManager
        get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    /**
     * Register the Flutter method channel.
     */
    fun register(flutterEngine: FlutterEngine) {
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).also {
            it.setMethodCallHandler(this)
        }
    }

    /**
     * Handle Flutter method calls.
     */
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        try {
            when (call.method) {

                METHOD_GET_DEVICE_INFO -> {
                    result.success(getDeviceInfo())
                }

                METHOD_GET_BATTERY_INFO -> {
                    result.success(getBatteryInfo())
                }

                METHOD_GET_NETWORK_STATUS -> {
                    result.success(getNetworkStatus())
                }

                METHOD_GET_DEVICE_STATUS -> {
                    result.success(getDeviceStatus())
                }

                METHOD_GET_VOLUME -> {
                    val stream = call.argument<String>("stream") ?: "media"
                    result.success(getVolume(stream))
                }

                METHOD_SET_VOLUME -> {
                    val stream = call.argument<String>("stream") ?: "media"
                    val volume = call.argument<Int>("volume")

                    if (volume == null) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Volume value is required.",
                            null
                        )
                        return
                    }

                    result.success(setVolume(stream, volume))
                }

                METHOD_GET_FLASHLIGHT_STATUS -> {
                    result.success(getFlashlightStatus())
                }

                METHOD_SET_FLASHLIGHT -> {
                    val enabled = call.argument<Boolean>("enabled")

                    if (enabled == null) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Flashlight state is required.",
                            null
                        )
                        return
                    }

                    result.success(setFlashlight(enabled))
                }

                METHOD_OPEN_SETTINGS -> {
                    val settingsType =
                        call.argument<String>("type") ?: "general"

                    result.success(openSettings(settingsType))
                }

                METHOD_GET_CAPABILITIES -> {
                    result.success(getDeviceCapabilities())
                }

                else -> result.notImplemented()
            }

        } catch (exception: SecurityException) {
            result.error(
                "DEVICE_PERMISSION_DENIED",
                exception.message ?: "Device permission denied.",
                null
            )

        } catch (exception: Exception) {
            result.error(
                "DEVICE_ERROR",
                exception.message ?: "Unable to perform device operation.",
                null
            )
        }
    }

    /**
     * Return device information.
     */
    private fun getDeviceInfo(): Map<String, Any?> {
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
            "device" to Build.DEVICE,
            "androidVersion" to Build.VERSION.RELEASE,
            "sdkVersion" to Build.VERSION.SDK_INT,
            "supported" to true
        )
    }

    /**
     * Return battery information.
     */
    private fun getBatteryInfo(): Map<String, Any?> {
        val batteryManager =
            context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager

        val level = batteryManager.getIntProperty(
            BatteryManager.BATTERY_PROPERTY_CAPACITY
        )

        val isCharging = batteryManager.isCharging

        val powerManager =
            context.getSystemService(Context.POWER_SERVICE) as PowerManager

        return mapOf(
            "level" to level,
            "isCharging" to isCharging,
            "isPowerSaveMode" to powerManager.isPowerSaveMode
        )
    }

    /**
     * Check internet connectivity.
     */
    private fun getNetworkStatus(): Map<String, Any?> {
        val connectivityManager =
            context.getSystemService(Context.CONNECTIVITY_SERVICE)
                    as ConnectivityManager

        val network = connectivityManager.activeNetwork
        val capabilities =
            connectivityManager.getNetworkCapabilities(network)

        val connected = capabilities != null &&
                capabilities.hasCapability(
                    NetworkCapabilities.NET_CAPABILITY_INTERNET
                )

        val validated = capabilities?.hasCapability(
            NetworkCapabilities.NET_CAPABILITY_VALIDATED
        ) ?: false

        val connectionType = when {
            capabilities?.hasTransport(
                NetworkCapabilities.TRANSPORT_WIFI
            ) == true -> "wifi"

            capabilities?.hasTransport(
                NetworkCapabilities.TRANSPORT_CELLULAR
            ) == true -> "mobile"

            capabilities?.hasTransport(
                NetworkCapabilities.TRANSPORT_ETHERNET
            ) == true -> "ethernet"

            capabilities?.hasTransport(
                NetworkCapabilities.TRANSPORT_BLUETOOTH
            ) == true -> "bluetooth"

            else -> "none"
        }

        return mapOf(
            "connected" to connected,
            "internetAvailable" to validated,
            "connectionType" to connectionType
        )
    }

    /**
     * Return basic device status.
     */
    private fun getDeviceStatus(): Map<String, Any?> {
        return mapOf(
            "deviceInfo" to getDeviceInfo(),
            "batteryInfo" to getBatteryInfo(),
            "networkInfo" to getNetworkStatus(),
            "flashlightAvailable" to hasFlashlight()
        )
    }

    /**
     * Read volume for a supported audio stream.
     */
    private fun getVolume(stream: String): Map<String, Any?> {
        val streamType = getAudioStream(stream)

        return mapOf(
            "stream" to stream,
            "currentVolume" to audioManager.getStreamVolume(streamType),
            "maximumVolume" to audioManager.getStreamMaxVolume(streamType),
            "minimumVolume" to getMinimumVolume(streamType)
        )
    }

    /**
     * Change volume.
     */
    private fun setVolume(
        stream: String,
        requestedVolume: Int
    ): Map<String, Any?> {
        val streamType = getAudioStream(stream)

        val minimum = getMinimumVolume(streamType)
        val maximum = audioManager.getStreamMaxVolume(streamType)

        val volume = requestedVolume.coerceIn(minimum, maximum)

        audioManager.setStreamVolume(
            streamType,
            volume,
            0
        )

        return mapOf(
            "success" to true,
            "stream" to stream,
            "currentVolume" to audioManager.getStreamVolume(streamType),
            "maximumVolume" to maximum
        )
    }

    /**
     * Convert a Flutter stream name into an Android audio stream.
     */
    private fun getAudioStream(stream: String): Int {
        return when (stream.lowercase()) {
            "ring" -> AudioManager.STREAM_RING
            "alarm" -> AudioManager.STREAM_ALARM
            "notification" -> AudioManager.STREAM_NOTIFICATION
            "voice_call" -> AudioManager.STREAM_VOICE_CALL
            "system" -> AudioManager.STREAM_SYSTEM
            else -> AudioManager.STREAM_MUSIC
        }
    }

    private fun getMinimumVolume(streamType: Int): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            audioManager.getStreamMinVolume(streamType)
        } else {
            0
        }
    }

    /**
     * Check whether a flashlight exists.
     */
    private fun hasFlashlight(): Boolean {
        return context.packageManager.hasSystemFeature(
            PackageManager.FEATURE_CAMERA_FLASH
        )
    }

    /**
     * Return flashlight status.
     *
     * Android does not provide a universal reliable API to read
     * the current flashlight state across all devices.
     */
    private fun getFlashlightStatus(): Map<String, Any?> {
        return mapOf(
            "available" to hasFlashlight(),
            "stateKnown" to false,
            "message" to "Use Kutty's saved flashlight state."
        )
    }

    /**
     * Turn flashlight on or off.
     */
    private fun setFlashlight(enabled: Boolean): Map<String, Any?> {
        if (!hasFlashlight()) {
            return mapOf(
                "success" to false,
                "message" to "This device does not have a flashlight."
            )
        }

        val cameraManager =
            context.getSystemService(Context.CAMERA_SERVICE) as CameraManager

        val cameraId = cameraManager.cameraIdList.firstOrNull { id ->
            cameraManager.getCameraCharacteristics(id)
                .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }

        if (cameraId == null) {
            return mapOf(
                "success" to false,
                "message" to "No flashlight camera is available."
            )
        }

        cameraManager.setTorchMode(cameraId, enabled)

        return mapOf(
            "success" to true,
            "enabled" to enabled
        )
    }

    /**
     * Open supported Android settings screens.
     */
    private fun openSettings(type: String): Map<String, Any?> {
        val action = when (type.lowercase()) {
            "wifi" -> Settings.ACTION_WIFI_SETTINGS
            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
            "sound" -> Settings.ACTION_SOUND_SETTINGS
            "display" -> Settings.ACTION_DISPLAY_SETTINGS
            "battery" -> Settings.ACTION_BATTERY_SAVER_SETTINGS
            "app" -> Settings.ACTION_APPLICATION_DETAILS_SETTINGS
            "accessibility" -> Settings.ACTION_ACCESSIBILITY_SETTINGS
            "general" -> Settings.ACTION_SETTINGS
            else -> return mapOf(
                "success" to false,
                "message" to "Unsupported settings screen."
            )
        }

        val intent = if (type.lowercase() == "app") {
            Intent(action).apply {
                data = android.net.Uri.parse(
                    "package:${context.packageName}"
                )
            }
        } else {
            Intent(action)
        }

        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

        context.startActivity(intent)

        return mapOf(
            "success" to true,
            "settingsType" to type
        )
    }

    /**
     * Return supported device capabilities.
     */
    private fun getDeviceCapabilities(): Map<String, Any?> {
        return mapOf(
            "flashlight" to hasFlashlight(),
            "bluetooth" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_BLUETOOTH
            ),
            "camera" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_CAMERA_ANY
            ),
            "microphone" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_MICROPHONE
            ),
            "telephony" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_TELEPHONY
            ),
            "wifi" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_WIFI
            )
        )
    }

    /**
     * Remove Flutter method handler.
     */
    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }
}
