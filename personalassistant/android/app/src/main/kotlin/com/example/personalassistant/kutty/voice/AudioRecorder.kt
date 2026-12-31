
package com.example.personalassistant.kutty.voice

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.util.Log
import androidx.core.content.ContextCompat
import java.util.concurrent.atomic.AtomicBoolean

class AudioRecorder(
    private val context: Context
) {

    companion object {
        private const val TAG = "KuttyAudioRecorder"

        const val SAMPLE_RATE = 16000
        const val CHANNEL_COUNT = 1
        const val BITS_PER_SAMPLE = 16

        // 3200 bytes = approximately 100 ms at 16 kHz, mono, PCM 16-bit.
        private const val READ_BUFFER_SIZE = 3200
    }

    private var audioRecord: AudioRecord? = null
    private var recordingThread: Thread? = null

    private val isRecording = AtomicBoolean(false)
    private val sessionActive = AtomicBoolean(false)

    // Lightweight stream-health counters. These contain no audio content.
    private val chunksRead = java.util.concurrent.atomic.AtomicLong(0L)
    private val bytesCaptured = java.util.concurrent.atomic.AtomicLong(0L)
    private val chunksDelivered = java.util.concurrent.atomic.AtomicLong(0L)
    private val bytesDelivered = java.util.concurrent.atomic.AtomicLong(0L)
    private val callbackFailures = java.util.concurrent.atomic.AtomicLong(0L)

    @Volatile
    private var firstPcmDelivered = false

    @Volatile
    private var lastPcmReadAtMs: Long = 0L

    @Volatile
    private var lastAudioAtMs: Long = 0L

    @Volatile
    private var lastAudioRms: Double = 0.0

    @Volatile
    private var lastAudioPeak: Int = 0

    @Volatile
    private var initialized = false

    @Volatile
    private var lastError: String? = null

    @Volatile
    var onAudioData: ((ByteArray) -> Unit)? = null

    @Volatile
    var onError: ((String) -> Unit)? = null

    @Volatile
    var onRecordingStarted: (() -> Unit)? = null

    @Volatile
    var onRecordingStopped: (() -> Unit)? = null

    // ---------------------------------------------------------
    // PERMISSION
    // ---------------------------------------------------------

    fun hasMicrophonePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // INITIALIZATION
    // ---------------------------------------------------------

    @SuppressLint("MissingPermission")
    @Synchronized
    fun initialize(): Boolean {

        // Never create a second AudioRecord while an earlier read thread is alive.
        if (recordingThread?.isAlive == true) {
            lastError = "Previous microphone recording thread is still running; safe restart is blocked."
            Log.e(TAG, lastError ?: "Recording thread is still active.")
            return false
        }

        if (!hasMicrophonePermission()) {
            lastError = "Microphone permission has not been granted."
            return false
        }

        if (
            initialized &&
            audioRecord?.state == AudioRecord.STATE_INITIALIZED &&
            audioRecord?.recordingState != AudioRecord.RECORDSTATE_RECORDING
        ) {
            return true
        }

        if (!releaseRecorder()) {
            lastError = lastError ?: "Previous microphone recorder could not be released."
            Log.e(TAG, lastError ?: "Previous microphone recorder release failed.")
            return false
        }

        return try {
            val minimumBufferSize = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )

            if (minimumBufferSize <= 0) {
                lastError = "Unable to determine microphone buffer size."
                return false
            }

            val requestedBufferSize = maxOf(
                minimumBufferSize * 2,
                READ_BUFFER_SIZE
            )

            // PCM 16-bit audio requires an even number of bytes.
            val bufferSize = if (requestedBufferSize % 2 == 0) {
                requestedBufferSize
            } else {
                requestedBufferSize + 1
            }

            if (!hasMicrophonePermission()) {
                lastError = "Microphone permission has not been granted."
                return false
            }

            val recorder = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                bufferSize
            )

            // Retain ownership before validating state. If release throws, a
            // later cleanup attempt can still find this AudioRecord instance.
            audioRecord = recorder
            initialized = false

            if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                lastError = "Microphone recorder initialization failed."
                val released = releaseRecorder()
                if (!released) {
                    lastError = lastError ?: "Uninitialized microphone recorder could not be released."
                }
                return false
            }

            initialized = true
            lastError = null

            Log.d(
                TAG,
                "Initialized: ${SAMPLE_RATE}Hz, mono, PCM 16-bit"
            )

            true

        } catch (error: LinkageError) {
            lastError = "Native audio runtime failure: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, lastError ?: "Native audio initialization error", error)
            releaseRecorder()
            false

        } catch (exception: SecurityException) {
            lastError = "Microphone permission is required."
            Log.e(TAG, lastError ?: "Permission error", exception)
            releaseRecorder()
            false

        } catch (exception: Exception) {
            lastError = "Unable to initialize microphone recorder."
            Log.e(TAG, lastError ?: "Initialization error", exception)
            releaseRecorder()
            false
        }
    }

    // ---------------------------------------------------------
    // START RECORDING
    // ---------------------------------------------------------

    @SuppressLint("MissingPermission")
    @Synchronized
    fun start(): Boolean {

        val existingThread = recordingThread
        if (existingThread?.isAlive == true && existingThread !== Thread.currentThread()) {
            reportError("Previous microphone recording thread has not terminated; refusing to start a second recorder.")
            return false
        }

        if (isRecording.get()) {
            return true
        }

        if (!hasMicrophonePermission()) {
            reportError("Microphone permission has not been granted.")
            return false
        }

        if (!initialize()) {
            reportError(lastError ?: "Unable to initialize recorder.")
            return false
        }

        val recorder = audioRecord ?: run {
            reportError("Microphone recorder is unavailable.")
            return false
        }

        if (!hasMicrophonePermission()) {
            reportError("Microphone permission has not been granted.")
            releaseRecorder()
            return false
        }

        return try {
            recorder.startRecording()

            if (
                recorder.recordingState !=
                AudioRecord.RECORDSTATE_RECORDING
            ) {
                reportError("Microphone recording could not start.")
                releaseRecorder()
                return false
            }

            chunksRead.set(0L)
            bytesCaptured.set(0L)
            chunksDelivered.set(0L)
            bytesDelivered.set(0L)
            callbackFailures.set(0L)
            firstPcmDelivered = false
            lastPcmReadAtMs = 0L
            lastAudioAtMs = 0L
            lastAudioRms = 0.0
            lastAudioPeak = 0

            isRecording.set(true)
            sessionActive.set(true)
            lastError = null

            startRecordingThread(recorder)

            safelyInvokeCallback("Recording-started callback failed") {
                onRecordingStarted?.invoke()
            }

            Log.d(TAG, "Microphone recording started.")
            true

        } catch (error: LinkageError) {
            reportError(
                "Native audio runtime failure: " +
                        (error.message ?: error.javaClass.simpleName)
            )
            cleanupAfterStartFailure(recorder)
            false

        } catch (exception: SecurityException) {
            reportError("Microphone permission is required.")
            cleanupAfterStartFailure(recorder)
            false

        } catch (exception: Exception) {
            Log.e(TAG, "Recording start failed", exception)
            reportError("Unable to start microphone recording.")
            cleanupAfterStartFailure(recorder)
            false
        }
    }

    private fun cleanupAfterStartFailure(recorder: AudioRecord) {
        isRecording.set(false)
        sessionActive.set(false)

        try {
            if (recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                recorder.stop()
            }
        } catch (exception: Exception) {
            Log.w(TAG, "Unable to stop recorder after start failure", exception)
        }

        releaseRecorder()
    }

    // ---------------------------------------------------------
    // RECORDING THREAD
    // ---------------------------------------------------------

    private fun startRecordingThread(recorder: AudioRecord) {

        val thread = Thread(
            {
                val buffer = ByteArray(READ_BUFFER_SIZE)

                try {
                    while (isRecording.get()) {

                        val bytesRead = try {
                            recorder.read(
                                buffer,
                                0,
                                buffer.size,
                                AudioRecord.READ_BLOCKING
                            )
                        } catch (error: LinkageError) {
                            Log.e(TAG, "Native audio read failure.", error)
                            reportError(
                                "Native audio runtime failure: " +
                                        (error.message ?: error.javaClass.simpleName)
                            )
                            -1
                        } catch (exception: SecurityException) {
                            Log.e(
                                TAG,
                                "Microphone permission was revoked.",
                                exception
                            )
                            reportError("Microphone permission is required.")
                            -1
                        } catch (exception: Exception) {
                            Log.e(TAG, "Audio read failed.", exception)
                            reportError("Unable to read microphone audio.")
                            -1
                        }

                        when {
                            bytesRead > 0 -> {

                                // PCM 16-bit samples must contain complete
                                // 2-byte samples.
                                val validBytes = bytesRead - (bytesRead % 2)

                                if (validBytes > 0 && isRecording.get()) {
                                    val audioData = buffer.copyOf(validBytes)

                                    chunksRead.incrementAndGet()
                                    bytesCaptured.addAndGet(validBytes.toLong())
                                    lastPcmReadAtMs = android.os.SystemClock.elapsedRealtime()

                                    // Measure PCM16 signal levels without retaining or logging
                                    // the captured audio itself.
                                    var sumSquares = 0.0
                                    var peak = 0
                                    var sampleIndex = 0
                                    while (sampleIndex + 1 < validBytes) {
                                        val sample = (
                                                (audioData[sampleIndex].toInt() and 0xFF) or
                                                        (audioData[sampleIndex + 1].toInt() shl 8)
                                                ).toShort().toInt()
                                        val magnitude = kotlin.math.abs(sample)
                                        if (magnitude > peak) peak = magnitude
                                        sumSquares += sample.toDouble() * sample.toDouble()
                                        sampleIndex += 2
                                    }
                                    val sampleCount = validBytes / 2
                                    lastAudioRms = if (sampleCount > 0) {
                                        kotlin.math.sqrt(sumSquares / sampleCount)
                                    } else {
                                        0.0
                                    }
                                    lastAudioPeak = peak

                                    val audioCallback = onAudioData
                                    if (audioCallback == null) {
                                        callbackFailures.incrementAndGet()
                                        reportError("Microphone captured PCM, but no audio consumer is registered.")
                                        isRecording.set(false)
                                        continue
                                    }

                                    try {
                                        // Count delivery only after the consumer returns successfully.
                                        audioCallback.invoke(audioData)
                                        chunksDelivered.incrementAndGet()
                                        bytesDelivered.addAndGet(validBytes.toLong())
                                        lastAudioAtMs = android.os.SystemClock.elapsedRealtime()
                                        if (!firstPcmDelivered) {
                                            firstPcmDelivered = true
                                            Log.i(TAG, "First PCM chunk delivered successfully (${validBytes} bytes).")
                                        }
                                        VoiceDiagnostics.recordAudioChunkReceived(validBytes)
                                        val deliveredCount = chunksDelivered.get()
                                        if (deliveredCount == 1L || deliveredCount % 100L == 0L) {
                                            Log.d(
                                                TAG,
                                                "PCM delivered: chunks=$deliveredCount, " +
                                                        "rms=${java.lang.String.format(java.util.Locale.US, "%.5f", lastAudioRms)}, " +
                                                        "peak=$lastAudioPeak"
                                            )
                                        }
                                    } catch (error: LinkageError) {
                                        callbackFailures.incrementAndGet()
                                        Log.e(TAG, "Native wake-word callback failure.", error)
                                        reportError(
                                            "Native wake-word runtime failure: " +
                                                    (error.message ?: error.javaClass.simpleName)
                                        )
                                        isRecording.set(false)
                                    } catch (exception: Exception) {
                                        callbackFailures.incrementAndGet()
                                        Log.e(TAG, "Audio callback failed; stopping capture to avoid reporting false delivery.", exception)
                                        reportError("Unable to deliver microphone audio to the wake-word consumer.")
                                        isRecording.set(false)
                                    }
                                }
                            }

                            bytesRead == AudioRecord.ERROR_DEAD_OBJECT -> {
                                reportError(
                                    "Microphone connection was interrupted."
                                )
                                isRecording.set(false)
                            }

                            bytesRead == AudioRecord.ERROR_INVALID_OPERATION -> {
                                reportError(
                                    "Invalid microphone recording operation."
                                )
                                isRecording.set(false)
                            }

                            bytesRead == AudioRecord.ERROR_BAD_VALUE -> {
                                reportError(
                                    "Invalid microphone audio buffer."
                                )
                                isRecording.set(false)
                            }

                            bytesRead < 0 -> {
                                reportError(
                                    "Unable to read microphone audio."
                                )
                                isRecording.set(false)
                            }
                        }
                    }
                } finally {
                    // If the read loop exits unexpectedly, keep the public state
                    // consistent and notify the owner once. A normal stop() clears
                    // sessionActive before unblocking read(), so it will not emit
                    // a duplicate stopped callback here.
                    isRecording.set(false)

                    // Keep the Thread reference until a different thread has
                    // joined it. This closes the tiny window where start() could
                    // mistake a thread still executing its finally block as gone.

                    val endedUnexpectedly = sessionActive.getAndSet(false)
                    if (endedUnexpectedly) {
                        Log.w(TAG, "Microphone recording ended unexpectedly.")
                        safelyInvokeCallback("Recording-stopped callback failed") {
                            onRecordingStopped?.invoke()
                        }
                    }

                    Log.d(TAG, "Microphone recording thread finished.")
                }
            },
            "KuttyAudioRecordingThread"
        )

        thread.priority = Thread.NORM_PRIORITY
        recordingThread = thread
        thread.start()
    }

    // ---------------------------------------------------------
    // STOP RECORDING
    // ---------------------------------------------------------

    /**
     * Stops capture and confirms that the blocking AudioRecord.read() thread
     * has exited before reporting success. A false result means the caller
     * MUST NOT hand the microphone to SpeechRecognizer yet.
     */
    @Synchronized
    fun stop(): Boolean {
        val wasSessionActive = sessionActive.getAndSet(false)
        isRecording.set(false)

        val recorder = audioRecord
        val thread = recordingThread

        try {
            if (recorder?.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                recorder.stop()
            }
        } catch (error: LinkageError) {
            lastError = "Native audio stop failure: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, lastError ?: "Native audio stop failure.", error)
        } catch (exception: Exception) {
            Log.w(TAG, "Error stopping AudioRecord; will still verify thread shutdown.", exception)
        }

        if (thread === Thread.currentThread()) {
            // A thread cannot join itself. Signal the recorder to stop, but do
            // not claim that microphone handover is safe until a later caller
            // confirms this thread has exited.
            Log.w(TAG, "stop() was called from the recording thread; shutdown cannot yet be confirmed.")
            return false
        }

        if (thread != null) {
            try {
                thread.join(2000)
            } catch (exception: InterruptedException) {
                Thread.currentThread().interrupt()
                Log.w(TAG, "Interrupted while waiting for recording thread.", exception)
                return false
            }

            // Some device audio drivers do not unblock read() promptly on stop().
            // Releasing the native recorder is a second attempt to unblock it.
            if (thread.isAlive) {
                Log.w(TAG, "Recording thread still alive after AudioRecord.stop(); attempting release to unblock read().")
                // Use the same release path as normal cleanup. It only clears
                // the recorder reference after native release succeeds.
                val forceReleased = releaseRecorder()
                if (!forceReleased) {
                    Log.e(TAG, "Force-release was not confirmed; microphone ownership remains reserved.")
                }
                try {
                    thread.join(2000)
                } catch (exception: InterruptedException) {
                    Thread.currentThread().interrupt()
                    Log.w(TAG, "Interrupted during final recording-thread wait.", exception)
                    return false
                }
            }

            if (thread.isAlive) {
                Log.e(TAG, "Recording thread did not terminate; microphone handover is unsafe.")
                return false
            }
        }

        if (recordingThread === thread) recordingThread = null

        // Do not report a successful handover until native AudioRecord.release()
        // has completed. If the forced-release path already succeeded, there is
        // no recorder left to release; otherwise retry through releaseRecorder().
        if (audioRecord != null && !releaseRecorder()) {
            Log.e(TAG, "AudioRecord release was not confirmed; microphone handover is blocked.")
            return false
        }

        if (wasSessionActive) {
            safelyInvokeCallback("Recording-stopped callback failed") {
                onRecordingStopped?.invoke()
            }
        }

        Log.d(TAG, "Microphone recording stopped and thread termination confirmed.")
        return true
    }

    // ---------------------------------------------------------
    // STATUS
    // ---------------------------------------------------------

    fun isRecording(): Boolean {
        return isRecording.get()
    }

    fun isInitialized(): Boolean {
        return initialized
    }

    fun getLastError(): String? {
        return lastError
    }

    fun getRecordingStatus(): Map<String, Any?> {
        return mapOf(
            "isRecording" to isRecording(),
            "isInitialized" to isInitialized(),
            "hasMicrophonePermission" to hasMicrophonePermission(),
            "sampleRate" to SAMPLE_RATE,
            "channels" to CHANNEL_COUNT,
            "bitsPerSample" to BITS_PER_SAMPLE,
            "audioEncoding" to "PCM_16BIT",
            "chunksRead" to chunksRead.get(),
            "bytesRead" to bytesCaptured.get(),
            "chunksDelivered" to chunksDelivered.get(),
            "bytesDelivered" to bytesDelivered.get(),
            "callbackFailures" to callbackFailures.get(),
            "firstPcmDelivered" to firstPcmDelivered,
            "lastPcmReadAtElapsedRealtimeMs" to lastPcmReadAtMs,
            "lastAudioAtElapsedRealtimeMs" to lastAudioAtMs,
            "lastAudioRms" to lastAudioRms,
            "lastAudioPeak" to lastAudioPeak,
            "lastError" to lastError
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    @Synchronized
    fun release(): Boolean {
        val stopped = stop()
        if (!stopped) {
            Log.e(TAG, "AudioRecorder release incomplete; recording thread is still alive.")
            return false
        }

        onAudioData = null
        onError = null
        onRecordingStarted = null
        onRecordingStopped = null

        Log.d(TAG, "AudioRecorder released.")
        return true
    }

    @Synchronized
    private fun releaseRecorder(): Boolean {
        val recorder = audioRecord ?: run {
            initialized = false
            return true
        }

        return try {
            if (recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                recorder.stop()
            }

            recorder.release()

            // Clear ownership only after native release succeeds.
            if (audioRecord === recorder) {
                audioRecord = null
                initialized = false
            }
            true
        } catch (error: LinkageError) {
            lastError = "Native audio release failure: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, lastError ?: "Native audio release failure.", error)
            false
        } catch (exception: Exception) {
            lastError = exception.message ?: "Recorder cleanup failed."
            Log.e(TAG, "Recorder cleanup failed; retaining recorder reference for retry.", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // ERROR HANDLING
    // ---------------------------------------------------------

    private fun reportError(message: String) {
        lastError = message

        VoiceDiagnostics.recordAudioChunkFailed(message)
        Log.e(TAG, message)

        safelyInvokeCallback("Error callback failed") {
            onError?.invoke(message)
        }
    }

    private inline fun safelyInvokeCallback(
        errorMessage: String,
        callback: () -> Unit
    ) {
        try {
            callback()
        } catch (exception: Exception) {
            Log.e(TAG, errorMessage, exception)
        }
    }
}
