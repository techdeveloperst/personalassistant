package com.example.personalassistant.kutty.voice

import android.content.Context
import android.content.res.AssetManager
import android.os.SystemClock
import android.util.Log
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Paths are relative to android/app/src/main/assets/.
 *
 * Supply the exact filenames from the selected sherpa-onnx KWS model.
 * This class intentionally does not guess model filenames.
 */
data class SherpaWakeWordModelConfig(
    val modelDirectory: String,
    val encoderFile: String,
    val decoderFile: String,
    val joinerFile: String,
    val tokensFile: String,
    val keywordsFile: String,
    val modelType: String = "zipformer2",
    val numThreads: Int = 2,
    val keywordsScore: Float = 1.5f,
    val keywordsThreshold: Float = 0.25f,
    val maxActivePaths: Int = 4,
    val numTrailingBlanks: Int = 2,
    val expectedWakePhrase: String = "hey kutty"
) {
    fun assetPath(file: String): String {
        val normalizedDirectory = modelDirectory.trim('/')
        val normalizedFile = file.trim('/')
        return if (normalizedFile.startsWith("$normalizedDirectory/")) {
            normalizedFile
        } else {
            "$normalizedDirectory/$normalizedFile"
        }
    }
}

class WakeWordEngine {

    companion object {
        private const val TAG = "KuttyWakeWord"
        private const val DEFAULT_WAKE_WORD = "hey kutty"
        private const val SAMPLE_RATE = 16000
        private const val BYTES_PER_SAMPLE = 2
        private const val DEFAULT_COOLDOWN_MS = 2000L
    }

    /**
     * Adapter contract retained for compatibility with existing callers.
     * A detector must consume each incoming PCM chunk exactly once.
     *
     * A detector that supports speaker verification must return the PCM16
     * audio associated with its most recent accepted wake phrase from
     * consumeMatchedAudio(). The returned byte array transfers ownership
     * to WakeWordEngine.
     */
    interface LocalPhraseDetector {
        fun initialize(): Boolean
        fun detect(
            pcmAudio: ByteArray,
            sampleRate: Int,
            wakePhrase: String
        ): Boolean

        fun consumeMatchedAudio(): ByteArray? = null
        fun reset()
        fun release()
    }

    private var detector: LocalPhraseDetector? = null
    private var sherpaModelConfig: SherpaWakeWordModelConfig? = null

    private val isInitialized = AtomicBoolean(false)
    private val isListening = AtomicBoolean(false)
    private val isDetectionEnabled = AtomicBoolean(true)

    @Volatile private var wakeWord = DEFAULT_WAKE_WORD
    @Volatile private var cooldownMillis = DEFAULT_COOLDOWN_MS
    @Volatile private var lastDetectionTime = 0L
    @Volatile private var lastError: String? = null

    private val audioLock = Any()

    /**
     * Captured audio from the most recently accepted wake phrase.
     * Access only while holding audioLock.
     */
    private var pendingWakeAudio: ByteArray? = null

    // Lightweight streaming diagnostics.
    private val processedChunkCount = AtomicLong(0L)
    private val processedByteCount = AtomicLong(0L)
    private val failedChunkCount = AtomicLong(0L)
    private val detectedWakeWordCount = AtomicLong(0L)
    private val invalidPcmChunkCount = AtomicLong(0L)

    @Volatile private var lastDetectionAtMillis = 0L
    @Volatile private var lastAudioAtMillis = 0L
    @Volatile private var lastProcessingTimeMillis = 0L
    @Volatile private var lastAudioRms = 0.0
    @Volatile private var lastAudioPeak = 0

    @Volatile
    var onWakeWordDetected: ((String) -> Unit)? = null
    @Volatile
    var onError: ((String) -> Unit)? = null
    @Volatile
    var onListeningStarted: (() -> Unit)? = null
    @Volatile
    var onListeningStopped: (() -> Unit)? = null

    /**
     * Initializes the real sherpa-onnx keyword spotter from Android assets.
     */
    @Synchronized
    fun initialize(
        context: Context,
        modelConfig: SherpaWakeWordModelConfig
    ): Boolean {
        releaseDetector()

        return try {
            val expectedPhrase = normalizePhrase(modelConfig.expectedWakePhrase)
            require(expectedPhrase.isNotBlank()) {
                "Expected wake phrase is empty."
            }

            val assetManager = context.applicationContext.assets
            validateModelAssets(assetManager, modelConfig)

            val spotter = SherpaWakeWordDetector(
                assetManager = assetManager,
                modelConfig = modelConfig
            )

            if (!spotter.initialize()) {
                val message = spotter.initializationError
                    ?: "Unable to initialize sherpa-onnx keyword spotter."
                spotter.release()
                reportError(message)
                return false
            }

            detector = spotter
            sherpaModelConfig = modelConfig
            wakeWord = expectedPhrase
            lastDetectionTime = 0L
            clearPendingWakeAudioLocked()
            resetAudioDiagnostics()
            lastError = null
            isInitialized.set(true)

            Log.i(
                TAG,
                "sherpa-onnx initialized: modelDir=${modelConfig.modelDirectory}, " +
                        "modelType=${modelConfig.modelType}, sampleRate=$SAMPLE_RATE, " +
                        "wakePhrase=$expectedPhrase, threshold=${modelConfig.keywordsThreshold}, " +
                        "score=${modelConfig.keywordsScore}"
            )
            true
        } catch (error: LinkageError) {
            Log.e(TAG, "Sherpa native library initialization failed", error)
            detector = null
            sherpaModelConfig = null
            isInitialized.set(false)
            isListening.set(false)
            clearPendingWakeAudioSafely()
            reportError(
                "Sherpa native library loading failed: " +
                        (error.message ?: error.javaClass.simpleName)
            )
            false
        } catch (exception: Exception) {
            Log.e(TAG, "sherpa-onnx initialization failed", exception)
            detector = null
            sherpaModelConfig = null
            isInitialized.set(false)
            isListening.set(false)
            clearPendingWakeAudioSafely()
            reportError(
                exception.message ?: "Unable to initialize local wake-word detector."
            )
            false
        }
    }

    /**
     * Verify all configured files are present and readable in APK assets.
     */
    private fun validateModelAssets(
        assetManager: AssetManager,
        config: SherpaWakeWordModelConfig
    ) {
        val requiredAssets = listOf(
            "encoder" to config.assetPath(config.encoderFile),
            "decoder" to config.assetPath(config.decoderFile),
            "joiner" to config.assetPath(config.joinerFile),
            "tokens" to config.assetPath(config.tokensFile),
            "keywords" to config.assetPath(config.keywordsFile)
        )

        requiredAssets.forEach { (label, path) ->
            require(path.isNotBlank()) {
                "The $label asset path is empty."
            }
            val hasContent = assetManager.open(path).use { input ->
                input.read() >= 0
            }
            require(hasContent) {
                "The $label asset is empty: $path"
            }
        }

        val keywordPath = config.assetPath(config.keywordsFile)
        val keywordText = assetManager.open(keywordPath)
            .bufferedReader(Charsets.UTF_8)
            .use { it.readText() }

        val keywordLines = keywordText.lineSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("#") }
            .toList()

        require(keywordLines.isNotEmpty()) {
            "The keywords file contains no keyword entries: $keywordPath"
        }

        val expected = normalizeKeyword(config.expectedWakePhrase)
        val containsExpected = keywordLines.any { line ->
            normalizeKeyword(line) == expected
        }

        require(containsExpected) {
            "The keywords file does not contain the configured wake phrase " +
                    "\"${config.expectedWakePhrase}\" in this model's token format. " +
                    "Check keywords.txt against tokens.txt."
        }
    }

    /**
     * Compatibility initializer for existing custom detector implementations.
     */
    @Suppress("unused")
    @Synchronized
    fun initialize(localDetector: LocalPhraseDetector): Boolean {
        releaseDetector()

        return try {
            detector = localDetector
            if (!localDetector.initialize()) {
                detector = null
                isInitialized.set(false)
                reportError("Local wake-word detector initialization failed.")
                return false
            }

            lastDetectionTime = 0L
            clearPendingWakeAudioLocked()
            resetAudioDiagnostics()
            lastError = null
            isInitialized.set(true)
            Log.d(TAG, "Custom local wake-word detector initialized")
            true
        } catch (error: LinkageError) {
            Log.e(TAG, "Native wake-word initialization failed", error)
            detector = null
            isInitialized.set(false)
            isListening.set(false)
            clearPendingWakeAudioSafely()
            reportError(
                "Wake-word native library loading failed: " +
                        (error.message ?: error.javaClass.simpleName)
            )
            false
        } catch (exception: Exception) {
            Log.e(TAG, "Wake-word initialization failed", exception)
            detector = null
            isInitialized.set(false)
            isListening.set(false)
            clearPendingWakeAudioSafely()
            reportError(
                exception.message ?: "Unable to initialize wake-word detector."
            )
            false
        }
    }

    fun setWakeWord(phrase: String): Boolean {
        val normalized = normalizePhrase(phrase)

        if (normalized.isBlank()) {
            lastError = "Wake phrase cannot be empty."
            return false
        }
        if (normalized.length !in 3..60) {
            lastError = "Wake phrase must contain 3 to 60 characters."
            return false
        }

        // sherpa-onnx keyword definitions are model-tokenized.
        val configuredPhrase = sherpaModelConfig?.expectedWakePhrase
        if (
            configuredPhrase != null &&
            normalizePhrase(configuredPhrase) != normalized
        ) {
            lastError =
                "This sherpa model is configured for \"$configuredPhrase\". " +
                        "A new model-specific keywords.txt is required to change the phrase."
            return false
        }

        synchronized(audioLock) {
            try {
                clearPendingWakeAudioLocked()
                detector?.reset()
            } catch (exception: Exception) {
                Log.e(TAG, "Detector reset failed while changing wake phrase", exception)
                lastError = exception.message
                    ?: "Unable to reset wake-word detector."
                return false
            }
        }

        wakeWord = normalized
        lastError = null
        return true
    }

    fun getWakeWord(): String = wakeWord

    private fun normalizePhrase(phrase: String): String =
        phrase.trim()
            .lowercase(Locale.ROOT)
            .replace(Regex("\\s+"), " ")

    /**
     * Normalizes spoken phrase and token-separated keyword text.
     * Example: "▁HE Y ▁K U T TY" becomes "heykutty".
     */
    private fun normalizeKeyword(value: String): String =
        value.trim()
            .lowercase(Locale.ROOT)
            .replace("▁", "")
            .replace(Regex("[^\\p{L}\\p{N}]"), "")

    fun startListening(): Boolean {
        if (!isInitialized.get() || detector == null) {
            reportError("Wake-word detector is not initialized.")
            return false
        }
        if (!isDetectionEnabled.get()) {
            reportError("Wake-word detection is disabled.")
            return false
        }
        if (!isListening.compareAndSet(false, true)) return true

        try {
            synchronized(audioLock) {
                if (
                    !isInitialized.get() ||
                    !isDetectionEnabled.get() ||
                    detector == null
                ) {
                    isListening.set(false)
                    return false
                }
                clearPendingWakeAudioLocked()
                detector?.reset()
            }

            lastError = null
            Log.d(TAG, "Wake-word listening started")
            try {
                onListeningStarted?.invoke()
            } catch (callbackException: Exception) {
                Log.e(TAG, "Listening-start callback failed", callbackException)
            }
            return true
        } catch (exception: Exception) {
            isListening.set(false)
            reportError(
                exception.message ?: "Unable to start wake-word detection."
            )
            return false
        }
    }

    /**
     * Feed each PCM 16-bit mono microphone chunk here.
     * Do not pass a repeatedly accumulated audio window.
     */
    fun processAudio(audioData: ByteArray) {
        if (
            !isListening.get() ||
            !isDetectionEnabled.get() ||
            !isInitialized.get() ||
            audioData.isEmpty()
        ) return

        if (audioData.size < BYTES_PER_SAMPLE) {
            invalidPcmChunkCount.incrementAndGet()
            return
        }

        val processingStartedAt = SystemClock.elapsedRealtime()
        VoiceDiagnostics.recordWakeWordDetectionAttempt()

        try {
            val evenLength = audioData.size -
                    (audioData.size % BYTES_PER_SAMPLE)

            if (evenLength <= 0) {
                invalidPcmChunkCount.incrementAndGet()
                return
            }
            if (evenLength != audioData.size) {
                invalidPcmChunkCount.incrementAndGet()
            }

            val chunk = if (evenLength == audioData.size) {
                audioData
            } else {
                audioData.copyOf(evenLength)
            }

            val (rms, peak) = measurePcmLevel(chunk)
            lastAudioRms = rms
            lastAudioPeak = peak
            lastAudioAtMillis = SystemClock.elapsedRealtime()

            val detected = synchronized(audioLock) {
                if (
                    !isListening.get() ||
                    !isDetectionEnabled.get() ||
                    !isInitialized.get()
                ) {
                    false
                } else {
                    val currentDetector = detector
                        ?: throw IllegalStateException(
                            "Wake-word detector is unavailable."
                        )
                    currentDetector.detect(chunk, SAMPLE_RATE, wakeWord)
                }
            }

            val processingTimeMs =
                SystemClock.elapsedRealtime() - processingStartedAt
            lastProcessingTimeMillis = processingTimeMs
            val chunkNumber = processedChunkCount.incrementAndGet()
            processedByteCount.addAndGet(chunk.size.toLong())
            VoiceDiagnostics.recordAudioChunkProcessed(processingTimeMs)

            if (
                chunkNumber == 1L ||
                chunkNumber % 100L == 0L ||
                processingTimeMs >= 100L
            ) {
                Log.d(
                    TAG,
                    "Audio processed: chunks=$chunkNumber, " +
                            "bytes=${processedByteCount.get()}, " +
                            "rms=${"%.5f".format(Locale.US, rms)}, peak=$peak, " +
                            "processingMs=$processingTimeMs, detected=$detected"
                )
            }

            if (detected) {
                detectedWakeWordCount.incrementAndGet()
                lastDetectionAtMillis = System.currentTimeMillis()
                Log.i(
                    TAG,
                    "Detector reported a wake-word match: phrase=$wakeWord, " +
                            "chunk=$chunkNumber, processingMs=$processingTimeMs"
                )
                VoiceDiagnostics.recordWakeWordDetected(wakeWord)
                handleDetection()
            }
        } catch (error: LinkageError) {
            val message = "Sherpa native runtime failed during audio processing: " +
                    (error.message ?: error.javaClass.simpleName)
            failedChunkCount.incrementAndGet()
            VoiceDiagnostics.recordAudioChunkFailed(message)
            Log.e(TAG, message, error)
            stopListeningAfterDetectorError(message)
        } catch (exception: Exception) {
            val message = exception.message
                ?: "Wake-word audio processing failed."
            failedChunkCount.incrementAndGet()
            VoiceDiagnostics.recordAudioChunkFailed(message)
            Log.e(
                TAG,
                "Audio processing failed; stopping detector to avoid a false listening state.",
                exception
            )
            stopListeningAfterDetectorError(message)
        }
    }

    /**
     * Computes normalized RMS and absolute peak for signed 16-bit
     * little-endian PCM. Values are diagnostics only.
     */
    private fun measurePcmLevel(pcm: ByteArray): Pair<Double, Int> {
        var sumSquares = 0.0
        var peak = 0
        val sampleCount = pcm.size / BYTES_PER_SAMPLE
        var index = 0

        while (index + 1 < pcm.size) {
            val low = pcm[index].toInt() and 0xFF
            val high = pcm[index + 1].toInt()
            val sample = ((high shl 8) or low).toShort().toInt()
            val magnitude = abs(sample)
            if (magnitude > peak) peak = magnitude
            val normalized = sample / 32768.0
            sumSquares += normalized * normalized
            index += BYTES_PER_SAMPLE
        }

        val rms = if (sampleCount > 0) {
            sqrt(sumSquares / sampleCount)
        } else {
            0.0
        }
        return rms to peak
    }

    private fun stopListeningAfterDetectorError(message: String) {
        val wasListening = isListening.getAndSet(false)

        synchronized(audioLock) {
            clearPendingWakeAudioLocked()
            try {
                detector?.reset()
            } catch (resetError: LinkageError) {
                Log.e(
                    TAG,
                    "Native detector reset after processing failure also failed",
                    resetError
                )
            } catch (resetException: Exception) {
                Log.e(
                    TAG,
                    "Detector reset after processing failure also failed",
                    resetException
                )
            }
        }

        if (wasListening) {
            try {
                onListeningStopped?.invoke()
            } catch (callbackException: Exception) {
                Log.e(
                    TAG,
                    "Listening-stop callback failed after detector error",
                    callbackException
                )
            }
        }
        reportError(message)
    }

    private fun resetAudioDiagnostics() {
        processedChunkCount.set(0L)
        processedByteCount.set(0L)
        failedChunkCount.set(0L)
        detectedWakeWordCount.set(0L)
        invalidPcmChunkCount.set(0L)
        lastDetectionAtMillis = 0L
        lastAudioAtMillis = 0L
        lastProcessingTimeMillis = 0L
        lastAudioRms = 0.0
        lastAudioPeak = 0
    }

    /**
     * Called immediately after detect() reports a match.
     *
     * Captured phrase audio is optional compatibility data:
     * 1. Retrieve it if the detector provides it.
     * 2. Store it for legacy callers.
     * 3. Reset the streaming detector.
     * 4. Notify WakeWordManager regardless of whether audio was available.
     *
     * Wake activation is based on the exact Sherpa keyword match, not audio
     * capture or speaker verification.
     */
    private fun handleDetection() {
        var resetError: String? = null
        var phrase: String? = null

        synchronized(audioLock) {
            if (
                !isListening.get() ||
                !isDetectionEnabled.get() ||
                !isInitialized.get()
            ) {
                return
            }

            val currentTime = System.currentTimeMillis()
            if (currentTime - lastDetectionTime < cooldownMillis) {
                return
            }

            lastDetectionTime = currentTime
            val currentDetector = detector
            if (currentDetector == null) {
                resetError = "Wake-word detector is unavailable."
            } else {
                try {
                    // Captured PCM is optional compatibility data only.
                    // A successful exact Sherpa keyword match must activate Kutty
                    // even when the detector does not provide an audio snapshot.
                    val capturedAudio = currentDetector.consumeMatchedAudio()

                    clearPendingWakeAudioLocked()
                    pendingWakeAudio = capturedAudio
                        ?.takeIf { it.isNotEmpty() }

                    // Reset the streaming decoder after retrieving any optional
                    // audio snapshot, then dispatch the phrase match.
                    currentDetector.reset()
                    phrase = wakeWord
                } catch (error: LinkageError) {
                    resetError =
                        "Sherpa native runtime failed while handing off wake audio: " +
                                (error.message ?: error.javaClass.simpleName)
                    clearPendingWakeAudioLocked()
                    Log.e(TAG, resetError ?: "Native wake-audio handoff failed.", error)
                } catch (exception: Exception) {
                    resetError = exception.message
                        ?: "Unable to retrieve captured wake phrase audio."
                    clearPendingWakeAudioLocked()
                    Log.e(
                        TAG,
                        "Wake phrase audio retrieval/reset failed.",
                        exception
                    )
                }
            }
        }

        if (resetError != null) {
            stopListeningAfterDetectorError(resetError!!)
            return
        }

        val detectedPhrase = phrase ?: return
        Log.i(
            TAG,
            "Exact Sherpa keyword match; dispatching activation: $detectedPhrase, " +
                    "matchedAudioAvailable=${synchronized(audioLock) { pendingWakeAudio != null }}"
        )

        try {
            val callback = onWakeWordDetected
                ?: throw IllegalStateException("Wake-word activation callback is not connected.")
            callback.invoke(detectedPhrase)
        } catch (exception: Exception) {
            synchronized(audioLock) {
                clearPendingWakeAudioLocked()
            }
            Log.e(TAG, "Wake-word detection callback failed", exception)
            reportError(
                exception.message ?: "Wake-word callback failed."
            )
        }
    }

    /**
     * Transfers ownership of the captured PCM16 wake-phrase audio to caller.
     * Call this from WakeWordManager's wake-word callback.
     *
     * The returned array is no longer held by WakeWordEngine.
     */
    fun consumeMatchedAudio(): ByteArray? {
        return synchronized(audioLock) {
            val audio = pendingWakeAudio
            pendingWakeAudio = null
            audio
        }
    }

    private fun clearPendingWakeAudioLocked() {
        pendingWakeAudio?.fill(0)
        pendingWakeAudio = null
    }

    private fun clearPendingWakeAudioSafely() {
        synchronized(audioLock) {
            clearPendingWakeAudioLocked()
        }
    }

    fun stopListening() {
        val wasListening = isListening.getAndSet(false)
        if (!wasListening) return

        try {
            synchronized(audioLock) {
                clearPendingWakeAudioLocked()
                detector?.reset()
            }
        } catch (error: LinkageError) {
            Log.e(TAG, "Native detector reset failed while stopping", error)
            lastError = "Sherpa native reset failed: " +
                    (error.message ?: error.javaClass.simpleName)
        } catch (exception: Exception) {
            Log.e(TAG, "Detector reset failed", exception)
            lastError = exception.message
                ?: "Detector reset failed while stopping."
        }

        Log.d(TAG, "Wake-word listening stopped")
        try {
            onListeningStopped?.invoke()
        } catch (exception: Exception) {
            Log.e(TAG, "Listening-stop callback failed", exception)
        }
    }

    fun enableDetection() {
        isDetectionEnabled.set(true)
        lastError = null
    }

    fun disableDetection() {
        isDetectionEnabled.set(false)
        stopListening()
    }

    fun isDetectionEnabled(): Boolean = isDetectionEnabled.get()

    fun setCooldown(milliseconds: Long): Boolean {
        if (milliseconds !in 500L..10000L) {
            lastError = "Cooldown must be between 500 and 10000 milliseconds."
            return false
        }
        cooldownMillis = milliseconds
        return true
    }

    fun isListening(): Boolean = isListening.get()
    fun isInitialized(): Boolean = isInitialized.get()
    fun getLastError(): String? = lastError

    fun getStatus(): Map<String, Any?> = mapOf(
        "initialized" to isInitialized(),
        "listening" to isListening(),
        "enabled" to isDetectionEnabled(),
        "wakeWord" to wakeWord,
        "sampleRate" to SAMPLE_RATE,
        "channels" to 1,
        "bitsPerSample" to 16,
        "cooldownMilliseconds" to cooldownMillis,
        "lastDetectionTimeMillis" to lastDetectionTime,
        "detector" to if (sherpaModelConfig != null) "sherpa-onnx" else "custom",
        "processedAudioChunks" to processedChunkCount.get(),
        "processedAudioBytes" to processedByteCount.get(),
        "failedAudioChunks" to failedChunkCount.get(),
        "detectedWakeWordCount" to detectedWakeWordCount.get(),
        "invalidPcmChunkCount" to invalidPcmChunkCount.get(),
        "lastDetectionAtMillis" to lastDetectionAtMillis,
        "lastAudioAtElapsedRealtimeMillis" to lastAudioAtMillis,
        "lastProcessingTimeMillis" to lastProcessingTimeMillis,
        "lastAudioRms" to lastAudioRms,
        "lastAudioPeak" to lastAudioPeak,
        "hasPendingMatchedAudio" to synchronized(audioLock) {
            pendingWakeAudio?.isNotEmpty() == true
        },
        "lastError" to lastError
    )

    private fun reportError(message: String) {
        lastError = message
        Log.e(TAG, message)
        try {
            onError?.invoke(message)
        } catch (exception: Exception) {
            Log.e(TAG, "Error callback failed", exception)
        }
    }

    @Synchronized
    fun release() {
        stopListening()
        releaseDetector()
        onWakeWordDetected = null
        onError = null
        onListeningStarted = null
        onListeningStopped = null
        Log.d(TAG, "Wake-word engine released")
    }

    @Synchronized
    private fun releaseDetector() {
        isListening.set(false)

        synchronized(audioLock) {
            clearPendingWakeAudioLocked()

            val oldDetector = detector
            detector = null
            sherpaModelConfig = null
            isInitialized.set(false)

            try {
                oldDetector?.release()
            } catch (error: LinkageError) {
                Log.e(TAG, "Native detector release failed", error)
            } catch (exception: Exception) {
                Log.e(TAG, "Detector release failed", exception)
            }
        }
    }
}
