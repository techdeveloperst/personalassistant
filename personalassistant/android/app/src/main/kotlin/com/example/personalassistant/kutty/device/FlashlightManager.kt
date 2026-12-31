
package com.example.personalassistant.kutty.device

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager as AndroidCameraManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat

class FlashlightManager(
    private val context: Context
) {

    companion object {
        private const val TAG = "KuttyFlashlight"
    }

    private val cameraManager: AndroidCameraManager? =
        context.getSystemService(Context.CAMERA_SERVICE)
                as? AndroidCameraManager

    @Volatile
    private var flashlightEnabled = false

    @Volatile
    private var lastError: String? = null

    @Volatile
    private var selectedCameraId: String? = null

    // ---------------------------------------------------------
    // CAMERA PERMISSION
    // ---------------------------------------------------------

    fun hasCameraPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // FLASHLIGHT AVAILABILITY
    // ---------------------------------------------------------

    fun isFlashlightAvailable(): Boolean {

        val manager = cameraManager ?: return false

        return try {
            manager.cameraIdList.any { cameraId ->
                val characteristics =
                    manager.getCameraCharacteristics(cameraId)

                characteristics.get(
                    CameraCharacteristics.FLASH_INFO_AVAILABLE
                ) == true
            }
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to check flashlight availability", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // FIND FLASHLIGHT CAMERA
    // ---------------------------------------------------------

    private fun findFlashlightCamera(): String? {

        val manager = cameraManager ?: return null

        return try {

            manager.cameraIdList.firstOrNull { cameraId ->

                val characteristics =
                    manager.getCameraCharacteristics(cameraId)

                characteristics.get(
                    CameraCharacteristics.FLASH_INFO_AVAILABLE
                ) == true
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to find flashlight camera", exception)
            null
        }
    }

    // ---------------------------------------------------------
    // TURN FLASHLIGHT ON
    // ---------------------------------------------------------

    fun turnOn(): Boolean {

        if (!hasCameraPermission()) {
            return reportError(
                "Camera permission is required to use the flashlight."
            )
        }

        val manager = cameraManager
            ?: return reportError("Camera service is unavailable.")

        if (!isFlashlightAvailable()) {
            return reportError(
                "This device does not have a supported flashlight."
            )
        }

        return try {

            val cameraId = findFlashlightCamera()
                ?: return reportError(
                    "Unable to find a flashlight camera."
                )

            manager.setTorchMode(cameraId, true)

            selectedCameraId = cameraId
            flashlightEnabled = true
            lastError = null

            Log.d(TAG, "Flashlight turned ON")

            true

        } catch (exception: SecurityException) {

            reportError("Camera permission was denied.")

        } catch (exception: CameraAccessException) {

            Log.e(TAG, "Camera access failed", exception)

            reportError(
                "Camera is currently unavailable. Another app may be using it."
            )

        } catch (exception: IllegalArgumentException) {

            Log.e(TAG, "Invalid camera ID", exception)

            reportError("Flashlight camera is unavailable.")

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to turn flashlight on", exception)

            reportError("Unable to turn on the flashlight.")
        }
    }

    // ---------------------------------------------------------
    // TURN FLASHLIGHT OFF
    // ---------------------------------------------------------

    fun turnOff(): Boolean {

        val manager = cameraManager
            ?: return reportError("Camera service is unavailable.")

        val cameraId = selectedCameraId
            ?: findFlashlightCamera()
            ?: return reportError(
                "Unable to find a flashlight camera."
            )

        return try {

            manager.setTorchMode(cameraId, false)

            flashlightEnabled = false
            selectedCameraId = cameraId
            lastError = null

            Log.d(TAG, "Flashlight turned OFF")

            true

        } catch (exception: SecurityException) {

            reportError("Camera permission was denied.")

        } catch (exception: CameraAccessException) {

            Log.e(TAG, "Camera access failed", exception)

            reportError(
                "Unable to access the flashlight. Camera may be in use."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to turn flashlight off", exception)

            reportError("Unable to turn off the flashlight.")
        }
    }

    // ---------------------------------------------------------
    // TOGGLE FLASHLIGHT
    // ---------------------------------------------------------

    fun toggle(): Boolean {

        return if (isFlashlightOn()) {
            turnOff()
        } else {
            turnOn()
        }
    }

    // ---------------------------------------------------------
    // SET FLASHLIGHT STATE
    // ---------------------------------------------------------

    fun setFlashlight(enabled: Boolean): Boolean {

        return if (enabled) {
            turnOn()
        } else {
            turnOff()
        }
    }

    // ---------------------------------------------------------
    // FLASHLIGHT STATUS
    // ---------------------------------------------------------

    /**
     * This is the last state requested by this manager.
     * It is not a guaranteed hardware-state query.
     */
    fun isFlashlightOn(): Boolean {
        return flashlightEnabled
    }

    fun getFlashlightStatus(): Map<String, Any?> {

        return mapOf(
            "available" to isFlashlightAvailable(),
            "enabled" to flashlightEnabled,
            "cameraPermissionGranted" to hasCameraPermission(),
            "lastError" to lastError
        )
    }

    // ---------------------------------------------------------
    // CAMERA TORCH CALLBACK
    // ---------------------------------------------------------

    /**
     * Call this if another app or Android changes torch state.
     *
     * Registering a callback is optional. It helps keep the
     * manager's cached state synchronized.
     */
    private val torchCallback =
        object : AndroidCameraManager.TorchCallback() {

            override fun onTorchModeChanged(
                cameraId: String,
                enabled: Boolean
            ) {
                if (cameraId == selectedCameraId) {
                    flashlightEnabled = enabled
                }
            }

            override fun onTorchModeUnavailable(cameraId: String) {
                if (cameraId == selectedCameraId) {
                    flashlightEnabled = false
                    lastError = "Flashlight is temporarily unavailable."
                }
            }
        }

    private var callbackRegistered = false

    fun registerTorchCallback(): Boolean {

        val manager = cameraManager ?: return false

        if (callbackRegistered) return true

        return try {

            manager.registerTorchCallback(
                torchCallback,
                null
            )

            callbackRegistered = true

            true

        } catch (exception: Exception) {

            Log.e(TAG, "Torch callback registration failed", exception)
            false
        }
    }

    fun unregisterTorchCallback() {

        if (!callbackRegistered) return

        try {
            cameraManager?.unregisterTorchCallback(torchCallback)
        } catch (exception: Exception) {
            Log.e(TAG, "Torch callback cleanup failed", exception)
        }

        callbackRegistered = false
    }

    // ---------------------------------------------------------
    // ERROR HANDLING
    // ---------------------------------------------------------

    private fun reportError(message: String): Boolean {

        lastError = message

        Log.e(TAG, message)

        return false
    }

    fun getLastError(): String? {
        return lastError
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun release() {

        try {
            if (flashlightEnabled) {
                turnOff()
            }
        } finally {
            unregisterTorchCallback()
            selectedCameraId = null
            flashlightEnabled = false
        }
    }
}
