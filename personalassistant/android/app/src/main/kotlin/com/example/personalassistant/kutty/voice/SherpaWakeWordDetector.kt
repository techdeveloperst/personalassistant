package com.example.personalassistant.kutty.voice

import android.content.res.AssetManager
import android.os.SystemClock
import android.util.Log
import com.k2fsa.sherpa.onnx.FeatureConfig
import com.k2fsa.sherpa.onnx.KeywordSpotter
import com.k2fsa.sherpa.onnx.KeywordSpotterConfig
import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig
import java.util.Locale

/**
 * Offline streaming keyword detector powered by sherpa-onnx.
 *
 * Input:
 * - 16 kHz
 * - Mono
 * - Signed PCM 16-bit little-endian
 *
 * Only a complete normalized match of the configured custom wake phrase
 * is accepted. Substring and partial-phrase matches are rejected.
 *
 * A short audio segment is retained for compatibility with existing callers;
 * wake-word activation does not require speaker verification.
 *
 * This class does not own the microphone.
 */
class SherpaWakeWordDetector(
    private val assetManager: AssetManager,
    private val modelConfig: SherpaWakeWordModelConfig
) : WakeWordEngine.LocalPhraseDetector {

    companion object {
        private const val TAG = "SherpaWakeWordDetector"

        private const val SAMPLE_RATE = 16000
        private const val BYTES_PER_SAMPLE = 2

        // Retain recent audio only for compatibility with existing callers.
        // Wake-word activation does not depend on speaker verification.
        private const val CAPTURE_DURATION_MS = 2500

        private const val MAX_CAPTURE_BYTES =
            SAMPLE_RATE * BYTES_PER_SAMPLE *
                    CAPTURE_DURATION_MS / 1000

        private const val EMPTY_RESULT_LOG_INTERVAL = 50
    }

    @Volatile
    var initializationError: String? = null
        private set

    private var keywordSpotter: KeywordSpotter? = null
    private var stream: OnlineStream? = null

    private var activePhrase: String = ""

    // Recent audio circular buffer.
    private val recentAudioBuffer =
        ByteArray(MAX_CAPTURE_BYTES)

    private var recentWritePosition = 0
    private var recentByteCount = 0

    // Completed matched audio, waiting for one-time retrieval.
    private var matchedAudio: ByteArray? = null

    @Volatile
    private var lastMatchedPhrase: String? = null

    private var detectCallCount = 0L
    private var emptyResultCount = 0L
    private var decodedFrameCount = 0L
    private var nonMatchingKeywordCount = 0L

    @Volatile private var lastRawKeyword: String? = null
    @Volatile private var lastNormalizedKeyword: String? = null
    @Volatile private var lastDetectionMessage: String? = null
    @Volatile private var lastDecodedFrames = 0
    @Volatile private var lastAudioRms = 0.0
    @Volatile private var lastAudioPeak = 0
    @Volatile private var lastMatchAtElapsedRealtime = 0L

    /**
     * Initializes the Sherpa keyword spotter.
     */
    @Synchronized
    override fun initialize(): Boolean {

        release()

        var createdSpotter: KeywordSpotter? = null
        var createdStream: OnlineStream? = null

        return try {

            val directory =
                modelConfig.modelDirectory.trim('/')

            require(directory.isNotBlank()) {
                "Wake-word model directory is not configured."
            }

            require(modelConfig.encoderFile.isNotBlank()) {
                "Encoder filename is empty."
            }

            require(modelConfig.decoderFile.isNotBlank()) {
                "Decoder filename is empty."
            }

            require(modelConfig.joinerFile.isNotBlank()) {
                "Joiner filename is empty."
            }

            require(modelConfig.tokensFile.isNotBlank()) {
                "Tokens filename is empty."
            }

            require(modelConfig.keywordsFile.isNotBlank()) {
                "Keywords filename is empty."
            }

            require(modelConfig.numThreads >= 1) {
                "Sherpa thread count must be at least one."
            }

            require(modelConfig.maxActivePaths >= 1) {
                "maxActivePaths must be at least one."
            }

            require(
                modelConfig.keywordsScore.isFinite() &&
                        modelConfig.keywordsScore >= 0f
            ) {
                "keywordsScore must be a finite non-negative number."
            }

            require(
                modelConfig.keywordsThreshold.isFinite() &&
                        modelConfig.keywordsThreshold in 0f..1f
            ) {
                "keywordsThreshold must be between 0 and 1."
            }

            require(modelConfig.numTrailingBlanks >= 0) {
                "numTrailingBlanks cannot be negative."
            }

            val expectedPhrase =
                normalize(modelConfig.expectedWakePhrase)

            require(expectedPhrase.isNotBlank()) {
                "Expected wake phrase is empty."
            }

            val requiredAssets = listOf(
                modelConfig.encoderFile,
                modelConfig.decoderFile,
                modelConfig.joinerFile,
                modelConfig.tokensFile,
                modelConfig.keywordsFile
            )

            requiredAssets.forEach { file ->

                val assetPath = modelConfig.assetPath(file)

                assetManager.open(assetPath).use { input ->

                    require(input.read() != -1) {
                        "Model asset is empty: $assetPath"
                    }
                }
            }

            // The runtime phrase must exist in the actual Sherpa keyword file.
            // This catches settings/model mismatches before microphone listening starts.
            val keywordAssetPath = modelConfig.assetPath(modelConfig.keywordsFile)
            val keywordLines = assetManager.open(keywordAssetPath)
                .bufferedReader(Charsets.UTF_8)
                .useLines { lines ->
                    lines.map { it.substringBefore('#').trim() }
                        .filter { it.isNotEmpty() }
                        .toList()
                }

            val configuredKeywordExists = keywordLines.any { keywordLine ->
                normalize(keywordLine) == expectedPhrase
            }

            require(configuredKeywordExists) {
                "Configured wake phrase '${modelConfig.expectedWakePhrase}' " +
                        "(normalized='$expectedPhrase') was not found in keyword asset " +
                        "'$keywordAssetPath'. Available keywords=${keywordLines.joinToString(" | ")}"
            }

            val onlineModel = OnlineModelConfig(
                transducer = OnlineTransducerModelConfig(
                    encoder = modelConfig.assetPath(
                        modelConfig.encoderFile
                    ),
                    decoder = modelConfig.assetPath(
                        modelConfig.decoderFile
                    ),
                    joiner = modelConfig.assetPath(
                        modelConfig.joinerFile
                    )
                ),
                tokens = modelConfig.assetPath(
                    modelConfig.tokensFile
                ),
                numThreads = modelConfig.numThreads,
                debug = false,
                provider = "cpu",
                modelType = modelConfig.modelType
            )

            val kwsConfig = KeywordSpotterConfig(
                featConfig = FeatureConfig(
                    sampleRate = SAMPLE_RATE,
                    featureDim = 80
                ),
                modelConfig = onlineModel,
                maxActivePaths = modelConfig.maxActivePaths,
                keywordsFile = modelConfig.assetPath(
                    modelConfig.keywordsFile
                ),
                keywordsScore = modelConfig.keywordsScore,
                keywordsThreshold = modelConfig.keywordsThreshold,
                numTrailingBlanks = modelConfig.numTrailingBlanks
            )

            val spotter = KeywordSpotter(
                assetManager = assetManager,
                config = kwsConfig
            )
            createdSpotter = spotter

            val audioStream = spotter.createStream()
            createdStream = audioStream

            keywordSpotter = spotter
            stream = audioStream

            activePhrase = expectedPhrase

            detectCallCount = 0L
            emptyResultCount = 0L
            decodedFrameCount = 0L
            nonMatchingKeywordCount = 0L
            lastRawKeyword = null
            lastNormalizedKeyword = null
            lastDetectionMessage = "Initialized; waiting for PCM audio."
            lastDecodedFrames = 0
            lastAudioRms = 0.0
            lastAudioPeak = 0
            lastMatchAtElapsedRealtime = 0L

            clearRecentAudio()
            clearMatchedAudio()

            initializationError = null

            Log.i(
                TAG,
                "Initialized Sherpa keyword detector. " +
                        "phrase=$activePhrase, " +
                        "modelType=${modelConfig.modelType}, " +
                        "threads=${modelConfig.numThreads}, " +
                        "threshold=${modelConfig.keywordsThreshold}, " +
                        "keywordsScore=${modelConfig.keywordsScore}, " +
                        "trailingBlanks=${modelConfig.numTrailingBlanks}, " +
                        "keywordLines=${keywordLines.joinToString(" | ")}, " +
                        "assets=$directory"
            )

            true

        } catch (error: LinkageError) {
            initializationError =
                "Sherpa native library loading failed: " +
                        (error.message ?: error.javaClass.simpleName)

            Log.e(TAG, initializationError ?: "Sherpa native library error.", error)

            // Attempt best-effort cleanup. Cleanup helpers catch LinkageError
            // independently so a broken JNI runtime cannot crash this path.
            safeReleaseStream(createdStream)
            safeReleaseSpotter(createdSpotter)
            stream = null
            keywordSpotter = null
            activePhrase = ""
            clearRecentAudio()
            clearMatchedAudio()
            false

        } catch (exception: Exception) {
            initializationError = exception.message
                ?: "Unable to initialize Sherpa keyword detector."

            Log.e(
                TAG,
                initializationError ?: "Initialization failed.",
                exception
            )

            safeReleaseStream(createdStream)
            safeReleaseSpotter(createdSpotter)
            stream = null
            keywordSpotter = null
            activePhrase = ""
            clearRecentAudio()
            clearMatchedAudio()
            false
        }
    }

    /**
     * Processes one PCM audio chunk.
     *
     * Every incoming chunk is submitted to Sherpa exactly once.
     *
     * Returns true only when the configured keyword is detected.
     */
    @Synchronized
    override fun detect(
        pcmAudio: ByteArray,
        sampleRate: Int,
        wakePhrase: String
    ): Boolean {

        require(sampleRate == SAMPLE_RATE) {
            val message = "Invalid audio sample rate: expected $SAMPLE_RATE Hz, received $sampleRate Hz."
            lastDetectionMessage = message
            Log.e(TAG, message)
            message
        }

        require(pcmAudio.size % BYTES_PER_SAMPLE == 0) {
            val message = "Invalid PCM16 chunk: odd byte count=${pcmAudio.size}."
            lastDetectionMessage = message
            Log.e(TAG, message)
            message
        }

        val spotter = keywordSpotter
            ?: throw IllegalStateException(
                "Sherpa keyword spotter is not initialized."
            )

        val audioStream = stream
            ?: throw IllegalStateException(
                "Sherpa audio stream is not initialized."
            )

        val requestedPhrase = normalize(wakePhrase)

        require(requestedPhrase == activePhrase) {
            val message = "Wake phrase setting mismatch. " +
                    "Sherpa configured='$activePhrase', requested='$requestedPhrase'."
            lastDetectionMessage = message
            Log.e(TAG, message)
            message
        }

        val sampleCount =
            pcmAudio.size / BYTES_PER_SAMPLE

        if (sampleCount == 0) {
            return false
        }

        val samples = FloatArray(sampleCount)

        try {

            // Save this chunk in the rolling audio buffer before
            // keyword decoding, so the audio that triggered the
            // detection is included in the captured segment.
            appendRecentAudio(pcmAudio)

            // Decode PCM16 little-endian.
            var byteIndex = 0

            for (index in samples.indices) {

                val low =
                    pcmAudio[byteIndex].toInt() and 0xFF

                val high =
                    pcmAudio[byteIndex + 1].toInt()

                val signedSample =
                    ((high shl 8) or low).toShort()

                samples[index] =
                    signedSample / 32768.0f

                byteIndex += BYTES_PER_SAMPLE
            }

            detectCallCount++

            audioStream.acceptWaveform(
                samples,
                SAMPLE_RATE
            )

            // Drain every encoder/decoder frame made available by this audio
            // chunk before reading the streaming KWS result. Reading the result
            // inside the loop can observe an intermediate empty result and can
            // reset the stream before all currently-ready frames are decoded.
            var decodedFrames = 0
            while (spotter.isReady(audioStream)) {
                spotter.decode(audioStream)
                decodedFrames++
            }

            // Read once after all ready frames have been decoded. Keep the raw
            // Sherpa keyword for diagnostics and apply exact full-phrase
            // normalization below; never accept a partial/substring result.
            val keyword = spotter.getResult(audioStream).keyword
            if (keyword.isNotBlank()) {
                spotter.reset(audioStream)
            }

            lastDecodedFrames = decodedFrames
            decodedFrameCount += decodedFrames.toLong()

            val audioLevel = measurePcmLevel(pcmAudio)
            lastAudioRms = audioLevel.first
            lastAudioPeak = audioLevel.second

            if (keyword.isBlank()) {
                if (detectCallCount % EMPTY_RESULT_LOG_INTERVAL == 0L &&
                    (lastAudioRms < 0.008 || lastAudioPeak < 500)
                ) {
                    Log.w(
                        TAG,
                        "Input level is very low for wake-word detection: " +
                                "rms=${"%.5f".format(Locale.US, lastAudioRms)}, " +
                                "peak=$lastAudioPeak. Check microphone gain, distance, " +
                                "and PCM scaling; audio is still being passed to Sherpa."
                    )
                }
                emptyResultCount++
                lastDetectionMessage = "No keyword result; detector is still listening."

                if (detectCallCount % EMPTY_RESULT_LOG_INTERVAL == 0L) {
                    Log.d(
                        TAG,
                        "No keyword result yet. " +
                                "calls=$detectCallCount, " +
                                "emptyResults=$emptyResultCount, " +
                                "decodedFrames=$decodedFrames, " +
                                "totalDecodedFrames=$decodedFrameCount, " +
                                "audioRms=${"%.5f".format(Locale.US, lastAudioRms)}, " +
                                "audioPeak=$lastAudioPeak, " +
                                "expected='$activePhrase'"
                    )
                }

                return false
            }

            val normalizedKeyword = normalize(keyword)
            val matched = isExpectedKeyword(keyword, activePhrase)

            lastRawKeyword = keyword
            lastNormalizedKeyword = normalizedKeyword

            Log.i(
                TAG,
                "Keyword result: raw='$keyword', " +
                        "normalized='$normalizedKeyword', " +
                        "expected='$activePhrase', " +
                        "matched=$matched, " +
                        "decodedFrames=$decodedFrames, " +
                        "audioRms=${"%.5f".format(Locale.US, lastAudioRms)}, " +
                        "audioPeak=$lastAudioPeak"
            )

            if (matched) {
                // Preserve matched audio for the compatibility API. Activation
                // itself does not depend on this audio or speaker verification.
                if (matchedAudio == null) {
                    matchedAudio = snapshotRecentAudio()
                    lastMatchedPhrase = activePhrase
                    lastMatchAtElapsedRealtime = SystemClock.elapsedRealtime()

                    lastDetectionMessage = "Exact custom wake phrase matched: '$keyword'."

                    Log.i(
                        TAG,
                        "Exact wake phrase matched. " +
                                "phrase='$activePhrase', " +
                                "capturedBytes=${matchedAudio?.size ?: 0}, " +
                                "durationMs=${(matchedAudio?.size ?: 0) * 1000L /
                                        (SAMPLE_RATE * BYTES_PER_SAMPLE)}"
                    )
                } else {
                    lastDetectionMessage =
                        "Exact wake phrase matched, but an earlier match is still pending consumption."
                    Log.w(TAG, lastDetectionMessage ?: "Pending matched audio was not consumed.")
                }
            } else {
                nonMatchingKeywordCount++
                lastDetectionMessage =
                    "Rejected non-matching keyword: '$keyword' (normalized='$normalizedKeyword')."
                Log.w(
                    TAG,
                    "$lastDetectionMessage Expected complete phrase='$activePhrase'."
                )
            }

            // A keyword result has already caused an immediate stream reset
            // inside the decode loop. Clear the rolling capture buffer now.
            clearRecentAudio()

            return matched

        } catch (error: LinkageError) {
            initializationError =
                "Sherpa native audio processing failed: " +
                        (error.message ?: error.javaClass.simpleName)
            lastDetectionMessage = initializationError

            Log.e(TAG, initializationError ?: "Sherpa native processing error.", error)

            // Fail closed: native failure must never become a wake-word match.
            // Attempt to release both native objects even if one cleanup fails.
            val failedStream = stream
            val failedSpotter = keywordSpotter
            stream = null
            keywordSpotter = null
            activePhrase = ""
            safeReleaseStream(failedStream)
            safeReleaseSpotter(failedSpotter)
            clearRecentAudio()
            clearMatchedAudio()
            return false

        } finally {
            samples.fill(0f)
        }
    }

    /**
     * Returns a snapshot of detector diagnostics for VoiceChannel/UI logging.
     * Values are diagnostic only and do not alter detection behavior.
     */
    @Synchronized
    fun getDiagnostics(): Map<String, Any?> = mapOf(
        "initialized" to (keywordSpotter != null && stream != null),
        "configuredWakePhrase" to activePhrase,
        "configuredWakePhraseRaw" to modelConfig.expectedWakePhrase,
        "lastRawKeyword" to lastRawKeyword,
        "lastNormalizedKeyword" to lastNormalizedKeyword,
        "lastDetectionMessage" to lastDetectionMessage,
        "detectCallCount" to detectCallCount,
        "emptyResultCount" to emptyResultCount,
        "decodedFrameCount" to decodedFrameCount,
        "lastDecodedFrames" to lastDecodedFrames,
        "nonMatchingKeywordCount" to nonMatchingKeywordCount,
        "lastAudioRms" to lastAudioRms,
        "lastAudioPeak" to lastAudioPeak,
        "lastMatchAtElapsedRealtimeMillis" to lastMatchAtElapsedRealtime,
        "hasPendingMatchedAudio" to (matchedAudio != null),
        "pendingMatchedAudioBytes" to (matchedAudio?.size ?: 0),
        "initializationError" to initializationError
    )

    /**
     * Retrieves the captured audio for the most recently detected
     * configured wake phrase.
     *
     * This is a one-time operation:
     * - Returns a copy of the captured PCM audio.
     * - Clears the internally stored matched audio.
     * - Returns null if no unconsumed match is available.
     *
     * This compatibility audio is optional and is not required for activation.
     */
    @Synchronized
    override fun consumeMatchedAudio(): ByteArray? {

        val audio = matchedAudio ?: return null

        matchedAudio = null

        val result = audio.copyOf()

        audio.fill(0)

        Log.i(
            TAG,
            "Matched wake phrase audio consumed. " +
                    "bytes=${result.size}"
        )

        return result
    }

    /**
     * Returns the phrase associated with the pending audio.
     */
    @Synchronized
    fun getLastMatchedPhrase(): String? {
        if (matchedAudio == null) {
            return null
        }
        return lastMatchedPhrase
    }

    /**
     * Returns whether captured wake phrase audio is waiting.
     */
    @Synchronized
    fun hasMatchedAudio(): Boolean {
        return matchedAudio != null
    }

    /**
     * Resets the Sherpa streaming decoder.
     *
     * Pending matched audio is deliberately preserved so an existing
     * compatibility caller can retrieve it after a decoder reset.
     */
    @Synchronized
    override fun reset() {

        val spotter = keywordSpotter ?: return
        val audioStream = stream ?: return

        spotter.reset(audioStream)

        clearRecentAudio()

        Log.d(
            TAG,
            "Keyword detector reset."
        )
    }

    /**
     * Measures signed PCM16 level for diagnostics.
     * Returns normalized RMS (0.0..1.0) and absolute peak (0..32768).
     */
    private fun measurePcmLevel(pcmAudio: ByteArray): Pair<Double, Int> {
        if (pcmAudio.size < BYTES_PER_SAMPLE) return 0.0 to 0

        var sumSquares = 0.0
        var peak = 0
        var samples = 0
        var index = 0

        while (index + 1 < pcmAudio.size) {
            val low = pcmAudio[index].toInt() and 0xFF
            val high = pcmAudio[index + 1].toInt()
            val sample = ((high shl 8) or low).toShort().toInt()
            val magnitude = kotlin.math.abs(sample)

            if (magnitude > peak) peak = magnitude
            sumSquares += sample.toDouble() * sample.toDouble()
            samples++
            index += BYTES_PER_SAMPLE
        }

        val rms = if (samples == 0) 0.0 else
            kotlin.math.sqrt(sumSquares / samples) / 32768.0

        return rms to peak
    }

    /**
     * Appends PCM data to the rolling capture buffer.
     *
     * Keeps only the most recent CAPTURE_DURATION_MS of audio.
     */
    private fun appendRecentAudio(
        pcmAudio: ByteArray
    ) {

        if (pcmAudio.isEmpty()) {
            return
        }

        // If a chunk is larger than the buffer, keep its newest portion.
        val sourceOffset = if (
            pcmAudio.size > recentAudioBuffer.size
        ) {
            pcmAudio.size - recentAudioBuffer.size
        } else {
            0
        }

        val bytesToAppend =
            pcmAudio.size - sourceOffset

        for (index in 0 until bytesToAppend) {

            recentAudioBuffer[recentWritePosition] =
                pcmAudio[sourceOffset + index]

            recentWritePosition =
                (recentWritePosition + 1) %
                        recentAudioBuffer.size
        }

        recentByteCount = minOf(
            recentAudioBuffer.size,
            recentByteCount + bytesToAppend
        )
    }

    /**
     * Creates a chronological snapshot of recent audio.
     *
     * The returned audio is signed PCM16 little-endian.
     */
    private fun snapshotRecentAudio(): ByteArray? {

        if (recentByteCount <= 0) {
            return null
        }

        val result = ByteArray(recentByteCount)

        val startPosition =
            (
                    recentWritePosition -
                            recentByteCount +
                            recentAudioBuffer.size
                    ) % recentAudioBuffer.size

        for (index in 0 until recentByteCount) {

            val sourceIndex =
                (startPosition + index) %
                        recentAudioBuffer.size

            result[index] =
                recentAudioBuffer[sourceIndex]
        }

        return result
    }

    /**
     * Clears the rolling audio buffer.
     */
    private fun clearRecentAudio() {

        recentAudioBuffer.fill(0)

        recentWritePosition = 0
        recentByteCount = 0
    }

    /**
     * Clears unconsumed matched audio.
     */
    private fun clearMatchedAudio() {

        matchedAudio?.fill(0)

        matchedAudio = null
        lastMatchedPhrase = null
    }

    /**
     * Releases native resources and clears captured audio.
     */
    @Synchronized
    override fun release() {
        // Release the stream before the spotter. Each cleanup is isolated so
        // failure of one native release does not prevent the other attempt.
        safeReleaseStream(stream)
        stream = null

        safeReleaseSpotter(keywordSpotter)
        keywordSpotter = null

        activePhrase = ""
        detectCallCount = 0L
        emptyResultCount = 0L
        decodedFrameCount = 0L
        nonMatchingKeywordCount = 0L
        lastRawKeyword = null
        lastNormalizedKeyword = null
        lastDetectionMessage = "Detector released."
        lastDecodedFrames = 0
        lastAudioRms = 0.0
        lastAudioPeak = 0
        lastMatchAtElapsedRealtime = 0L

        clearRecentAudio()
        clearMatchedAudio()
        initializationError = null

        Log.d(TAG, "Sherpa keyword detector released.")
    }

    private fun safeReleaseStream(value: OnlineStream?) {
        try {
            value?.release()
        } catch (error: LinkageError) {
            Log.e(TAG, "Native stream cleanup failed after initialization error.", error)
        } catch (exception: Exception) {
            Log.w(TAG, "Stream cleanup failed after initialization error.", exception)
        }
    }

    private fun safeReleaseSpotter(value: KeywordSpotter?) {
        try {
            value?.release()
        } catch (error: LinkageError) {
            Log.e(TAG, "Native spotter cleanup failed after initialization error.", error)
        } catch (exception: Exception) {
            Log.w(TAG, "Spotter cleanup failed after initialization error.", exception)
        }
    }

    /**
     * Compares complete normalized keyword phrases.
     *
     * Whitespace, punctuation and SentencePiece markers are ignored.
     * The complete normalized phrase must match; substring matches are rejected.
     */
    private fun isExpectedKeyword(
        result: String,
        expected: String
    ): Boolean {

        val normalizedResult = normalize(result)
        val normalizedExpected = normalize(expected)
        return normalizedResult.isNotBlank() &&
                normalizedResult == normalizedExpected
    }

    /**
     * Normalizes keyword text for comparison.
     */
    private fun normalize(
        value: String
    ): String {

        return value.trim()
            .lowercase(Locale.ROOT)
            .replace(Regex("[^\\p{L}\\p{N}]"), "")
    }
}