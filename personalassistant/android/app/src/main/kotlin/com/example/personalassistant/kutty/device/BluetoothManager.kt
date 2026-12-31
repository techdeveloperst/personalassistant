package com.example.personalassistant.kutty.device

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager as AndroidBluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat

class BluetoothManager(
    private val context: Context
) {

    companion object {
        private const val TAG = "KuttyBluetoothManager"
    }

    private val androidBluetoothManager: AndroidBluetoothManager? =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as? AndroidBluetoothManager

    private val bluetoothAdapter: BluetoothAdapter?
        get() = androidBluetoothManager?.adapter

    // ---------------------------------------------------------
    // BLUETOOTH AVAILABILITY
    // ---------------------------------------------------------

    fun isBluetoothSupported(): Boolean {
        return bluetoothAdapter != null
    }

    @SuppressLint("MissingPermission")
    fun isBluetoothEnabled(): Boolean {
        if (!hasBluetoothConnectPermission()) {
            return false
        }

        return try {
            bluetoothAdapter?.isEnabled == true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    fun getBluetoothStatus(): Map<String, Any?> {
        val supported = isBluetoothSupported()
        val permissionGranted = hasBluetoothConnectPermission()

        val enabled = if (supported && permissionGranted) {
            isBluetoothEnabled()
        } else {
            false
        }

        return mapOf(
            "supported" to supported,
            "permissionGranted" to permissionGranted,
            "enabled" to enabled,
            "adapterAvailable" to (bluetoothAdapter != null),
            "androidVersion" to Build.VERSION.SDK_INT,
            "requiresRuntimePermission" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
        )
    }

    // ---------------------------------------------------------
    // PERMISSIONS
    // ---------------------------------------------------------

    fun hasBluetoothConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun hasBluetoothScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.BLUETOOTH_SCAN
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun hasRequiredBluetoothPermissions(): Boolean {
        return hasBluetoothConnectPermission()
    }

    // ---------------------------------------------------------
    // BLUETOOTH NAME
    // ---------------------------------------------------------

    @SuppressLint("MissingPermission")
    fun getBluetoothName(): String? {
        if (!hasBluetoothConnectPermission()) {
            return null
        }

        return try {
            bluetoothAdapter?.name
        } catch (_: SecurityException) {
            null
        } catch (_: Exception) {
            null
        }
    }

    // ---------------------------------------------------------
    // BLUETOOTH ADDRESS
    // ---------------------------------------------------------

    /**
     * The adapter's hardware MAC address is restricted by Android
     * (LOCAL_MAC_ADDRESS is not available to ordinary applications).
     *
     * Keep this method for compatibility with existing callers, but
     * return null rather than attempting to read BluetoothAdapter.address
     * or returning a fabricated address.
     */
    @Deprecated(
        message = "The local Bluetooth adapter MAC address is not available to ordinary apps."
    )
    fun getBluetoothAddress(): String? {
        return null
    }

    // ---------------------------------------------------------
    // PAIRED DEVICES
    // ---------------------------------------------------------

    @SuppressLint("MissingPermission")
    fun getPairedDevices(): List<Map<String, Any?>> {
        if (!isBluetoothSupported() || !hasBluetoothConnectPermission()) {
            return emptyList()
        }

        return try {
            val devices = bluetoothAdapter?.bondedDevices ?: return emptyList()

            devices.map { device ->
                mapOf(
                    "name" to getDeviceName(device),
                    "address" to getDeviceAddress(device),
                    "bondState" to getBondState(device.bondState),
                    "type" to getDeviceType(device.type),
                    "isConnected" to isDeviceConnected(device)
                )
            }
        } catch (_: SecurityException) {
            emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    @SuppressLint("MissingPermission")
    private fun getDeviceName(device: BluetoothDevice): String {
        return try {
            device.name ?: "Unknown device"
        } catch (_: SecurityException) {
            "Unknown device"
        } catch (_: Exception) {
            "Unknown device"
        }
    }

    /**
     * This is the address of a paired remote device, not the local
     * Bluetooth adapter address. Android requires BLUETOOTH_CONNECT
     * on Android 12 and newer.
     */
    @SuppressLint("MissingPermission")
    private fun getDeviceAddress(device: BluetoothDevice): String {
        if (!hasBluetoothConnectPermission()) {
            return ""
        }

        return try {
            device.address ?: ""
        } catch (_: SecurityException) {
            ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun getBondState(state: Int): String {
        return when (state) {
            BluetoothDevice.BOND_BONDED -> "bonded"
            BluetoothDevice.BOND_BONDING -> "bonding"
            BluetoothDevice.BOND_NONE -> "not_paired"
            else -> "unknown"
        }
    }

    private fun getDeviceType(type: Int): String {
        return when (type) {
            BluetoothDevice.DEVICE_TYPE_CLASSIC -> "classic"
            BluetoothDevice.DEVICE_TYPE_LE -> "low_energy"
            BluetoothDevice.DEVICE_TYPE_DUAL -> "dual"
            BluetoothDevice.DEVICE_TYPE_UNKNOWN -> "unknown"
            else -> "unknown"
        }
    }

    /**
     * Android does not provide a universal connection-state query
     * for every Bluetooth profile through BluetoothDevice.
     *
     * Do not report a device as connected based only on its paired state.
     */
    private fun isDeviceConnected(@Suppress("UNUSED_PARAMETER") device: BluetoothDevice): Boolean {
        return false
    }

    // ---------------------------------------------------------
    // FIND PAIRED DEVICE
    // ---------------------------------------------------------

    fun findPairedDevice(deviceName: String): Map<String, Any?>? {
        if (deviceName.isBlank()) {
            return null
        }

        val requestedName = deviceName.trim()
        return getPairedDevices().firstOrNull { device ->
            val name = device["name"] as? String ?: ""
            name.equals(requestedName, ignoreCase = true)
        }
    }

    // ---------------------------------------------------------
    // BLUETOOTH SETTINGS
    // ---------------------------------------------------------

    fun openBluetoothSettings(): Boolean {
        return openSettings(Settings.ACTION_BLUETOOTH_SETTINGS)
    }

    fun openWirelessSettings(): Boolean {
        return openSettings(Settings.ACTION_WIRELESS_SETTINGS)
    }

    fun openGeneralSettings(): Boolean {
        return openSettings(Settings.ACTION_SETTINGS)
    }

    private fun openSettings(action: String): Boolean {
        return try {
            val intent = Intent(action).apply {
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
    // REQUEST ENABLE BLUETOOTH
    // ---------------------------------------------------------

    /**
     * Opens Android Bluetooth settings. The user must enable Bluetooth
     * manually; this method does not silently turn Bluetooth on.
     */
    fun requestEnableBluetooth(): Boolean {
        return openBluetoothSettings()
    }

    // ---------------------------------------------------------
    // DEVICE CAPABILITY
    // ---------------------------------------------------------

    fun getBluetoothCapabilities(): Map<String, Any> {
        return mapOf(
            "bluetoothSupported" to isBluetoothSupported(),
            "connectPermission" to hasBluetoothConnectPermission(),
            "scanPermission" to hasBluetoothScanPermission(),
            "supportsBle" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_BLUETOOTH_LE
            ),
            "supportsClassicBluetooth" to context.packageManager.hasSystemFeature(
                PackageManager.FEATURE_BLUETOOTH
            )
        )
    }

    // ---------------------------------------------------------
    // ERROR / VALIDATION
    // ---------------------------------------------------------

    fun getPermissionMessage(): String? {
        if (!isBluetoothSupported()) {
            return "This device does not support Bluetooth."
        }

        if (!hasBluetoothConnectPermission()) {
            return "Bluetooth permission is required."
        }

        return null
    }
}
