package com.example.personalassistant.kutty.voice

import android.os.SystemClock
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Thread-safe, lightweight diagnostics for Kutty's voice pipeline.
 *
 * This class records metadata only. It never stores PCM audio, transcripts,
 * speaker embeddings, or other biometric content.
 *
 * Use this singleton from AudioRecorder, WakeWordEngine, WakeWordManager,
 * SpeakerVerificationEngine, and VoiceForegroundService.
 */
object VoiceDiagnostics {

    private const val MAX_RECENT_EVENTS = 100
    private const val DEFAULT_SLOW_CHUNK_THRESHOLD_MS = 250L

    private val lock = Any()
    private val recentEvents = ArrayDeque<DiagnosticEvent>()

    private var sessionStartedAtMs: Long = 0L

    // Audio pipeline counters.
    private var audioChunksReceived: Long = 0
    private var audioChunksProcessed: Long = 0
    private var audioChunksFailed: Long = 0
    private var audioBytesReceived: Long = 0
    private var lastAudioChunkAtElapsedMs: Long? = null
    private var lastAudioChunkSizeBytes: Int = 0
    private var slowAudioChunks: Long = 0
    private var totalAudioProcessingTimeMs: Long = 0
    private var maxAudioProcessingTimeMs: Long = 0

    // Wake-word counters.
    private var wakeWordDetectionAttempts: Long = 0
    private var wakeWordsDetected: Long = 0
    private var lastWakeWordAtMs: Long? = null

    // Speaker-verification counters.
    private var speakerVerificationAttempts: Long = 0
    private var speakerVerificationAccepted: Long = 0
    private var speakerVerificationRejected: Long = 0
    private var speakerVerificationErrors: Long = 0
    private var lastSpeakerSimilarity: Float? = null
    private var lastSpeakerThreshold: Float? = null
    private var lastSpeakerAccepted: Boolean? = null

    // Foreground service lifecycle / interruption counters.
    private var serviceStartCount: Long = 0
    private var serviceStopCount: Long = 0
    private var serviceInterruptionCount: Long = 0
    private var serviceRecoveryAttemptCount: Long = 0
    private var serviceRecoverySuccessCount: Long = 0
    private var serviceRunning: Boolean = false
    private var lastServiceInterruptionReason: String? = null
    private var lastServiceInterruptionAtMs: Long? = null

    data class DiagnosticEvent(
        val timestampMs: Long,
        val elapsedRealtimeMs: Long,
        val category: String,
        val message: String,
        val details: Map<String, String> = emptyMap()
    )

    data class Snapshot(
        val generatedAtMs: Long,
        val sessionDurationMs: Long,
        val audioChunksReceived: Long,
        val audioChunksProcessed: Long,
        val audioChunksFailed: Long,
        val audioBytesReceived: Long,
        val lastAudioChunkAgeMs: Long?,
        val lastAudioChunkSizeBytes: Int,
        val slowAudioChunks: Long,
        val averageAudioProcessingTimeMs: Double,
        val maxAudioProcessingTimeMs: Long,
        val wakeWordDetectionAttempts: Long,
        val wakeWordsDetected: Long,
        val lastWakeWordAgeMs: Long?,
        val speakerVerificationAttempts: Long,
        val speakerVerificationAccepted: Long,
        val speakerVerificationRejected: Long,
        val speakerVerificationErrors: Long,
        val lastSpeakerSimilarity: Float?,
        val lastSpeakerThreshold: Float?,
        val lastSpeakerAccepted: Boolean?,
        val serviceStartCount: Long,
        val serviceStopCount: Long,
        val serviceInterruptionCount: Long,
        val serviceRecoveryAttemptCount: Long,
        val serviceRecoverySuccessCount: Long,
        val serviceRunning: Boolean,
        val lastServiceInterruptionReason: String?,
        val lastServiceInterruptionAgeMs: Long?,
        val recentEvents: List<DiagnosticEvent>
    ) {
        val audioProcessingSuccessRate: Double
            get() {
                val total = audioChunksProcessed + audioChunksFailed
                return if (total == 0L) 0.0 else audioChunksProcessed * 100.0 / total
            }

        val speakerAcceptanceRate: Double
            get() {
                val total = speakerVerificationAttempts
                return if (total == 0L) 0.0
                else speakerVerificationAccepted * 100.0 / total
            }
    }

    init {
        sessionStartedAtMs = SystemClock.elapsedRealtime()
        recordEventLocked(
            category = "diagnostics",
            message = "Voice diagnostics initialized"
        )
    }

    /**
     * Call when a PCM chunk arrives from the microphone.
     * Pass only the chunk size; never pass the PCM data itself.
     */
    @JvmStatic
    fun recordAudioChunkReceived(byteCount: Int) {
        synchronized(lock) {
            audioChunksReceived++
            if (byteCount > 0) audioBytesReceived += byteCount
            lastAudioChunkAtElapsedMs = SystemClock.elapsedRealtime()
            lastAudioChunkSizeBytes = byteCount
        }
    }

    /**
     * Call after processing a chunk. processingTimeMs is optional, but useful
     * for spotting slow Sherpa/model processing.
     */
    @JvmStatic
    @JvmOverloads
    fun recordAudioChunkProcessed(
        processingTimeMs: Long = 0L,
        slowThresholdMs: Long = DEFAULT_SLOW_CHUNK_THRESHOLD_MS
    ) {
        synchronized(lock) {
            audioChunksProcessed++
            val duration = processingTimeMs.coerceAtLeast(0L)
            totalAudioProcessingTimeMs += duration
            if (duration > maxAudioProcessingTimeMs) {
                maxAudioProcessingTimeMs = duration
            }
            if (duration >= slowThresholdMs) {
                slowAudioChunks++
                recordEventLocked(
                    category = "audio",
                    message = "Slow audio chunk processing",
                    details = mapOf("processingTimeMs" to duration.toString())
                )
            }
        }
    }

    @JvmStatic
    fun recordAudioChunkFailed(reason: String) {
        synchronized(lock) {
            audioChunksFailed++
            recordEventLocked(
                category = "audio",
                message = "Audio chunk processing failed",
                details = mapOf("reason" to safeText(reason))
            )
        }
    }

    @JvmStatic
    fun recordWakeWordDetectionAttempt() {
        synchronized(lock) {
            wakeWordDetectionAttempts++
        }
    }

    /** Record a wake-word engine failure without storing audio or model input. */
    @JvmStatic
    fun recordWakeWordEngineError(reason: String) {
        synchronized(lock) {
            recordEventLocked(
                category = "wake_word",
                message = "Wake-word engine error",
                details = mapOf("reason" to safeText(reason))
            )
        }
    }

    /** Record an audio capture lifecycle transition for diagnosing mic interruptions. */
    @JvmStatic
    fun recordAudioCaptureState(running: Boolean, reason: String? = null) {
        synchronized(lock) {
            val details = mutableMapOf("running" to running.toString())
            if (!reason.isNullOrBlank()) details["reason"] = safeText(reason)
            recordEventLocked(
                category = "audio",
                message = if (running) "Audio capture started" else "Audio capture stopped",
                details = details
            )
        }
    }

    /** Call only when the wake-word engine reports an actual keyword match. */
    @JvmStatic
    fun recordWakeWordDetected(phrase: String) {
        synchronized(lock) {
            wakeWordsDetected++
            lastWakeWordAtMs = System.currentTimeMillis()
            recordEventLocked(
                category = "wake_word",
                message = "Wake word detected",
                details = mapOf("phrase" to safeText(phrase))
            )
        }
    }

    /**
     * Record the result of one speaker verification attempt.
     * Similarity and threshold are diagnostic numeric values only.
     */
    @JvmStatic
    fun recordSpeakerVerification(
        accepted: Boolean,
        similarity: Float?,
        threshold: Float?,
        reason: String? = null
    ) {
        synchronized(lock) {
            speakerVerificationAttempts++
            lastSpeakerSimilarity = similarity?.takeIf { it.isFinite() }
            lastSpeakerThreshold = threshold?.takeIf { it.isFinite() }
            lastSpeakerAccepted = accepted

            if (accepted) {
                speakerVerificationAccepted++
            } else {
                speakerVerificationRejected++
            }

            val details = mutableMapOf(
                "accepted" to accepted.toString(),
                "similarity" to (lastSpeakerSimilarity?.toString() ?: "unavailable"),
                "threshold" to (lastSpeakerThreshold?.toString() ?: "unavailable")
            )
            if (!reason.isNullOrBlank()) details["reason"] = safeText(reason)

            recordEventLocked(
                category = "speaker_verification",
                message = if (accepted) "Speaker verification accepted"
                else "Speaker verification rejected",
                details = details
            )
        }
    }

    @JvmStatic
    fun recordSpeakerVerificationError(reason: String) {
        synchronized(lock) {
            speakerVerificationAttempts++
            speakerVerificationErrors++
            lastSpeakerAccepted = false
            recordEventLocked(
                category = "speaker_verification",
                message = "Speaker verification error",
                details = mapOf("reason" to safeText(reason))
            )
        }
    }

    @JvmStatic
    fun recordServiceStarted(source: String = "unknown") {
        synchronized(lock) {
            serviceStartCount++
            serviceRunning = true
            recordEventLocked(
                category = "service",
                message = "Voice foreground service started",
                details = mapOf("source" to safeText(source))
            )
        }
    }

    @JvmStatic
    fun recordServiceStopped(reason: String = "unspecified") {
        synchronized(lock) {
            serviceStopCount++
            serviceRunning = false
            recordEventLocked(
                category = "service",
                message = "Voice foreground service stopped",
                details = mapOf("reason" to safeText(reason))
            )
        }
    }

    /** Record unexpected stop, audio loss, OS interruption, or service restart. */
    @JvmStatic
    fun recordServiceInterruption(reason: String) {
        synchronized(lock) {
            serviceInterruptionCount++
            serviceRunning = false
            lastServiceInterruptionReason = safeText(reason)
            lastServiceInterruptionAtMs = System.currentTimeMillis()
            recordEventLocked(
                category = "service_interruption",
                message = "Voice service interruption",
                details = mapOf("reason" to safeText(reason))
            )
        }
    }

    @JvmStatic
    fun recordServiceRecoveryAttempt() {
        synchronized(lock) {
            serviceRecoveryAttemptCount++
            recordEventLocked(
                category = "service_recovery",
                message = "Voice service recovery attempted"
            )
        }
    }

    @JvmStatic
    fun recordServiceRecoveryResult(success: Boolean, detail: String? = null) {
        synchronized(lock) {
            if (success) {
                serviceRecoverySuccessCount++
                serviceRunning = true
            }
            val details = mutableMapOf("success" to success.toString())
            if (!detail.isNullOrBlank()) details["detail"] = safeText(detail)
            recordEventLocked(
                category = "service_recovery",
                message = if (success) "Voice service recovery succeeded"
                else "Voice service recovery failed",
                details = details
            )
        }
    }

    @JvmStatic
    fun snapshot(): Snapshot {
        synchronized(lock) {
            val nowElapsed = SystemClock.elapsedRealtime()
            val nowWall = System.currentTimeMillis()
            val processedTotal = audioChunksProcessed + audioChunksFailed

            return Snapshot(
                generatedAtMs = nowWall,
                sessionDurationMs = (nowElapsed - sessionStartedAtMs).coerceAtLeast(0L),
                audioChunksReceived = audioChunksReceived,
                audioChunksProcessed = audioChunksProcessed,
                audioChunksFailed = audioChunksFailed,
                audioBytesReceived = audioBytesReceived,
                lastAudioChunkAgeMs = lastAudioChunkAtElapsedMs?.let {
                    (nowElapsed - it).coerceAtLeast(0L)
                },
                lastAudioChunkSizeBytes = lastAudioChunkSizeBytes,
                slowAudioChunks = slowAudioChunks,
                averageAudioProcessingTimeMs = if (audioChunksProcessed == 0L) 0.0
                else totalAudioProcessingTimeMs.toDouble() / audioChunksProcessed,
                maxAudioProcessingTimeMs = maxAudioProcessingTimeMs,
                wakeWordDetectionAttempts = wakeWordDetectionAttempts,
                wakeWordsDetected = wakeWordsDetected,
                lastWakeWordAgeMs = lastWakeWordAtMs?.let {
                    (nowWall - it).coerceAtLeast(0L)
                },
                speakerVerificationAttempts = speakerVerificationAttempts,
                speakerVerificationAccepted = speakerVerificationAccepted,
                speakerVerificationRejected = speakerVerificationRejected,
                speakerVerificationErrors = speakerVerificationErrors,
                lastSpeakerSimilarity = lastSpeakerSimilarity,
                lastSpeakerThreshold = lastSpeakerThreshold,
                lastSpeakerAccepted = lastSpeakerAccepted,
                serviceStartCount = serviceStartCount,
                serviceStopCount = serviceStopCount,
                serviceInterruptionCount = serviceInterruptionCount,
                serviceRecoveryAttemptCount = serviceRecoveryAttemptCount,
                serviceRecoverySuccessCount = serviceRecoverySuccessCount,
                serviceRunning = serviceRunning,
                lastServiceInterruptionReason = lastServiceInterruptionReason,
                lastServiceInterruptionAgeMs = lastServiceInterruptionAtMs?.let {
                    (nowWall - it).coerceAtLeast(0L)
                },
                recentEvents = recentEvents.toList()
            )
        }
    }

    /** Human-readable report suitable for Logcat or a debug screen. */
    @JvmStatic
    fun dump(): String {
        val s = snapshot()
        val formatter = SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US)
        val generated = formatter.format(Date(s.generatedAtMs))

        return buildString {
            appendLine("========== KUTTY VOICE DIAGNOSTICS ==========")
            appendLine("Generated: $generated")
            appendLine("Session duration: ${s.sessionDurationMs} ms")
            appendLine("-- Audio --")
            appendLine("Chunks received: ${s.audioChunksReceived}")
            appendLine("Chunks processed: ${s.audioChunksProcessed}")
            appendLine("Chunks failed: ${s.audioChunksFailed}")
            appendLine("Bytes received: ${s.audioBytesReceived}")
            appendLine("Last chunk age: ${s.lastAudioChunkAgeMs ?: -1} ms")
            appendLine("Last chunk size: ${s.lastAudioChunkSizeBytes} bytes")
            appendLine("Average processing: ${"%.2f".format(Locale.US, s.averageAudioProcessingTimeMs)} ms")
            appendLine("Maximum processing: ${s.maxAudioProcessingTimeMs} ms")
            appendLine("Slow chunks: ${s.slowAudioChunks}")
            appendLine("Processing success rate: ${"%.1f".format(Locale.US, s.audioProcessingSuccessRate)}%")
            appendLine("-- Wake word --")
            appendLine("Detection attempts: ${s.wakeWordDetectionAttempts}")
            appendLine("Wake words detected: ${s.wakeWordsDetected}")
            appendLine("Last detection age: ${s.lastWakeWordAgeMs ?: -1} ms")
            appendLine("-- Speaker verification --")
            appendLine("Attempts: ${s.speakerVerificationAttempts}")
            appendLine("Accepted: ${s.speakerVerificationAccepted}")
            appendLine("Rejected: ${s.speakerVerificationRejected}")
            appendLine("Errors: ${s.speakerVerificationErrors}")
            appendLine("Last similarity: ${s.lastSpeakerSimilarity ?: "n/a"}")
            appendLine("Last threshold: ${s.lastSpeakerThreshold ?: "n/a"}")
            appendLine("Last accepted: ${s.lastSpeakerAccepted ?: "n/a"}")
            appendLine("Acceptance rate: ${"%.1f".format(Locale.US, s.speakerAcceptanceRate)}%")
            appendLine("-- Foreground service --")
            appendLine("Running (last reported): ${s.serviceRunning}")
            appendLine("Starts: ${s.serviceStartCount}")
            appendLine("Stops: ${s.serviceStopCount}")
            appendLine("Interruptions: ${s.serviceInterruptionCount}")
            appendLine("Recovery attempts: ${s.serviceRecoveryAttemptCount}")
            appendLine("Recovery successes: ${s.serviceRecoverySuccessCount}")
            appendLine("Last interruption: ${s.lastServiceInterruptionReason ?: "none"}")
            appendLine("Last interruption age: ${s.lastServiceInterruptionAgeMs ?: -1} ms")
            appendLine("-- Recent events --")
            s.recentEvents.forEach { event ->
                appendLine(
                    "[${formatter.format(Date(event.timestampMs))}] " +
                            "${event.category}: ${event.message} ${event.details}"
                )
            }
            appendLine("=============================================")
        }
    }

    /** Clear counters and recent events; intended for an explicit debug action. */
    @JvmStatic
    fun reset() {
        synchronized(lock) {
            sessionStartedAtMs = SystemClock.elapsedRealtime()

            audioChunksReceived = 0
            audioChunksProcessed = 0
            audioChunksFailed = 0
            audioBytesReceived = 0
            lastAudioChunkAtElapsedMs = null
            lastAudioChunkSizeBytes = 0
            slowAudioChunks = 0
            totalAudioProcessingTimeMs = 0
            maxAudioProcessingTimeMs = 0

            wakeWordDetectionAttempts = 0
            wakeWordsDetected = 0
            lastWakeWordAtMs = null

            speakerVerificationAttempts = 0
            speakerVerificationAccepted = 0
            speakerVerificationRejected = 0
            speakerVerificationErrors = 0
            lastSpeakerSimilarity = null
            lastSpeakerThreshold = null
            lastSpeakerAccepted = null

            serviceStartCount = 0
            serviceStopCount = 0
            serviceInterruptionCount = 0
            serviceRecoveryAttemptCount = 0
            serviceRecoverySuccessCount = 0
            // Reset diagnostic counters without changing the real service state.
            // The foreground service may still be running while a debug reset occurs.
            lastServiceInterruptionReason = null
            lastServiceInterruptionAtMs = null

            recentEvents.clear()
            recordEventLocked("diagnostics", "Voice diagnostics reset")
        }
    }

    private fun recordEventLocked(
        category: String,
        message: String,
        details: Map<String, String> = emptyMap()
    ) {
        recentEvents.addLast(
            DiagnosticEvent(
                timestampMs = System.currentTimeMillis(),
                elapsedRealtimeMs = SystemClock.elapsedRealtime(),
                category = category,
                message = message,
                details = details.toMap()
            )
        )
        while (recentEvents.size > MAX_RECENT_EVENTS) {
            recentEvents.removeFirst()
        }
    }

    private fun safeText(value: String): String =
        value
            .replace(Regex("[\\\\r\\\\n\\\\t]"), " ")
            .filterNot { it.isISOControl() }
            .trim()
            .take(240)
}
