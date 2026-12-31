package com.example.personalassistant.kutty.voice

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Owns the microphone while the app's background wake-word feature is enabled.
 *
 * Audio path:
 * AudioRecord -> AudioRecorder -> dispatchPcmToManager()
 * -> WakeWordManager.processAudio()
 * -> Sherpa custom wake-phrase detection.
 *
 * Speaker verification is not required for wake-word activation.
 *
 * Audio format required by WakeWordManager:
 * 16,000 Hz, mono, signed PCM16 little-endian.
 *
 * SpeechRecognizer is intentionally not started here. It would compete with
 * AudioRecord for microphone access. The same PCM stream is used by Sherpa
 * to detect the configured wake phrase.
 */
class VoiceForegroundService : Service() {

    companion object {
        private const val TAG = "KuttyVoiceService"
        private const val CHANNEL_ID = "kutty_voice_service"
        private const val CHANNEL_NAME = "Kutty Voice Assistant"
        private const val NOTIFICATION_ID = 7001
        private const val HEALTH_MONITOR_INTERVAL_MS = 10_000L
        private const val PCM_STALL_TIMEOUT_MS = 30_000L

        const val ACTION_START_VOICE_SERVICE =
            "com.example.personalassistant.kutty.START_VOICE_SERVICE"
        const val ACTION_STOP_VOICE_SERVICE =
            "com.example.personalassistant.kutty.STOP_VOICE_SERVICE"
        const val ACTION_UPDATE_NOTIFICATION =
            "com.example.personalassistant.kutty.UPDATE_VOICE_NOTIFICATION"

        const val EXTRA_NOTIFICATION_TEXT = "notification_text"
        const val EXTRA_WAKE_PHRASE = "wake_phrase"
        const val EXTRA_ASSISTANT_NAME = "assistant_name"

        private val running = AtomicBoolean(false)
        private val wakeWordEnabled = AtomicBoolean(false)
        private val pcmChunksForwarded = AtomicLong(0L)
        private val pcmBytesForwarded = AtomicLong(0L)
        private val lastPcmAtMillis = AtomicLong(0L)
        private val pcmDeliveryFailures = AtomicLong(0L)
        private val recorderStartFailures = AtomicLong(0L)

        @Volatile private var lastServiceStopReason = ""
        @Volatile private var lastServiceStopAtMillis = 0L
        @Volatile private var lastServiceStartFailure = ""
        @Volatile private var serviceInstance: VoiceForegroundService? = null

        private val stopCallbackLock = Any()
        private val pendingStopCallbacks = mutableListOf<(Boolean) -> Unit>()

        @Volatile
        private var registeredWakeWordManager: WakeWordManager? = null

        // Retained for source compatibility with older VoiceChannel versions.
        // New code should register WakeWordManager directly.
        @Volatile
        private var legacyAudioConsumer: ((ByteArray) -> Unit)? = null

        // Retained as compatibility state only. This service no longer starts
        // SpeechRecognizer because AudioRecorder is the sole microphone owner.
        @Volatile
        private var backgroundSpeechResultConsumer: ((String) -> Unit)? = null

        @Volatile
        private var backgroundSpeechStateConsumer: ((String, Boolean) -> Unit)? = null

        @Volatile
        private var configuredLanguageTag: String =
            Locale.getDefault().toLanguageTag()

        @Volatile
        private var configuredOfflineOnly = true

        private fun completePendingStopCallbacks(success: Boolean) {
            val callbacks = synchronized(stopCallbackLock) {
                pendingStopCallbacks.toList().also { pendingStopCallbacks.clear() }
            }
            callbacks.forEach { callback ->
                try {
                    callback(success)
                } catch (exception: Exception) {
                    Log.e(TAG, "Stop completion callback failed.", exception)
                }
            }
        }

        @Synchronized
        fun setWakeWordManager(manager: WakeWordManager?) {
            registeredWakeWordManager = manager
            legacyAudioConsumer = null
            Log.d(TAG, "WakeWordManager registration updated: ${manager != null}")
            Handler(Looper.getMainLooper()).post {
                serviceInstance?.refreshWakeWordAudioConnection()
            }
        }

        /**
         * Compatibility callback for older integrations.
         * Prefer setWakeWordManager() so the manager receives the continuous
         * PCM stream and performs custom wake-phrase detection.
         */
        @Synchronized
        fun setWakeWordAudioConsumer(consumer: ((ByteArray) -> Unit)?) {
            if (consumer != null) registeredWakeWordManager = null
            legacyAudioConsumer = consumer
            Handler(Looper.getMainLooper()).post {
                serviceInstance?.refreshWakeWordAudioConnection()
            }
        }

        @Deprecated("Register WakeWordManager with setWakeWordManager().")
        @Synchronized
        fun setWakeWordEngine(engine: WakeWordEngine?) {
            if (engine != null) {
                Log.w(
                    TAG,
                    "Raw WakeWordEngine registration is ignored. Register WakeWordManager."
                )
            }
        }

        /**
         * Speech transcript callbacks are retained only to avoid breaking
         * existing VoiceChannel source references. They are not used for
         * wake-word activation in the continuous PCM wake-phrase pipeline.
         */
        @Deprecated("Use WakeWordManager and the PCM wake-word pipeline.")
        @Synchronized
        fun setBackgroundSpeechResultConsumer(consumer: ((String) -> Unit)?) {
            backgroundSpeechResultConsumer = consumer
            if (consumer != null) {
                Log.w(TAG, "Speech transcript consumer registered but not used by PCM wake-word service.")
            }
        }

        @Deprecated("Use WakeWordManager listening callbacks.")
        @Synchronized
        fun setBackgroundSpeechStateConsumer(
            consumer: ((String, Boolean) -> Unit)?
        ) {
            backgroundSpeechStateConsumer = consumer
        }

        @Deprecated("SpeechRecognizer is not used by the continuous PCM wake-word service.")
        fun configureBackgroundRecognition(
            languageTag: String,
            offlineOnly: Boolean
        ) {
            if (languageTag.isNotBlank()) configuredLanguageTag = languageTag
            configuredOfflineOnly = offlineOnly
            Log.d(
                TAG,
                "Speech recognition settings retained for compatibility only: " +
                        "language=$configuredLanguageTag, offlineOnly=$configuredOfflineOnly"
            )
        }

        private fun isWakeWordConsumerListening(): Boolean {
            val manager = registeredWakeWordManager
            if (manager != null) {
                return try {
                    val status = manager.getStatus()
                    status["initialized"] == true &&
                            status["listening"] == true &&
                            status["activationEnabled"] == true
                } catch (exception: Exception) {
                    Log.w(TAG, "Unable to read WakeWordManager state.", exception)
                    false
                }
            }
            // Legacy consumers have no detector-state API; registration is the
            // only available compatibility signal.
            return legacyAudioConsumer != null
        }

        private fun dispatchPcmToManager(pcmData: ByteArray): Boolean {
            val manager = registeredWakeWordManager
            if (manager != null) {
                manager.processAudio(pcmData)
                // Keep the public service state aligned with the detector state;
                // registration alone does not mean Sherpa is actively listening.
                wakeWordEnabled.set(isWakeWordConsumerListening())
                val count = pcmChunksForwarded.incrementAndGet()
                pcmBytesForwarded.addAndGet(pcmData.size.toLong())
                lastPcmAtMillis.set(SystemClockCompat.elapsedRealtime())

                if (count == 1L || count % 100L == 0L) {
                    Log.d(
                        TAG,
                        "PCM delivered to WakeWordManager: chunks=$count, " +
                                "bytes=${pcmBytesForwarded.get()}, lastBytes=${pcmData.size}"
                    )
                }
                return true
            }

            val consumer = legacyAudioConsumer ?: return false
            try {
                consumer.invoke(pcmData)
                pcmChunksForwarded.incrementAndGet()
                pcmBytesForwarded.addAndGet(pcmData.size.toLong())
                lastPcmAtMillis.set(SystemClockCompat.elapsedRealtime())
                return true
            } catch (error: LinkageError) {
                pcmDeliveryFailures.incrementAndGet()
                val message =
                    "Native wake-word runtime failure: " +
                            (error.message ?: error.javaClass.simpleName)
                serviceInstance?.let { service ->
                    service.lastRecorderError = message
                }
                wakeWordEnabled.set(false)
                Log.e(TAG, message, error)
                return false
            } catch (exception: Exception) {
                pcmDeliveryFailures.incrementAndGet()
                val message =
                    exception.message ?: "Legacy PCM consumer failed."
                serviceInstance?.let { service ->
                    service.lastRecorderError = message
                }
                Log.e(TAG, message, exception)
                return false
            }
        }

        fun isRunning(): Boolean = running.get()
        fun isWakeWordEnabled(): Boolean = wakeWordEnabled.get()
        fun getPcmChunksForwarded(): Long = pcmChunksForwarded.get()
        fun getLastPcmAtMillis(): Long = lastPcmAtMillis.get()

        fun getAudioHealthStatusSnapshot(): Map<String, Any> =
            serviceInstance?.getAudioHealthStatus() ?: mapOf(
                "serviceRunning" to false,
                "foregroundStarted" to false,
                "microphoneRecording" to false,
                "continuousListening" to false,
                "recognitionListening" to false,
                "detectorReady" to false,
                "wakeWordEnabled" to false,
                "pcmChunksForwarded" to pcmChunksForwarded.get(),
                "pcmBytesForwarded" to pcmBytesForwarded.get(),
                "pcmDeliveryFailures" to pcmDeliveryFailures.get(),
                "recorderStartFailures" to recorderStartFailures.get(),
                "lastPcmAtMillis" to lastPcmAtMillis.get(),
                "lastServiceStopReason" to lastServiceStopReason,
                "lastServiceStopAtMillis" to lastServiceStopAtMillis,
                "lastServiceStartFailure" to lastServiceStartFailure
            )

        fun start(context: Context): Boolean {
            if (!hasMicrophonePermission(context)) {
                Log.e(TAG, "Microphone permission is not granted.")
                return false
            }

            return try {
                val intent = Intent(context, VoiceForegroundService::class.java).apply {
                    action = ACTION_START_VOICE_SERVICE
                }
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (exception: Exception) {
                Log.e(TAG, "Unable to start voice service.", exception)
                false
            }
        }

        fun stop(context: Context): Boolean {
            return try {
                val intent = Intent(context, VoiceForegroundService::class.java).apply {
                    action = ACTION_STOP_VOICE_SERVICE
                }
                context.startService(intent)
                true
            } catch (exception: Exception) {
                Log.e(TAG, "Unable to stop voice service.", exception)
                false
            }
        }

        fun stop(
            context: Context,
            onStopped: (Boolean) -> Unit
        ): Boolean {
            synchronized(stopCallbackLock) {
                pendingStopCallbacks.add(onStopped)
            }

            val accepted = stop(context)
            if (!accepted) {
                synchronized(stopCallbackLock) {
                    pendingStopCallbacks.remove(onStopped)
                }
                Handler(Looper.getMainLooper()).post { onStopped(false) }
            }
            return accepted
        }

        private fun hasMicrophonePermission(context: Context): Boolean =
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.RECORD_AUDIO
            ) == PackageManager.PERMISSION_GRANTED
    }

    private val recorderLock = Any()
    // Prevent the health monitor and AudioRecorder error callback from starting
    // overlapping microphone recovery attempts.
    private val recoveryInProgress = AtomicBoolean(false)
    @Volatile private var audioRecorder: AudioRecorder? = null
    @Volatile private var isForegroundStarted = false
    @Volatile private var notificationText = "Kutty voice service is ready."
    @Volatile private var assistantName = "Kutty"
    @Volatile private var wakePhrase = "Hey Kutty"
    @Volatile private var lastRecorderError = ""
    @Volatile private var recorderStartedAtMillis = 0L
    @Volatile private var monitorScheduled = false

    private var notificationManager: NotificationManager? = null
    private val serviceHandler = Handler(Looper.getMainLooper())

    private val healthMonitor = object : Runnable {
        override fun run() {
            monitorScheduled = false
            if (!running.get() || !isForegroundStarted) return

            val recorderActive = synchronized(recorderLock) {
                audioRecorder?.isRecording() == true
            }
            val detectorListening = isWakeWordConsumerListening()
            val lastPcmAt = lastPcmAtMillis.get()
            val now = SystemClockCompat.elapsedRealtime()
            val pcmStalled = detectorListening &&
                    recorderActive &&
                    lastPcmAt > 0L &&
                    now - lastPcmAt > PCM_STALL_TIMEOUT_MS

            wakeWordEnabled.set(recorderActive && detectorListening && !pcmStalled)

            if (!recorderActive || pcmStalled) {
                notificationText = if (pcmStalled) {
                    "Audio stream stalled. Restarting Kutty microphone..."
                } else {
                    "Microphone capture is not active. Restarting Kutty audio..."
                }
                updateNotification()
                Log.w(
                    TAG,
                    "Audio capture health check failed: recorderActive=$recorderActive, " +
                            "detectorListening=$detectorListening, pcmStalled=$pcmStalled, " +
                            "lastPcmAt=$lastPcmAt"
                )
                recoverMicrophoneCapture()
            } else {
                notificationText = if (detectorListening) {
                    "$assistantName is listening for \"$wakePhrase\"."
                } else {
                    "Microphone is active; wake-word detector is paused or starting."
                }
                updateNotification()
            }

            scheduleHealthMonitor()
        }
    }

    override fun onCreate() {
        super.onCreate()
        serviceInstance = this
        notificationManager =
            getSystemService(NOTIFICATION_SERVICE) as? NotificationManager
        createNotificationChannel()
        Log.d(TAG, "Voice foreground service created.")
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int {
        when (intent?.action) {
            ACTION_STOP_VOICE_SERVICE -> {
                stopVoiceService()
                return START_NOT_STICKY
            }

            ACTION_UPDATE_NOTIFICATION -> {
                notificationText = intent.getStringExtra(EXTRA_NOTIFICATION_TEXT)
                    ?.takeIf { it.isNotBlank() } ?: notificationText
                updateNotification()
                return START_NOT_STICKY
            }

            ACTION_START_VOICE_SERVICE, null -> {
                intent?.getStringExtra(EXTRA_ASSISTANT_NAME)
                    ?.takeIf { it.isNotBlank() }
                    ?.let { assistantName = it }

                intent?.getStringExtra(EXTRA_WAKE_PHRASE)
                    ?.takeIf { it.isNotBlank() }
                    ?.let { wakePhrase = it }

                startVoiceService()
            }

            else -> Log.w(TAG, "Unknown service action: ${intent.action}")
        }
        return START_NOT_STICKY
    }

    private fun startVoiceService() {
        if (running.get() && isForegroundStarted) {
            if (synchronized(recorderLock) { audioRecorder?.isRecording() != true }) {
                recoverMicrophoneCapture()
            }
            scheduleHealthMonitor()
            return
        }

        if (!hasMicrophonePermission()) {
            handleStartupFailure("RECORD_AUDIO permission is not granted.")
            return
        }

        try {
            startForegroundCompat(createNotification())
            lastServiceStartFailure = ""
            lastServiceStopReason = ""
            lastServiceStopAtMillis = 0L
            lastRecorderError = ""
            isForegroundStarted = true
            running.set(true)

            notificationText = "Starting microphone capture..."
            updateNotification()

            if (!startMicrophoneCapture()) {
                handleStartupFailure(
                    lastRecorderError.ifBlank {
                        "Unable to start microphone capture."
                    }
                )
                return
            }

            scheduleHealthMonitor()
        } catch (exception: SecurityException) {
            Log.e(TAG, "Foreground microphone permission error.", exception)
            handleStartupFailure("Microphone permission error.")
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to start voice service.", exception)
            handleStartupFailure(
                exception.message ?: "Unable to start voice service."
            )
        }
    }

    /**
     * Creates exactly one AudioRecorder. Its onAudioData callback is synchronous:
     * each PCM chunk is immediately forwarded to the registered WakeWordManager.
     * This recorder remains the sole microphone owner while background listening
     * is enabled; the service does not create a second recorder for recognition.
     */
    @Synchronized
    private fun startMicrophoneCapture(): Boolean {
        if (!running.get() || !isForegroundStarted) return false
        if (!hasMicrophonePermission()) {
            lastRecorderError = "Microphone permission is not granted."
            return false
        }

        synchronized(recorderLock) {
            val existing = audioRecorder
            if (existing?.isRecording() == true) {
                wakeWordEnabled.set(isWakeWordConsumerListening())
                return true
            }

            if (existing != null) {
                // Do not create a second AudioRecord while the previous recorder
                // may still own the microphone. A failed release must abort this
                // start attempt and leave the reference available for cleanup.
                val previousReleased = try {
                    existing.onAudioData = null
                    existing.onError = null
                    existing.release()
                } catch (exception: Exception) {
                    lastRecorderError =
                        exception.message ?: "Previous AudioRecorder release failed."
                    Log.e(TAG, "Previous AudioRecorder release failed.", exception)
                    false
                }

                if (!previousReleased) {
                    lastRecorderError = lastRecorderError.ifBlank {
                        "Previous microphone recorder could not be released."
                    }
                    Log.e(TAG, lastRecorderError)
                    wakeWordEnabled.set(false)
                    return false
                }

                if (audioRecorder === existing) audioRecorder = null
            }

            val recorder = try {
                AudioRecorder(applicationContext)
            } catch (error: LinkageError) {
                recorderStartFailures.incrementAndGet()
                lastRecorderError =
                    "Native audio runtime failure: " +
                            (error.message ?: error.javaClass.simpleName)
                Log.e(TAG, lastRecorderError, error)
                return false
            } catch (exception: Exception) {
                recorderStartFailures.incrementAndGet()
                lastRecorderError =
                    exception.message ?: "Unable to create AudioRecorder."
                Log.e(TAG, lastRecorderError, exception)
                return false
            }

            recorder.onAudioData = { pcmData ->
                if (running.get()) {
                    try {
                        val delivered = dispatchPcmToManager(pcmData)
                        if (!delivered && pcmChunksForwarded.get() == 0L) {
                            // The manager may be registered after service startup.
                            // Do not retain microphone audio while waiting.
                            Log.d(TAG, "PCM received; waiting for WakeWordManager registration.")
                        }
                    } catch (error: LinkageError) {
                        // A mismatched ONNX Runtime/Sherpa native library can
                        // throw LinkageError. Report it without allowing the
                        // AudioRecord callback thread to terminate silently.
                        pcmDeliveryFailures.incrementAndGet()
                        lastRecorderError =
                            "Native wake-word runtime failure: " +
                                    (error.message ?: error.javaClass.simpleName)
                        wakeWordEnabled.set(false)
                        Log.e(TAG, lastRecorderError, error)
                        notificationText = "Wake-word engine native error. Listening paused."
                        serviceHandler.post {
                            if (running.get()) updateNotification()
                        }
                    } catch (exception: Exception) {
                        pcmDeliveryFailures.incrementAndGet()
                        lastRecorderError =
                            exception.message ?: "PCM delivery to WakeWordManager failed."
                        wakeWordEnabled.set(false)
                        notificationText = "Wake-word audio processing failed."
                        Log.e(TAG, lastRecorderError, exception)
                        serviceHandler.post {
                            if (running.get()) updateNotification()
                        }
                    }
                }

                // AudioRecorder supplies a per-read byte array. The manager
                // processes it synchronously and does not retain this array.
                pcmData.fill(0)
            }

            recorder.onError = { message ->
                lastRecorderError = message
                Log.e(TAG, "AudioRecorder error: $message")
                wakeWordEnabled.set(false)
                if (running.get()) {
                    notificationText = "Microphone error: $message"
                    updateNotification()
                    serviceHandler.post {
                        if (running.get()) recoverMicrophoneCapture()
                    }
                }
            }

            audioRecorder = recorder

            val started = try {
                recorder.start()
            } catch (exception: Exception) {
                lastRecorderError =
                    exception.message ?: "AudioRecorder start failed."
                Log.e(TAG, lastRecorderError, exception)
                false
            }

            if (!started) {
                recorderStartFailures.incrementAndGet()
                lastRecorderError = recorder.getLastError()
                    ?: lastRecorderError.ifBlank {
                        "AudioRecorder could not start."
                    }
                val released = try {
                    recorder.release()
                } catch (releaseException: Exception) {
                    lastRecorderError +=
                        " Recorder release failed: " +
                                (releaseException.message ?: releaseException.javaClass.simpleName)
                    Log.e(TAG, "Failed recorder cleanup also failed.", releaseException)
                    false
                }
                if (released) {
                    if (audioRecorder === recorder) audioRecorder = null
                } else {
                    // Keep the reference: a later recovery/stop must retry release
                    // instead of creating another AudioRecord over an owned mic.
                    lastRecorderError += " Previous microphone release was not confirmed."
                    Log.e(TAG, lastRecorderError)
                }
                wakeWordEnabled.set(false)
                return false
            }

            recorderStartedAtMillis = System.currentTimeMillis()
            lastPcmAtMillis.set(0L)
            lastRecorderError = ""
            wakeWordEnabled.set(isWakeWordConsumerListening())
            notificationText = if (wakeWordEnabled.get()) {
                "$assistantName is listening for \"$wakePhrase\"."
            } else {
                "Microphone is active; waiting for wake-word manager."
            }
            updateNotification()

            Log.i(
                TAG,
                "AudioRecorder started: continuous 16 kHz mono PCM16 capture."
            )
            return true
        }
    }

    @Synchronized
    private fun recoverMicrophoneCapture() {
        if (!running.get() || !isForegroundStarted) return
        if (!recoveryInProgress.compareAndSet(false, true)) {
            Log.d(TAG, "Microphone recovery already in progress; skipping duplicate request.")
            return
        }

        try {
            Log.w(TAG, "Recovering microphone capture.")
            // Never start a replacement recorder unless the old one confirms
            // both stop and release. This prevents two AudioRecord sessions.
            if (!stopMicrophoneCapture()) {
                notificationText =
                    "Microphone recovery paused: previous recorder release was not confirmed."
                updateNotification()
                Log.e(TAG, notificationText)
                return
            }

            if (!running.get() || !isForegroundStarted) return

            if (!startMicrophoneCapture()) {
                notificationText = "Microphone recovery failed: $lastRecorderError"
                updateNotification()
                Log.e(TAG, notificationText)
            }
        } finally {
            recoveryInProgress.set(false)
        }
    }

    /**
     * Called when manager registration changes after service startup.
     * Microphone capture remains active; only the PCM destination changes.
     */
    private fun refreshWakeWordAudioConnection() {
        if (!running.get() || !isForegroundStarted) return

        val detectorListening = isWakeWordConsumerListening()
        val recorderActive = synchronized(recorderLock) {
            audioRecorder?.isRecording() == true
        }

        wakeWordEnabled.set(detectorListening && recorderActive)

        notificationText = when {
            !recorderActive -> "Microphone capture is not active."
            detectorListening -> "$assistantName is listening for \"$wakePhrase\"."
            else -> "Microphone is active; wake-word detector is paused or starting."
        }
        updateNotification()

        Log.d(
            TAG,
            "Wake-word audio connection refreshed: " +
                    "recorderActive=$recorderActive, detectorListening=$detectorListening"
        )
    }

    private fun scheduleHealthMonitor() {
        if (!running.get() || !isForegroundStarted || monitorScheduled) return
        monitorScheduled = true
        serviceHandler.postDelayed(healthMonitor, HEALTH_MONITOR_INTERVAL_MS)
    }

    private fun cancelHealthMonitor() {
        serviceHandler.removeCallbacks(healthMonitor)
        monitorScheduled = false
    }

    /**
     * Stops the recorder and waits for its recording thread to release the mic.
     * AudioRecorder.stop() is expected to perform its own thread join/release.
     */
    @Synchronized
    private fun stopMicrophoneCapture(): Boolean {
        // Disable PCM delivery immediately, but retain the recorder reference
        // until both stop() and release() have positively confirmed success.
        // Keeping the reference allows onDestroy() or a later stop attempt to
        // retry cleanup if either operation fails.
        wakeWordEnabled.set(false)

        val recorder = synchronized(recorderLock) {
            audioRecorder
        } ?: return true

        return try {
            recorder.onAudioData = null
            recorder.onError = null

            val stopped = try {
                recorder.stop()
            } catch (exception: Exception) {
                lastRecorderError =
                    exception.message ?: "Unable to stop microphone capture."
                Log.e(TAG, "AudioRecorder.stop() failed.", exception)
                false
            }

            // Always attempt release, even if stop() reports failure.
            val released = try {
                recorder.release()
            } catch (exception: Exception) {
                lastRecorderError =
                    exception.message ?: "Unable to release microphone capture."
                Log.e(TAG, "AudioRecorder.release() failed.", exception)
                false
            }

            if (stopped && released) {
                synchronized(recorderLock) {
                    if (audioRecorder === recorder) {
                        audioRecorder = null
                    }
                }
                lastRecorderError = ""
                Log.i(TAG, "AudioRecorder stopped and released successfully.")
                true
            } else {
                val detail = buildString {
                    append("Microphone release was not confirmed.")
                    append(" stopSucceeded=")
                    append(stopped)
                    append(", releaseSucceeded=")
                    append(released)
                }
                lastRecorderError = detail
                Log.e(TAG, detail)
                false
            }
        } catch (exception: Exception) {
            lastRecorderError =
                exception.message ?: "Unable to stop microphone capture."
            Log.e(TAG, lastRecorderError, exception)
            false
        }
    }

    private fun handleStartupFailure(message: String) {
        lastServiceStartFailure = message
        lastServiceStopReason = message
        lastServiceStopAtMillis = System.currentTimeMillis()
        Log.e(TAG, "Voice service startup failed: $message")

        running.set(false)
        wakeWordEnabled.set(false)
        cancelHealthMonitor()
        stopMicrophoneCapture()

        notificationText = message
        stopForegroundService()
        stopSelf()
    }

    private fun stopVoiceService() {
        lastServiceStopReason = "Stop requested by VoiceChannel/app."
        lastServiceStopAtMillis = System.currentTimeMillis()
        Log.d(TAG, "Stopping Kutty voice service.")

        running.set(false)
        wakeWordEnabled.set(false)
        cancelHealthMonitor()

        Thread({
            val microphoneReleased = stopMicrophoneCapture()
            serviceHandler.post {
                stopForegroundService()
                stopSelf()
                completePendingStopCallbacks(microphoneReleased)
                if (microphoneReleased) {
                    Log.d(TAG, "Voice service stopped; microphone release completed.")
                } else {
                    Log.e(TAG, "Voice service stopped, but microphone release failed.")
                }
            }
        }, "KuttyVoiceServiceStop").start()
    }

    private fun hasMicrophonePermission(): Boolean =
        ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED

    fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }
        return try {
            notificationManager?.areNotificationsEnabled() == true
        } catch (exception: Exception) {
            Log.w(TAG, "Unable to read notification setting.", exception)
            false
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        try {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description =
                    "Shows when Kutty's foreground microphone service is active."
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            notificationManager?.createNotificationChannel(channel)
        } catch (exception: Exception) {
            Log.e(TAG, "Notification channel creation failed.", exception)
        }
    }

    private fun createNotification(): Notification {
        val stopIntent = Intent(
            this,
            VoiceForegroundService::class.java
        ).apply {
            action = ACTION_STOP_VOICE_SERVICE
        }

        val pendingIntent = PendingIntent.getService(
            this,
            7002,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val smallIcon = if (applicationInfo.icon != 0) {
            applicationInfo.icon
        } else {
            android.R.drawable.ic_btn_speak_now
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(smallIcon)
            .setContentTitle("$assistantName voice assistant")
            .setContentText(notificationText)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(
                android.R.drawable.ic_media_pause,
                "Stop",
                pendingIntent
            )
            .build()
    }

    @SuppressLint("MissingPermission")
    private fun updateNotification() {
        if (!isForegroundStarted || !hasNotificationPermission()) return

        try {
            notificationManager?.notify(NOTIFICATION_ID, createNotification())
        } catch (exception: SecurityException) {
            Log.w(TAG, "Notification update denied.", exception)
        } catch (exception: Exception) {
            Log.e(TAG, "Notification update failed.", exception)
        }
    }

    fun updateServiceNotification(text: String) {
        if (text.isBlank()) return
        notificationText = text
        updateNotification()
    }

    fun getAudioHealthStatus(): Map<String, Any> {
        val recorderActive = synchronized(recorderLock) {
            audioRecorder?.isRecording() == true
        }
        val detectorListening = isWakeWordConsumerListening()

        return mapOf(
            "serviceRunning" to running.get(),
            "foregroundStarted" to isForegroundStarted,
            "microphoneRecording" to recorderActive,
            "continuousListening" to recorderActive,
            "recognitionListening" to false,
            "speechRecognitionInitialized" to false,
            "detectorReady" to (recorderActive && detectorListening),
            "transcriptConsumerRegistered" to false,
            "wakeWordEnabled" to wakeWordEnabled.get(),
            "wakeWordDetectorListening" to detectorListening,
            "pcmChunksForwarded" to pcmChunksForwarded.get(),
            "pcmBytesForwarded" to pcmBytesForwarded.get(),
            "pcmDeliveryFailures" to pcmDeliveryFailures.get(),
            "recorderStartFailures" to recorderStartFailures.get(),
            "lastPcmAtMillis" to lastPcmAtMillis.get(),
            "recorderStartedAtMillis" to recorderStartedAtMillis,
            "lastRecorderError" to lastRecorderError,
            "lastRecognitionError" to lastRecorderError,
            "lastRecognizedText" to "",
            "lastServiceStopReason" to lastServiceStopReason,
            "lastServiceStopAtMillis" to lastServiceStopAtMillis,
            "lastServiceStartFailure" to lastServiceStartFailure
        )
    }

    /**
     * Starts the service in the microphone foreground-service category on
     * Android 10+ and uses the two-argument API on older Android versions.
     */
    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun stopForegroundService() {
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to stop foreground service notification.", exception)
        }
        isForegroundStarted = false
    }

    override fun onDestroy() {
        Log.d(TAG, "Destroying Kutty voice service.")

        running.set(false)
        wakeWordEnabled.set(false)
        cancelHealthMonitor()

        val microphoneReleased = stopMicrophoneCapture()
        completePendingStopCallbacks(microphoneReleased)

        if (isForegroundStarted) stopForegroundService()
        if (serviceInstance === this) serviceInstance = null

        Log.d(TAG, "Voice foreground service destroyed.")
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private object SystemClockCompat {
        fun elapsedRealtime(): Long = android.os.SystemClock.elapsedRealtime()
    }
}
