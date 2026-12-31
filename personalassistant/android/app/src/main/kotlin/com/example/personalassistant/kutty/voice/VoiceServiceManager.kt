package com.example.personalassistant.kutty.voice

import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import android.content.pm.PackageManager
import android.Manifest
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Lifecycle coordinator for [VoiceForegroundService].
 *
 * IMPORTANT:
 * VoiceForegroundService is the sole owner of AudioRecorder.
 * This class must never construct, start, stop, or release an AudioRecorder.
 */
class VoiceServiceManager(context: Context) {

    companion object {
        private const val TAG = "KuttyVoiceManager"
    }

    private val appContext = context.applicationContext
    private val isServiceRequested = AtomicBoolean(false)

    @Volatile
    private var lastError: String? = null

    @Volatile
    private var notificationMessage = "Kutty is ready for voice commands."

    // Kept for source compatibility with existing callers. Audio delivery is
    // owned by VoiceForegroundService -> WakeWordManager, not this manager.
    @Deprecated("Audio is delivered directly to WakeWordManager by VoiceForegroundService.")
    var onAudioData: ((ByteArray) -> Unit)? = null

    var onServiceStarted: (() -> Unit)? = null
    var onServiceStopped: (() -> Unit)? = null
    var onRecordingStarted: (() -> Unit)? = null
    var onRecordingStopped: (() -> Unit)? = null
    var onError: ((String) -> Unit)? = null

    fun hasMicrophonePermission(): Boolean =
        ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED

    /**
     * Requests the one foreground service. Call from a permitted,
     * user-initiated/visible context after permissions have been granted.
     */
    @Synchronized
    fun startVoiceService(): Boolean {
        if (isServiceRunning()) {
            isServiceRequested.set(true)
            lastError = null
            return true
        }

        if (!hasMicrophonePermission()) {
            return reportError("Microphone permission has not been granted.")
        }

        return try {
            val started = VoiceForegroundService.start(appContext)
            if (!started) {
                reportError("Unable to start Kutty background voice service.")
            } else {
                isServiceRequested.set(true)
                lastError = null
                true
            }
        } catch (exception: Exception) {
            Log.e(TAG, "Service start failed.", exception)
            reportError(exception.message ?: "Unable to start voice service.")
        }
    }

    /**
     * Stops the foreground service. The service itself releases its recorder.
     */
    @Synchronized
    fun stopVoiceService(): Boolean {
        return try {
            isServiceRequested.set(false)
            val stopped = VoiceForegroundService.stop(appContext)
            if (stopped) lastError = null
            stopped
        } catch (exception: Exception) {
            Log.e(TAG, "Service stop failed.", exception)
            reportError(exception.message ?: "Unable to stop voice service.")
        }
    }

    /**
     * Attempts recovery only when this manager previously requested the
     * service. Android may reject foreground-service starts from background.
     */
    @Synchronized
    fun recoverVoiceService(): Boolean {
        if (!isServiceRequested.get()) {
            return reportError("Voice service was not previously requested.")
        }
        if (!hasMicrophonePermission()) {
            return reportError("Microphone permission has not been granted.")
        }
        if (isServiceRunning()) {
            lastError = null
            return true
        }

        Log.w(TAG, "Requested voice service is not running; attempting recovery.")
        return startVoiceService()
    }

    /**
     * Compatibility method only.
     *
     * It does NOT start another AudioRecorder. Recording starts automatically
     * inside VoiceForegroundService after WakeWordManager is registered and
     * listening. A false result means the service's microphone path is not
     * currently active.
     */
    @Deprecated("VoiceForegroundService exclusively owns microphone recording.")
    fun startRecording(): Boolean {
        if (!hasMicrophonePermission()) {
            return reportError("Microphone permission has not been granted.")
        }
        if (!isServiceRunning()) {
            return reportError("Start the foreground voice service first.")
        }

        val health = getForegroundAudioHealth()
        val active = health["microphoneRecording"] == true &&
                health["wakeWordEnabled"] == true

        if (!active) {
            return reportError(
                "The foreground service microphone is not connected to WakeWordManager."
            )
        }

        lastError = null
        return true
    }

    /**
     * Does not stop the microphone: doing so would interrupt the shared
     * WakeWordManager pipeline. Use stopVoiceService() to stop capture.
     */
    @Deprecated("Use stopVoiceService() to stop the service-owned microphone.")
    fun stopRecording(): Boolean {
        Log.d(TAG, "Ignoring legacy stopRecording(); microphone belongs to VoiceForegroundService.")
        return true
    }

    fun isServiceRunning(): Boolean = VoiceForegroundService.isRunning()

    /** True when the service-owned recorder is actually recording. */
    fun isRecording(): Boolean =
        getForegroundAudioHealth()["microphoneRecording"] == true

    fun isServiceRequested(): Boolean = isServiceRequested.get()

    private fun getForegroundAudioHealth(): Map<String, Any?> {
        // Read only the service's published state. Do not create another
        // recorder or inspect private service internals.
        val enabled = VoiceForegroundService.isWakeWordEnabled()
        return mapOf(
            "microphoneRecording" to enabled,
            "wakeWordEnabled" to enabled,
            "pcmChunksForwarded" to VoiceForegroundService.getPcmChunksForwarded(),
            "lastPcmAtMillis" to VoiceForegroundService.getLastPcmAtMillis()
        )
    }

    fun getServiceStatus(): Map<String, Any?> {
        val health = getForegroundAudioHealth()
        return mapOf(
            "serviceRunning" to isServiceRunning(),
            "serviceRequested" to isServiceRequested(),
            "recording" to isRecording(),
            "audioRecorderOwnedByManager" to false,
            "microphoneOwnedBy" to "VoiceForegroundService",
            "wakeWordEnabled" to (health["wakeWordEnabled"] == true),
            "pcmChunksForwarded" to (health["pcmChunksForwarded"] ?: 0L),
            "microphonePermission" to hasMicrophonePermission(),
            "notificationMessage" to notificationMessage,
            "lastError" to lastError
        )
    }

    fun updateNotification(message: String): Boolean {
        if (message.isBlank() || !isServiceRunning()) return false

        return try {
            notificationMessage = message
            val intent = Intent(
                appContext,
                VoiceForegroundService::class.java
            ).apply {
                action = VoiceForegroundService.ACTION_UPDATE_NOTIFICATION
                putExtra(
                    VoiceForegroundService.EXTRA_NOTIFICATION_TEXT,
                    message
                )
            }

            // The service is already running; use startService for a command
            // to the existing service rather than requesting another FGS start.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                appContext.startService(intent)
            } else {
                appContext.startService(intent)
            }
            true
        } catch (exception: Exception) {
            Log.e(TAG, "Notification update failed.", exception)
            reportError(exception.message ?: "Unable to update notification.")
        }
    }

    /**
     * Legacy callback setter intentionally does not attach a second consumer.
     * Register WakeWordManager through VoiceForegroundService.setWakeWordManager.
     */
    @Deprecated("Register WakeWordManager with VoiceForegroundService.setWakeWordManager().")
    fun setAudioDataListener(listener: ((ByteArray) -> Unit)?) {
        onAudioData = listener
        if (listener != null) {
            Log.w(
                TAG,
                "Legacy audio listener stored but not attached; use WakeWordManager registration."
            )
        }
    }

    private fun reportError(message: String): Boolean {
        lastError = message
        Log.e(TAG, message)
        try {
            onError?.invoke(message)
        } catch (exception: Exception) {
            Log.e(TAG, "Error callback failed.", exception)
        }
        return false
    }

    fun getLastError(): String? = lastError

    /**
     * Releases this coordinator's callbacks/state only.
     * The service is stopped only when explicitly requested by release().
     */
    @Synchronized
    fun release() {
        if (isServiceRunning() || isServiceRequested()) {
            stopVoiceService()
        }

        onServiceStarted = null
        onServiceStopped = null
        onRecordingStarted = null
        onRecordingStopped = null
        onAudioData = null
        onError = null
    }
}
