package com.example.personalassistant.kutty.communication

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.util.Log
import androidx.core.content.ContextCompat
import java.util.concurrent.Executor

class IncomingCallManager(
    context: Context
) {

    companion object {
        private const val TAG = "KuttyIncomingCall"

        const val STATE_IDLE = "idle"
        const val STATE_RINGING = "ringing"
        const val STATE_OFFHOOK = "offhook"
        const val STATE_UNKNOWN = "unknown"
    }

    private val appContext = context.applicationContext

    private val telephonyManager: TelephonyManager? =
        appContext.getSystemService(
            Context.TELEPHONY_SERVICE
        ) as? TelephonyManager

    @Volatile
    private var currentCallState = STATE_IDLE

    @Volatile
    private var incomingNumber: String? = null

    @Volatile
    private var monitoring = false

    @Volatile
    private var lastError: String? = null

    @Volatile
    var onCallStateChanged: ((CallInfo) -> Unit)? = null

    data class CallInfo(
        val state: String,
        val phoneNumber: String?,
        val isIncoming: Boolean,
        val isRinging: Boolean,
        val isOngoing: Boolean,
        val timestamp: Long
    ) {
        fun toMap(): Map<String, Any?> {
            return mapOf(
                "state" to state,
                "phoneNumber" to phoneNumber,
                "isIncoming" to isIncoming,
                "isRinging" to isRinging,
                "isOngoing" to isOngoing,
                "timestamp" to timestamp
            )
        }
    }

    // ---------------------------------------------------------
    // PHONE STATE PERMISSION
    // ---------------------------------------------------------

    fun hasPhoneStatePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // PHONE NUMBER PERMISSION
    // ---------------------------------------------------------

    /**
     * READ_CALL_LOG is sensitive and should only be requested if
     * the app genuinely needs caller-number access.
     */
    fun hasCallLogPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.READ_CALL_LOG
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // START MONITORING
    // ---------------------------------------------------------

    fun startMonitoring(): Boolean {
        if (monitoring) return true

        if (!hasPhoneStatePermission()) {
            lastError = "Phone state permission is required."
            return false
        }

        val manager = telephonyManager ?: run {
            lastError = "Telephony service is unavailable."
            return false
        }

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                startModernMonitoring(manager)
            } else {
                startLegacyMonitoring(manager)
            }

            monitoring = true
            lastError = null
            Log.d(TAG, "Incoming call monitoring started")
            true
        } catch (exception: SecurityException) {
            Log.e(TAG, "Phone state permission denied", exception)
            lastError = "Phone state permission was denied."
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to start call monitoring", exception)
            lastError = "Unable to start call monitoring."
            false
        }
    }

    // ---------------------------------------------------------
    // ANDROID 12+ MONITORING
    // ---------------------------------------------------------

    private var telephonyCallback: TelephonyCallback? = null

    /**
     * TelephonyCallback and registerTelephonyCallback are Android 12+
     * APIs. The caller also checks the SDK level before invoking this.
     */
    @androidx.annotation.RequiresApi(Build.VERSION_CODES.S)
    @SuppressLint("MissingPermission")
    private fun startModernMonitoring(manager: TelephonyManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            lastError = "Modern call monitoring is unavailable on this Android version."
            return
        }

        if (!hasPhoneStatePermission()) {
            throw SecurityException("READ_PHONE_STATE permission is required.")
        }

        val callback = object : TelephonyCallback(),
            TelephonyCallback.CallStateListener {

            override fun onCallStateChanged(state: Int) {
                handleCallState(state, null)
            }
        }

        // Context.mainExecutor is available from API 28. This method is
        // only called on API 31+, so it is safe here.
        manager.registerTelephonyCallback(
            appContext.mainExecutor,
            callback
        )

        telephonyCallback = callback
    }

    // ---------------------------------------------------------
    // LEGACY MONITORING (ANDROID 7 THROUGH ANDROID 11)
    // ---------------------------------------------------------

    @Suppress("DEPRECATION")
    @SuppressLint("MissingPermission")
    private val phoneStateListener = object : PhoneStateListener() {

        override fun onCallStateChanged(
            state: Int,
            phoneNumber: String?
        ) {
            super.onCallStateChanged(state, phoneNumber)
            handleCallState(state, phoneNumber)
        }
    }

    @Suppress("DEPRECATION")
    @SuppressLint("MissingPermission")
    private fun startLegacyMonitoring(manager: TelephonyManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            lastError = "Legacy call monitoring is not used on Android 12 and newer."
            return
        }

        if (!hasPhoneStatePermission()) {
            throw SecurityException("READ_PHONE_STATE permission is required.")
        }

        manager.listen(
            phoneStateListener,
            PhoneStateListener.LISTEN_CALL_STATE
        )
    }

    // ---------------------------------------------------------
    // HANDLE CALL STATE
    // ---------------------------------------------------------

    private fun handleCallState(
        state: Int,
        phoneNumber: String?
    ) {
        val mappedState = when (state) {
            TelephonyManager.CALL_STATE_IDLE -> STATE_IDLE
            TelephonyManager.CALL_STATE_RINGING -> STATE_RINGING
            TelephonyManager.CALL_STATE_OFFHOOK -> STATE_OFFHOOK
            else -> STATE_UNKNOWN
        }

        if (mappedState == STATE_RINGING) {
            // Modern TelephonyCallback does not provide the number.
            // Legacy callback may provide it, subject to Android privacy
            // restrictions and applicable permissions.
            incomingNumber = phoneNumber?.takeIf { it.isNotBlank() }
        }

        currentCallState = mappedState

        if (mappedState == STATE_IDLE) {
            incomingNumber = null
        }

        val callInfo = CallInfo(
            state = mappedState,
            phoneNumber = incomingNumber,
            isIncoming = mappedState == STATE_RINGING,
            isRinging = mappedState == STATE_RINGING,
            isOngoing = mappedState == STATE_OFFHOOK,
            timestamp = System.currentTimeMillis()
        )

        Log.d(TAG, "Call state changed: $mappedState")

        try {
            onCallStateChanged?.invoke(callInfo)
        } catch (exception: Exception) {
            Log.e(TAG, "Call state callback failed", exception)
        }
    }

    // ---------------------------------------------------------
    // STOP MONITORING
    // ---------------------------------------------------------

    fun stopMonitoring() {
        if (!monitoring) return

        try {
            val manager = telephonyManager

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                telephonyCallback?.let { callback ->
                    if (hasPhoneStatePermission()) {
                        manager?.unregisterTelephonyCallback(callback)
                    }
                }
                telephonyCallback = null
            } else {
                @Suppress("DEPRECATION")
                manager?.listen(
                    phoneStateListener,
                    PhoneStateListener.LISTEN_NONE
                )
            }

            monitoring = false
            Log.d(TAG, "Incoming call monitoring stopped")
        } catch (exception: SecurityException) {
            Log.e(TAG, "Permission denied while stopping call monitoring", exception)
            lastError = "Permission denied while stopping call monitoring."
            telephonyCallback = null
            monitoring = false
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to stop call monitoring", exception)
            lastError = "Unable to stop call monitoring."
            telephonyCallback = null
            monitoring = false
        }
    }

    // ---------------------------------------------------------
    // CURRENT CALL STATE
    // ---------------------------------------------------------

    fun getCurrentCallState(): String {
        return currentCallState
    }

    fun isCallRinging(): Boolean {
        return currentCallState == STATE_RINGING
    }

    fun isCallOngoing(): Boolean {
        return currentCallState == STATE_OFFHOOK
    }

    fun isCallIdle(): Boolean {
        return currentCallState == STATE_IDLE
    }

    fun getIncomingNumber(): String? {
        return incomingNumber
    }

    // ---------------------------------------------------------
    // MONITORING STATUS
    // ---------------------------------------------------------

    fun isMonitoring(): Boolean {
        return monitoring
    }

    fun getLastError(): String? {
        return lastError
    }

    // ---------------------------------------------------------
    // STATUS INFORMATION
    // ---------------------------------------------------------

    fun getCallStatus(): Map<String, Any?> {
        return mapOf(
            "monitoring" to monitoring,
            "phoneStatePermissionGranted" to hasPhoneStatePermission(),
            "callLogPermissionGranted" to hasCallLogPermission(),
            "state" to currentCallState,
            "incomingNumber" to incomingNumber,
            "isRinging" to isCallRinging(),
            "isOngoing" to isCallOngoing(),
            "lastError" to lastError
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun release() {
        stopMonitoring()
        onCallStateChanged = null
        incomingNumber = null
        currentCallState = STATE_IDLE
        lastError = null
    }
}
