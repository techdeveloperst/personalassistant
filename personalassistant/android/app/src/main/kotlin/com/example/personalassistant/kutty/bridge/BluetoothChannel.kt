
package com.example.personalassistant.kutty.bridge

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class BluetoothChannel(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/bluetooth"

        private const val METHOD_GET_STATUS = "getBluetoothStatus"
        private const val METHOD_IS_AVAILABLE = "isBluetoothAvailable"
        private const val METHOD_IS_ENABLED = "isBluetoothEnabled"
        private const val METHOD_OPEN_SETTINGS = "openBluetoothSettings"
        private const val METHOD_OPEN_PAIRING_SETTINGS = "openPairingSettings"
        private const val METHOD_CHECK_PERMISSION = "checkBluetoothPermission"
        private const val METHOD_REQUEST_ENABLE = "requestBluetoothEnable"
        private const val METHOD_REQUEST_DISABLE = "requestBluetoothDisable"
    }

    private var methodChannel: MethodChannel? = null

    private val bluetoothAdapter: BluetoothAdapter?
        get() {
            val manager = context.getSystemService(
                Context.BLUETOOTH_SERVICE
            ) as? BluetoothManager

            return manager?.adapter
        }

    /**
     * Register Flutter method channel.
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
     * Handle Flutter requests.
     */
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        try {
            when (call.method) {

                METHOD_GET_STATUS -> {
                    result.success(getBluetoothStatus())
                }

                METHOD_IS_AVAILABLE -> {
                    result.success(isBluetoothAvailable())
                }

                METHOD_IS_ENABLED -> {
                    result.success(isBluetoothEnabled())
                }

                METHOD_CHECK_PERMISSION -> {
                    result.success(hasBluetoothPermission())
                }

                METHOD_OPEN_SETTINGS -> {
                    result.success(openBluetoothSettings())
                }

                METHOD_OPEN_PAIRING_SETTINGS -> {
                    result.success(openPairingSettings())
                }

                METHOD_REQUEST_ENABLE -> {
                    result.success(requestBluetoothEnable())
                }

                METHOD_REQUEST_DISABLE -> {
                    result.success(requestBluetoothDisable())
                }

                else -> result.notImplemented()
            }

        } catch (exception: SecurityException) {
            result.error(
                "BLUETOOTH_PERMISSION_DENIED",
                exception.message ?: "Bluetooth permission denied.",
                null
            )

        } catch (exception: Exception) {
            result.error(
                "BLUETOOTH_ERROR",
                exception.message ?: "Unable to perform Bluetooth operation.",
                null
            )
        }
    }

    /**
     * Check whether the device supports Bluetooth.
     */
    private fun isBluetoothAvailable(): Boolean {
        return bluetoothAdapter != null
    }

    /**
     * Check Bluetooth permission.
     */
    private fun hasBluetoothPermission(): Boolean {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.BLUETOOTH_CONNECT
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Check whether Bluetooth is enabled.
     */
    private fun isBluetoothEnabled(): Boolean {

        val adapter = bluetoothAdapter ?: return false

        if (!hasBluetoothPermission()) {
            return false
        }

        return adapter.isEnabled
    }

    /**
     * Return complete Bluetooth status.
     */
    private fun getBluetoothStatus(): Map<String, Any?> {

        val available = isBluetoothAvailable()
        val permissionGranted = hasBluetoothPermission()

        val enabled = if (available && permissionGranted) {
            isBluetoothEnabled()
        } else {
            false
        }

        return mapOf(
            "available" to available,
            "permissionGranted" to permissionGranted,
            "enabled" to enabled,
            "requiresPermission" to (
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
                    ),
            "androidVersion" to Build.VERSION.SDK_INT
        )
    }

    /**
     * Open Android Bluetooth settings.
     */
    private fun openBluetoothSettings(): Map<String, Any?> {

        val intent = Intent(
            Settings.ACTION_BLUETOOTH_SETTINGS
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        context.startActivity(intent)

        return mapOf(
            "success" to true,
            "message" to "Bluetooth settings opened."
        )
    }

    /**
     * Open Bluetooth device pairing settings.
     */
    private fun openPairingSettings(): Map<String, Any?> {

        val intent = Intent(
            Settings.ACTION_BLUETOOTH_SETTINGS
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        context.startActivity(intent)

        return mapOf(
            "success" to true,
            "message" to "Bluetooth pairing settings opened."
        )
    }

    /**
     * Ask Android to enable Bluetooth.
     *
     * Android 12+ requires user confirmation.
     * This launches the Android system request.
     */
    private fun requestBluetoothEnable(): Map<String, Any?> {

        if (!isBluetoothAvailable()) {
            return mapOf(
                "success" to false,
                "message" to "Bluetooth is not supported on this device."
            )
        }

        if (!hasBluetoothPermission()) {
            return mapOf(
                "success" to false,
                "permissionRequired" to true,
                "message" to "Bluetooth permission is required."
            )
        }

        if (isBluetoothEnabled()) {
            return mapOf(
                "success" to true,
                "message" to "Bluetooth is already enabled."
            )
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            openBluetoothSettings()

            return mapOf(
                "success" to true,
                "requiresUserAction" to true,
                "message" to "Enable Bluetooth in Android settings."
            )
        }

        val intent = Intent(
            BluetoothAdapter.ACTION_REQUEST_ENABLE
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        context.startActivity(intent)

        return mapOf(
            "success" to true,
            "requiresUserAction" to true,
            "message" to "Bluetooth enable request opened."
        )
    }

    /**
     * Android does not permit ordinary apps to silently
     * disable Bluetooth on modern versions.
     */
    private fun requestBluetoothDisable(): Map<String, Any?> {

        if (!isBluetoothAvailable()) {
            return mapOf(
                "success" to false,
                "message" to "Bluetooth is not supported."
            )
        }

        if (!hasBluetoothPermission()) {
            return mapOf(
                "success" to false,
                "permissionRequired" to true,
                "message" to "Bluetooth permission is required."
            )
        }

        if (!isBluetoothEnabled()) {
            return mapOf(
                "success" to true,
                "message" to "Bluetooth is already disabled."
            )
        }

        openBluetoothSettings()

        return mapOf(
            "success" to true,
            "requiresUserAction" to true,
            "message" to "Turn off Bluetooth in Android settings."
        )
    }

    /**
     * Remove Flutter handler.
     */
    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }
}
