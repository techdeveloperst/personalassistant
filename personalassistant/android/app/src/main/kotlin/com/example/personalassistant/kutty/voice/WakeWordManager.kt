package com.example.personalassistant.kutty.voice

import android.content.Context
import android.os.SystemClock
import android.util.Log
import java.util.Locale
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Coordinates offline Sherpa wake-word detection and assistant activation.
 * Wake activation is based only on an exact detected phrase; speaker matching
 * and ECAPA verification are not part of this flow.
 *
 * This class does NOT own the microphone. VoiceForegroundService owns audio
 * capture and forwards 16 kHz, mono, signed PCM16 little-endian chunks here.
 *
 * Legacy speaker-related constructor dependencies are retained for source
 * compatibility with existing VoiceChannel construction and enrollment APIs.
 * They are never consulted during wake-word activation.
 */
class WakeWordManager(
    private val context: Context,
    private val wakeWordEngine: WakeWordEngine,
    // Legacy constructor parameters retained so existing VoiceChannel callers compile.
    @Suppress("unused") private val speakerModelFile: String,
    @Suppress("unused") private val speakerVerificationEngine: SpeakerVerificationEngine,
    @Suppress("unused") private val speakerProfileStorage: SpeakerProfileStorage,
    @Suppress("unused") private val requireEnrolledSpeaker: Boolean = false,
    @Suppress("unused") private val audioBufferDurationSeconds: Int = 5
) {

    companion object {
        private const val TAG = "KuttyWakeWordManager"
        private const val BYTES_PER_SAMPLE = 2
    }

    /** Serializes calls into the Sherpa engine. */
    private val wakeEngineLock = Any()
    /** Prevents stop/release racing an activation callback. */
    private val activationCallbackLock = Any()
    /** Invalidates callbacks from earlier listening sessions. */
    private val activationGeneration = AtomicLong(0L)
    /** Allows one activation per listening session, ignoring duplicate detections. */
    private val activationDispatched = java.util.concurrent.atomic.AtomicBoolean(false)

    private val pcmChunkCount = AtomicLong(0L)
    private val pcmByteCount = AtomicLong(0L)
    private val pcmRejectedChunkCount = AtomicLong(0L)

    @Volatile private var initialized = false
    @Volatile private var listening = false
    @Volatile private var activationEnabled = true
    @Volatile private var textRecognitionActive = false

    @Volatile private var customWakePhrase = "Hey Kutty"
    @Volatile private var pendingTextPhrase: String? = null
    @Volatile private var lastError: String? = null
    @Volatile private var lastSpeakerSimilarity: Float? = null
    @Volatile private var lastActivationResult = "idle"

    @Volatile private var lastPcmAtMillis = 0L
    @Volatile private var lastPcmRms = 0.0
    @Volatile private var lastPcmPeak = 0
    @Volatile private var lastPcmChunkBytes = 0

    @Volatile
    var onAssistantActivated: ((String, Float?) -> Unit)? = null
    /** Ask VoiceForegroundService to capture a short PCM sample after SpeechRecognizer releases the mic. */
    @Volatile
    var onSpeakerVerificationRequested: ((String) -> Unit)? = null
    @Volatile
    var onSpeakerRejected: ((String) -> Unit)? = null
    @Volatile
    var onError: ((String) -> Unit)? = null
    @Volatile
    var onListeningStarted: (() -> Unit)? = null
    @Volatile
    var onListeningStopped: (() -> Unit)? = null

    init {
        configureWakeWordCallbacks()
    }

    /** Initialize the Sherpa wake-word engine. Speaker verification is not initialized. */
    @Synchronized
    fun initialize(modelConfig: SherpaWakeWordModelConfig): Boolean {
        releaseEngines()

        return try {
            val wakeInitialized = synchronized(wakeEngineLock) {
                wakeWordEngine.initialize(context.applicationContext, modelConfig)
            }
            if (!wakeInitialized) {
                return reportError(
                    wakeWordEngine.getLastError() ?: "Wake-word engine initialization failed."
                )
            }

            // Wake-word-only mode: Sherpa is the only model required for activation.
            // ECAPA initialization and enrolled-speaker restoration are intentionally skipped.
            initialized = true
            lastError = null
            Log.i(TAG, "Sherpa wake-word engine initialized; speaker verification is disabled.")
            true
        } catch (error: LinkageError) {
            val message = "Native voice engine loading failed: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, message, error)
            initialized = false
            lastActivationResult = "error"
            reportError(message)
        } catch (exception: Exception) {
            releaseEngines()
            reportError(exception.message ?: "Unable to initialize wake-word manager.")
        }
    }

    /** Speaker-profile restoration is disabled in wake-word-only mode. */
    @Synchronized
    fun restoreSavedSpeakerProfile(): Boolean {
        Log.i(TAG, "Skipping speaker-profile restoration; only Sherpa wake detection is active.")
        return false
    }

    private fun configureWakeWordCallbacks() {
        wakeWordEngine.onWakeWordDetected = { phrase -> handleWakeWordDetected(phrase) }
        wakeWordEngine.onError = { message ->
            lastError = message
            safeCallback("wake-word error") { onError?.invoke(message) }
        }
        wakeWordEngine.onListeningStarted = { updateListeningState(true) }
        wakeWordEngine.onListeningStopped = { updateListeningState(false) }
    }

    private fun updateListeningState(isListening: Boolean) {
        val changed = listening != isListening
        listening = isListening
        if (!changed) return
        if (isListening) safeCallback("listening-started") { onListeningStarted?.invoke() }
        else safeCallback("listening-stopped") { onListeningStopped?.invoke() }
    }

    /** Update the expected wake phrase used for exact-match validation. */
    @Synchronized
    fun setCustomWakePhrase(wakePhrase: String): Boolean {
        val normalized = normalizeWakePhrase(wakePhrase)
        if (normalized.isBlank()) {
            return reportError("The custom wake phrase is empty.")
        }
        customWakePhrase = wakePhrase.trim()
        lastError = null
        Log.i(TAG, "Custom wake phrase updated: '$customWakePhrase'")
        return true
    }

    /** Start detection. The foreground service must already be capturing audio. */
    @Synchronized
    fun startListening(): Boolean {
        if (!initialized) return reportError("Wake-word manager is not initialized.")
        if (!activationEnabled) return reportError("Wake-word activation is disabled.")
        if (listening) {
            Log.d(TAG, "Wake-word listening is already active; keeping the current session.")
            return true
        }

        activationGeneration.incrementAndGet()
        activationDispatched.set(false)

        val started = synchronized(wakeEngineLock) {
            if (!initialized || !activationEnabled) false else wakeWordEngine.startListening()
        }
        if (!started) {
            return reportError(
                wakeWordEngine.getLastError() ?: "Unable to start wake-word listening."
            )
        }

        updateListeningState(true)
        lastError = null
        lastActivationResult = "listening"
        return true
    }

    /**
     * Compatibility entry point for older callers. Wake activation is handled
     * only by Sherpa audio keyword detection; text transcripts never activate it.
     */
    @Synchronized
    fun startTextRecognitionMode(wakePhrase: String): Boolean {
        val normalized = normalizeWakePhrase(wakePhrase)
        if (normalized.isBlank()) {
            return reportError("The custom wake phrase is empty.")
        }
        customWakePhrase = wakePhrase.trim()
        textRecognitionActive = false
        pendingTextPhrase = null
        lastActivationResult = "text_mode_not_supported"
        Log.i(TAG, "Text recognition mode ignored; Sherpa audio detection is authoritative.")
        return true
    }

    @Synchronized
    fun stopTextRecognitionMode() {
        activationGeneration.incrementAndGet()
        textRecognitionActive = false
        pendingTextPhrase = null
        activationDispatched.set(false)
        lastActivationResult = "stopped"
    }

    /**
     * Speech transcripts are not accepted as a wake activation signal.
     * Sherpa keyword detection is the sole wake-word authority.
     */
    fun processRecognizedText(recognizedText: String): Boolean {
        if (recognizedText.isNotBlank()) {
            Log.w(
                TAG,
                "Ignoring text-only wake transcript; Sherpa keyword detection controls activation."
            )
        }
        return false
    }

    /**
     * Legacy compatibility method. Speaker verification is disabled for wake activation.
     */
    fun submitSpeakerVerificationAudio(pcmAudio: ByteArray): Boolean {
        pcmAudio.fill(0)
        Log.i(TAG, "Ignoring legacy speaker-verification audio; wake-word-only mode is active.")
        return false
    }

    /**
     * Retained for source compatibility. Wake activation already uses exact
     * Sherpa keyword matching and never requires speaker verification.
     */
    fun setTextWakeWordOnlyMode(enabled: Boolean) {
        Log.w(
            TAG,
            "Sherpa wake-word-only activation is active. Requested enabled=$enabled"
        )
    }

    /** Normalize transcript and setting consistently. */
    private fun normalizeWakePhrase(value: String): String =
        value.lowercase(Locale.ROOT)
            .replace(Regex("[^\\p{L}\\p{N}]+"), " ")
            .trim()
            .replace(Regex("\\s+"), " ")

    /**
     * Receive every PCM chunk from VoiceForegroundService. Each accepted chunk
     * is passed once to Sherpa. No speaker-audio buffer is maintained.
     */
    fun processAudio(pcmAudio: ByteArray) {
        if (pcmAudio.isEmpty() || !initialized || !listening || !activationEnabled) {
            pcmRejectedChunkCount.incrementAndGet()
            return
        }

        val evenLength = pcmAudio.size - (pcmAudio.size % BYTES_PER_SAMPLE)
        if (evenLength <= 0) {
            pcmRejectedChunkCount.incrementAndGet()
            return
        }

        val chunk = if (evenLength == pcmAudio.size) pcmAudio else pcmAudio.copyOf(evenLength)
        try {
            synchronized(wakeEngineLock) {
                // Recheck after acquiring the lock: stop/release may have won the race.
                if (!initialized || !listening || !activationEnabled) {
                    pcmRejectedChunkCount.incrementAndGet()
                    return
                }

                wakeWordEngine.processAudio(chunk)
            }

            pcmChunkCount.incrementAndGet()
            pcmByteCount.addAndGet(chunk.size.toLong())
            lastPcmAtMillis = SystemClock.elapsedRealtime()
            lastPcmChunkBytes = chunk.size
            val level = measurePcmLevel(chunk)
            lastPcmRms = level.first
            lastPcmPeak = level.second
        } catch (error: LinkageError) {
            pcmRejectedChunkCount.incrementAndGet()
            val message = "Native wake-word processing failed: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, message, error)
            stopListeningAfterNativeFailure(message)
        } catch (exception: Exception) {
            pcmRejectedChunkCount.incrementAndGet()
            val message = exception.message ?: "Unable to process microphone audio."
            Log.e(TAG, message, exception)
            stopListeningAfterNativeFailure(message)
        } finally {
            if (chunk !== pcmAudio) chunk.fill(0)
        }
    }

    private fun stopListeningAfterNativeFailure(message: String) {
        // Keep the global lock order consistent with the synchronous Sherpa callback:
        // wakeEngineLock -> activationCallbackLock. This avoids lock inversion when
        // processAudio() triggers handleWakeWordDetected() while holding wakeEngineLock.
        synchronized(wakeEngineLock) {
            synchronized(activationCallbackLock) {
                activationGeneration.incrementAndGet()
                activationDispatched.set(false)
                try {
                    wakeWordEngine.stopListening()
                } catch (error: LinkageError) {
                    Log.e(TAG, "Wake-word stop also failed because native symbols are unavailable.", error)
                } catch (exception: Exception) {
                    Log.w(TAG, "Wake-word stop failed after native error.", exception)
                }
                lastActivationResult = "error"
                lastError = message
                updateListeningState(false)
                safeCallback("native voice error") { onError?.invoke(message) }
            }
        }
    }

    private fun measurePcmLevel(chunk: ByteArray): Pair<Double, Int> {
        if (chunk.size < BYTES_PER_SAMPLE) return 0.0 to 0
        var sumSquares = 0.0
        var peak = 0
        var samples = 0
        var index = 0
        while (index + 1 < chunk.size) {
            val low = chunk[index].toInt() and 0xFF
            val high = chunk[index + 1].toInt()
            val sample = ((high shl 8) or low).toShort().toInt()
            val magnitude = abs(sample)
            if (magnitude > peak) peak = magnitude
            sumSquares += sample.toDouble() * sample.toDouble()
            samples++
            index += BYTES_PER_SAMPLE
        }
        val rms = if (samples == 0) 0.0 else sqrt(sumSquares / samples) / 32768.0
        return rms to peak
    }


    /**
     * Called synchronously by WakeWordEngine after it has captured the wake
     * phrase and stored it for one-time retrieval. Consume that exact audio
     * immediately; never substitute the rolling microphone buffer.
     */
    /**
     * Activate Kutty immediately after a successful Sherpa keyword match.
     * No ECAPA embedding extraction or enrolled-speaker verification is performed.
     */
    private fun handleWakeWordDetected(phrase: String) {
        if (!initialized || !listening || !activationEnabled) {
            wakeWordEngine.consumeMatchedAudio()?.fill(0)
            return
        }

        val detectedPhrase = normalizeWakePhrase(phrase)
        val expectedPhrase = normalizeWakePhrase(
            customWakePhrase.ifBlank { wakeWordEngine.getWakeWord() }
        )
        if (detectedPhrase.isBlank() || expectedPhrase.isBlank() ||
            detectedPhrase != expectedPhrase
        ) {
            synchronized(wakeEngineLock) {
                wakeWordEngine.consumeMatchedAudio()?.fill(0)
            }
            Log.w(
                TAG,
                "Ignoring non-exact wake phrase. detected='$detectedPhrase', expected='$expectedPhrase'"
            )
            lastActivationResult = "phrase_mismatch"
            return
        }

        // Clear Sherpa's one-time matched-audio buffer. The audio is not used
        // for speaker verification in wake-word-only mode.
        synchronized(wakeEngineLock) {
            wakeWordEngine.consumeMatchedAudio()?.fill(0)
        }

        val generation = activationGeneration.get()
        if (!activationDispatched.compareAndSet(false, true)) {
            Log.d(TAG, "Duplicate wake detection ignored for the current listening session.")
            return
        }
        lastSpeakerSimilarity = null
        lastError = null

        Log.i(TAG, "Sherpa wake word detected successfully: $phrase")

        // Activate immediately. A null similarity indicates that no speaker
        // verification was performed.
        activateAssistant(
            phrase = phrase,
            similarity = null,
            generation = generation
        )
    }

    private fun isActivationAttemptCurrent(generation: Long): Boolean =
        initialized && listening && activationEnabled &&
                activationGeneration.get() == generation

    private fun activateAssistant(phrase: String, similarity: Float?, generation: Long) {
        synchronized(activationCallbackLock) {
            if (!isActivationAttemptCurrent(generation)) {
                return
            }
            try {
                val callback = onAssistantActivated
                    ?: throw IllegalStateException("Assistant activation callback is not connected.")
                callback.invoke(phrase, similarity)
                lastActivationResult = "activated"
                lastError = null
                Log.i(TAG, "Assistant activation callback completed.")
            } catch (exception: Exception) {
                activationDispatched.set(false)
                lastActivationResult = "error"
                val message = exception.message ?: "Assistant activation callback failed."
                lastError = message
                Log.e(TAG, message, exception)
                safeCallback("activation error") { onError?.invoke(message) }
            }
        }
    }

    /**
     * Speaker enrollment is intentionally disabled in wake-word-only mode.
     * Kept as a compatibility method for older callers.
     */
    @Synchronized
    fun enrollSpeaker(pcmAudio: ByteArray): Boolean {
        pcmAudio.fill(0)
        Log.i(TAG, "Speaker enrollment is disabled; wake activation uses the wake phrase only.")
        return false
    }

    /** Legacy compatibility method; speaker profiles are not loaded for wake activation. */
    @Synchronized
    fun restoreSpeakerProfile(embedding: FloatArray): Boolean {
        embedding.fill(0f)
        Log.i(TAG, "Speaker-profile restoration is disabled in wake-word-only mode.")
        return false
    }

    /** Legacy compatibility method; no speaker-verification threshold is used. */
    fun setVerificationThreshold(threshold: Float): Boolean = false

    /** Enable/disable detection. Disabling also invalidates any pending verification. */
    fun setActivationEnabled(enabled: Boolean) {
        // Lock order must match processAudio()'s synchronous detection callback.
        synchronized(wakeEngineLock) {
            synchronized(activationCallbackLock) {
                activationEnabled = enabled
                activationGeneration.incrementAndGet()
                if (!enabled) {
                    textRecognitionActive = false
                    pendingTextPhrase = null
                }
                activationDispatched.set(false)

                if (!enabled) {
                    wakeWordEngine.disableDetection()
                    wakeWordEngine.stopListening()
                    updateListeningState(false)
                    lastActivationResult = "disabled"
                } else if (initialized) {
                    wakeWordEngine.enableDetection()
                    lastActivationResult = "idle"
                }
            }
        }
    }

    /** Stop listening and invalidate pending verification before releasing the engine lock. */
    @Synchronized
    fun stopListening() {
        // Always acquire wakeEngineLock before activationCallbackLock. The
        // WakeWordEngine callback can be invoked synchronously from processAudio().
        synchronized(wakeEngineLock) {
            synchronized(activationCallbackLock) {
                activationGeneration.incrementAndGet()
                textRecognitionActive = false
                pendingTextPhrase = null
                activationDispatched.set(false)
                wakeWordEngine.stopListening()
                updateListeningState(false)
                lastActivationResult = "stopped"
            }
        }
    }

    /** Legacy profile cleanup; no in-memory speaker engine is used. */
    @Synchronized
    fun clearSpeakerProfile(): Boolean {
        val deleted = speakerProfileStorage.clearProfile()
        if (!deleted) return reportError("Unable to remove the saved speaker profile.")
        lastError = null
        return true
    }

    fun getStatus(): Map<String, Any?> = mapOf(
        "initialized" to initialized,
        "listening" to listening,
        "verificationInProgress" to false,
        "lastActivationResult" to lastActivationResult,
        "lastSpeakerSimilarity" to lastSpeakerSimilarity,
        "activationEnabled" to activationEnabled,
        "textRecognitionActive" to textRecognitionActive,
        "activationRequiresWakePhraseAudio" to false,
        "customWakePhrase" to customWakePhrase,
        "pendingTextWakePhrase" to pendingTextPhrase,
        "wakeWord" to wakeWordEngine.getWakeWord(),
        "speakerModelInitialized" to false,
        "speakerEnrolled" to false,
        "speakerProfileSaved" to false,
        "verificationThreshold" to null,
        "lastError" to lastError,
        "pcmChunkCount" to pcmChunkCount.get(),
        "pcmByteCount" to pcmByteCount.get(),
        "pcmRejectedChunkCount" to pcmRejectedChunkCount.get(),
        "lastPcmAtElapsedRealtimeMillis" to lastPcmAtMillis,
        "lastPcmChunkBytes" to lastPcmChunkBytes,
        "lastPcmRms" to lastPcmRms,
        "lastPcmPeak" to lastPcmPeak,
        "speakerAudioBufferBytes" to 0,
        "speakerAudioBufferSeconds" to 0.0,
        "verificationAttemptCount" to 0,
        "verificationAcceptedCount" to 0,
        "verificationRejectedCount" to 0,
        "verificationStaleCount" to 0,
        "lastVerificationStartedAtElapsedRealtimeMillis" to 0L,
        "lastVerificationCompletedAtElapsedRealtimeMillis" to 0L,
        "lastVerificationDurationMillis" to 0L
    )

    private fun reportError(message: String): Boolean {
        lastError = message
        Log.e(TAG, message)
        safeCallback("error") { onError?.invoke(message) }
        return false
    }

    private inline fun safeCallback(label: String, callback: () -> Unit) {
        try {
            callback()
        } catch (exception: Exception) {
            Log.e(TAG, "$label callback failed.", exception)
        }
    }

    /** Release native model resources without deleting the enrolled profile. */
    @Synchronized
    fun releaseEngines() {
        // Match the lock order used by processAudio() -> onWakeWordDetected.
        synchronized(wakeEngineLock) {
            synchronized(activationCallbackLock) {
                activationGeneration.incrementAndGet()
                initialized = false
                textRecognitionActive = false
                pendingTextPhrase = null
                activationDispatched.set(false)
                lastActivationResult = "idle"
                lastSpeakerSimilarity = null
                try {
                    wakeWordEngine.stopListening()
                    wakeWordEngine.release()
                } catch (error: LinkageError) {
                    Log.e(TAG, "Wake-word native release failed.", error)
                } catch (exception: Exception) {
                    Log.e(TAG, "Wake-word engine release failed.", exception)
                }
                updateListeningState(false)
            }
        }
        Log.i(TAG, "Wake-word resources released; speaker verification is not used for activation.")
    }

    /** Terminal release. The encrypted speaker profile is deliberately preserved. */
    @Synchronized
    fun release() {
        releaseEngines()
        wakeWordEngine.onWakeWordDetected = null
        wakeWordEngine.onError = null
        wakeWordEngine.onListeningStarted = null
        wakeWordEngine.onListeningStopped = null
        onAssistantActivated = null
        onSpeakerVerificationRequested = null
        onSpeakerRejected = null
        onError = null
        onListeningStarted = null
        onListeningStopped = null
        Log.i(TAG, "Wake-word manager released.")
    }
}
