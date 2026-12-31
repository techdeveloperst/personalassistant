package com.example.personalassistant.kutty.bridge

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Log
import java.io.ByteArrayOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.core.app.ActivityCompat

import com.example.personalassistant.kutty.voice.AudioRecorder
import com.example.personalassistant.kutty.voice.SpeechRecognitionEngine
import com.example.personalassistant.kutty.voice.TextToSpeechEngine
import com.example.personalassistant.kutty.voice.VoiceForegroundService
import com.example.personalassistant.kutty.voice.WakeWordEngine
import com.example.personalassistant.kutty.voice.WakeWordManager
import com.example.personalassistant.kutty.voice.SpeakerVerificationEngine
import com.example.personalassistant.kutty.voice.SpeakerProfileStorage
import com.example.personalassistant.kutty.voice.SpeakerEmbeddingEngine
import com.example.personalassistant.kutty.voice.VoiceEnrollmentManager
import com.example.personalassistant.kutty.voice.SherpaWakeWordModelConfig

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

import java.util.concurrent.atomic.AtomicBoolean
import java.util.UUID
import java.util.ArrayDeque
import java.util.concurrent.atomic.AtomicLong

/**
 * Flutter bridge for Kutty's Android voice features.
 *
 * Responsibilities:
 * - Raw microphone recording
 * - Speech recognition
 * - Foreground voice service
 * - Connecting Flutter TTS requests to TextToSpeechEngine
 *
 * IMPORTANT:
 * TextToSpeechEngine is the single owner of Android TextToSpeech.
 * This class must not create another TextToSpeech instance.
 */
class VoiceChannel(
    private val context: Context,
    private val activityProvider: () -> Activity?
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "KuttyVoiceChannel"

        const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/voice"

        const val EVENTS_CHANNEL_NAME =
            "com.example.personalassistant.kutty/voice_events"

        private const val DEFAULT_LANGUAGE = "en-IN"
        private const val REQUEST_MICROPHONE_PERMISSION = 7401
    }

    private var methodChannel: MethodChannel? = null
    private var pendingMicrophonePermissionResult: MethodChannel.Result? = null

    private var audioRecorder: AudioRecorder? = null

    // Detector is coordinated by WakeWordManager; the service never owns it.
    private var wakeWordEngine: WakeWordEngine? = null
    private var wakeWordManager: WakeWordManager? = null

    // Speaker enrollment remains available as a separate optional feature.
    // Wake-word activation does not use enrolled profiles or speaker matching.
    private var enrollmentEmbeddingEngine: SpeakerEmbeddingEngine? = null
    private var voiceEnrollmentManager: VoiceEnrollmentManager? = null
    private val enrollmentLock = Any()

    // These must also be injected into VoiceEnrollmentManager.
    private val speakerVerificationEngine = SpeakerVerificationEngine()
    private val speakerProfileStorage = SpeakerProfileStorage(context.applicationContext)
    private val speakerModelFile =
        "speaker/voxceleb_ECAPA512_LM.onnx"

    // EventChannel events must be delivered on Android's main thread.
    private val mainHandler = Handler(Looper.getMainLooper())

    private val speechEngine =
        SpeechRecognitionEngine(context.applicationContext)

    // Wake phrase detection is owned by WakeWordManager.
    // VoiceForegroundService only captures PCM and forwards it.
    @Volatile
    private var backgroundWakePhrase: String = "Hey Kutty"

    @Volatile
    private var backgroundAssistantName: String = "Kutty"

    @Volatile
    private var backgroundWakeFlowActive: Boolean = false

    // Persistent user intent: remain available for another wake phrase after
    // a command session/goodbye. This is separate from whether the mic is
    // currently owned by the wake-word service.
    @Volatile
    private var wakeWordStandbyRequested: Boolean = false

    @Volatile
    private var lastWakeLanguageCode: String = DEFAULT_LANGUAGE

    // Manual and background activation share the same wake-word-only detector.
    @Volatile
    private var activeWakeActivationMode: String = "background"

    @Volatile
    private var speakerCaptureInProgress: Boolean = false

    private val speakerCaptureLock = Any()

    /**
     * Single TTS engine shared with the Flutter bridge.
     * Do not create another Android TextToSpeech instance here.
     */
    private val ttsEngine =
        TextToSpeechEngine(context.applicationContext)

    private val disposed = AtomicBoolean(false)

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    // Speech callbacks are tagged with the session that initiated them so
    // Flutter can ignore results from a previous recognition request.
    @Volatile
    private var activeSpeechSessionId: String? = null

    private val eventSequence = AtomicLong(0L)
    private val pendingEventLock = Any()
    private val pendingEvents = ArrayDeque<Map<String, Any?>>()
    private val maximumPendingEvents = 64

    // ---------------------------------------------------------
    // INITIALIZATION
    // ---------------------------------------------------------

    init {
        configureSpeechCallbacks()
        configureTtsCallbacks()

        // Initialize the existing native TTS engine.
        ttsEngine.initialize()
    }

    fun register(flutterEngine: FlutterEngine) {
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).also {
            it.setMethodCallHandler(this)
        }
    }

    /**
     * Called from MainActivity's EventChannel.StreamHandler.
     */
    fun setEventSink(sink: EventChannel.EventSink?) {
        // EventChannel.StreamHandler normally calls this on the main thread,
        // but marshal it defensively so every EventSink call is main-thread-only.
        mainHandler.post {
            if (disposed.get()) return@post
            eventSink = sink
            if (sink != null) flushPendingEvents(sink)
        }
    }

    // ---------------------------------------------------------
    // EVENT DELIVERY
    // ---------------------------------------------------------

    private fun emitEvent(
        type: String,
        data: Map<String, Any?> = emptyMap()
    ) {
        if (disposed.get()) return

        val event = mapOf<String, Any?>(
            "type" to type,
            "timestamp" to System.currentTimeMillis(),
            "eventId" to eventSequence.incrementAndGet(),
            "data" to HashMap(data)
        )

        // Android callbacks can arrive from different threads. Preserve their
        // delivery order through one main-thread dispatch point.
        if (Looper.myLooper() == Looper.getMainLooper()) {
            dispatchEvent(event)
        } else {
            mainHandler.post { dispatchEvent(event) }
        }
    }

    private fun dispatchEvent(event: Map<String, Any?>) {
        if (disposed.get()) return
        val sink = eventSink
        if (sink == null) {
            synchronized(pendingEventLock) {
                while (pendingEvents.size >= maximumPendingEvents) {
                    pendingEvents.removeFirst()
                }
                pendingEvents.addLast(event)
            }
            return
        }
        try {
            sink.success(event)
        } catch (exception: Exception) {
            Log.w(TAG, "Unable to deliver voice event; buffering it for the next listener.", exception)
            synchronized(pendingEventLock) {
                while (pendingEvents.size >= maximumPendingEvents) {
                    pendingEvents.removeFirst()
                }
                pendingEvents.addLast(event)
            }
        }
    }

    private fun flushPendingEvents(sink: EventChannel.EventSink) {
        val events = synchronized(pendingEventLock) {
            val buffered = ArrayList<Map<String, Any?>>(pendingEvents.size)
            while (pendingEvents.isNotEmpty()) {
                buffered.add(pendingEvents.removeFirst())
            }
            buffered
        }
        events.forEach { event ->
            if (disposed.get() || eventSink !== sink) return
            try {
                sink.success(event)
            } catch (exception: Exception) {
                Log.w(TAG, "Unable to flush buffered voice event.", exception)
                synchronized(pendingEventLock) {
                    if (pendingEvents.size >= maximumPendingEvents) pendingEvents.removeFirst()
                    pendingEvents.addFirst(event)
                }
                return
            }
        }
    }

    // ---------------------------------------------------------
    // SHERPA-ONNX WAKE-WORD ENGINE
    // ---------------------------------------------------------

    private fun initializeWakeWordEngine(): Boolean {
        val current = wakeWordManager
        if (current?.getStatus()?.get("initialized") == true) {
            VoiceForegroundService.setWakeWordManager(current)
            return true
        }

        val detector = wakeWordEngine ?: WakeWordEngine()
        val manager = WakeWordManager(
            context = context.applicationContext,
            wakeWordEngine = detector,
            speakerModelFile = speakerModelFile,
            speakerVerificationEngine = speakerVerificationEngine,
            speakerProfileStorage = speakerProfileStorage,
            requireEnrolledSpeaker = false
        )

        // Wake-word-only mode: phrase detection is the sole activation check.
        // WakeWordManager is configured not to require an enrolled speaker.
        manager.onAssistantActivated = { phrase, _ ->
            // WakeWordManager invokes this callback after the configured
            // wake phrase is accepted; speaker identity is not checked.
            mainHandler.post {
                if (disposed.get()) return@post

                // Ignore callbacks arriving after either wake session was stopped.
                if (!backgroundWakeFlowActive) {
                    Log.i(TAG, "Ignoring wake-word activation callback after the wake session stopped.")
                    return@post
                }
                val activationMode = activeWakeActivationMode

                val expectedPhrase = backgroundWakePhrase.trim()
                val matchedPhrase = phrase.trim()
                if (expectedPhrase.isBlank() ||
                    !matchedPhrase.equals(expectedPhrase, ignoreCase = true)
                ) {
                    Log.e(
                        TAG,
                        "Suppressing activation event because the verified phrase does not match the configured phrase."
                    )
                    emitEvent(
                        "wakeWordError",
                        mapOf("message" to "The detected wake phrase did not match the configured wake phrase.")
                    )
                    return@post
                }

                // Consume this wake-word activation once, then release the
                // foreground microphone before Flutter starts TTS or command
                // speech recognition.
                backgroundWakeFlowActive = false
                stopWakeWordServiceAndWait { microphoneReleased ->
                    if (disposed.get()) return@stopWakeWordServiceAndWait

                    if (!microphoneReleased) {
                        val failureData = mapOf(
                            "message" to "Wake phrase matched, but Kutty could not confirm microphone release. Activation was cancelled.",
                            "wakeWord" to matchedPhrase,
                            "wakeWordMatched" to true,
                            "wakePhraseMatched" to true,
                            "speakerVerificationRequired" to false,
                            "activationRejected" to true,
                            "reason" to "MICROPHONE_RELEASE_NOT_CONFIRMED",
                            "service" to VoiceForegroundService.getAudioHealthStatusSnapshot()
                        )
                        emitEvent("assistantActivationRejected", failureData)
                        emitEvent("wakeWordError", mapOf(
                            "message" to "Microphone handover failed. Please try again."
                        ))
                        return@stopWakeWordServiceAndWait
                    }

                    val status = manager.getStatus()
                    val eventData = mapOf(
                        "phrase" to matchedPhrase,
                        "wakeWord" to matchedPhrase,
                        "assistantName" to backgroundAssistantName,
                        "wakeWordMatched" to true,
                        "wakePhraseMatched" to true,
                        "speakerVerificationRequired" to false,
                        "activationMode" to activationMode,
                        "verificationPipeline" to "sherpa_wake_word_only",
                        "listening" to false,
                        "detectorListening" to false,
                        "microphoneReady" to false,
                        "microphoneReleased" to true,
                        "manager" to status,
                        "service" to VoiceForegroundService.getAudioHealthStatusSnapshot()
                    )

                    emitEvent("wakeWordDetected", eventData)
                    emitEvent("assistantActivated", eventData)
                    emitEvent(
                        "wakeWordStatusChanged",
                        mapOf("status" to status, "reason" to "wakeWordOnlyAssistantActivated")
                    )
                }
            }
        }

        // Speaker verification is intentionally not part of wake activation.
        // Keep these callbacks for API compatibility, but never reject a wake
        // phrase or emit assistantActivationRejected because of speaker identity.
        manager.onSpeakerVerificationRequested = { matchedPhrase ->
            Log.w(
                TAG,
                "Ignoring legacy speaker-verification request for '$matchedPhrase'; wake-word-only mode is active."
            )
        }

        manager.onSpeakerRejected = { message ->
            Log.w(
                TAG,
                "Ignoring legacy speaker-rejection callback in wake-word-only mode: $message"
            )
        }

        manager.onError = { message ->
            mainHandler.post {
                emitEvent("wakeWordError", mapOf("message" to message))
            }
        }

        manager.onListeningStarted = {
            mainHandler.post {
                val status = manager.getStatus()
                val serviceStatus = VoiceForegroundService.getAudioHealthStatusSnapshot()
                emitEvent(
                    "wakeWordListeningStarted",
                    mapOf(
                        "wakeWord" to backgroundWakePhrase,
                        "listening" to true,
                        "detectorListening" to true,
                        "microphoneReady" to (serviceStatus["microphoneRecording"] == true),
                        "status" to status,
                        "service" to serviceStatus
                    )
                )
                emitEvent(
                    "wakeWordStatusChanged",
                    mapOf(
                        "listening" to true,
                        "detectorListening" to true,
                        "microphoneReady" to (serviceStatus["microphoneRecording"] == true),
                        "status" to status,
                        "service" to serviceStatus,
                        "reason" to "sherpaDetectorStarted"
                    )
                )
            }
        }

        manager.onListeningStopped = {
            mainHandler.post {
                val status = manager.getStatus()
                emitEvent(
                    "wakeWordListeningStopped",
                    mapOf("listening" to false, "status" to status)
                )
                emitEvent(
                    "wakeWordStatusChanged",
                    mapOf(
                        "listening" to false,
                        "status" to status,
                        "reason" to "listeningStopped"
                    )
                )
            }
        }

        val config = SherpaWakeWordModelConfig(
            modelDirectory = "wakeword",
            encoderFile = "encoder.onnx",
            decoderFile = "decoder.onnx",
            joinerFile = "joiner.onnx",
            tokensFile = "tokens.txt",
            keywordsFile = "keywords.txt",
            modelType = "zipformer2",
            numThreads = 2,
            keywordsScore = 1.5f,
            keywordsThreshold = 0.25f,
            maxActivePaths = 4,
            numTrailingBlanks = 2,
            expectedWakePhrase = backgroundWakePhrase.lowercase()
        )

        val initializedSuccessfully = try {
            manager.initialize(config)
        } catch (error: LinkageError) {
            val message = "Native wake-word runtime failure: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, message, error)
            emitEvent("wakeWordError", mapOf("message" to message))
            false
        } catch (exception: Exception) {
            val message = exception.message
                ?: "Unable to initialize wake-word detection."
            Log.e(TAG, message, exception)
            emitEvent("wakeWordError", mapOf("message" to message))
            false
        }

        if (!initializedSuccessfully) {
            val message = manager.getStatus()["lastError"] as? String
                ?: detector.getLastError()
                ?: "Unable to initialize wake-word detection."
            Log.e(TAG, message)
            try {
                manager.release()
            } catch (error: LinkageError) {
                Log.w(TAG, "Native wake-word cleanup failed after initialization error.", error)
            } catch (exception: Exception) {
                Log.w(TAG, "Wake-word cleanup failed after initialization error.", exception)
            }
            emitEvent("wakeWordError", mapOf("message" to message))
            return false
        }

        wakeWordEngine = detector
        wakeWordManager = manager
        VoiceForegroundService.setWakeWordManager(manager)

        emitEvent(
            "wakeWordInitialized",
            mapOf(
                "success" to true,
                "wakeWord" to backgroundWakePhrase,
                "detector" to "sherpa-onnx",
                "speakerVerification" to false,
                "speakerVerificationRequired" to false,
                "speakerEnrolled" to manager.getStatus()["speakerEnrolled"],
                "listening" to manager.getStatus()["listening"],
                "activationMode" to "wake_word_only",
                "status" to manager.getStatus()
            )
        )
        Log.i(TAG, "WakeWordManager initialized in temporary wake-word-only test mode.")
        return true
    }

    private fun awaitWakeWordServiceReady(
        manager: WakeWordManager,
        assistantName: String,
        result: MethodChannel.Result
    ) {
        val startedAt = System.currentTimeMillis()
        val timeoutMs = 20_000L
        val poll = object : Runnable {
            override fun run() {
                if (disposed.get()) return

                val managerStatus = manager.getStatus()
                val serviceStatus = VoiceForegroundService.getAudioHealthStatusSnapshot()
                val ready =
                    managerStatus["initialized"] == true &&
                            managerStatus["listening"] == true &&
                            serviceStatus["serviceRunning"] == true &&
                            serviceStatus["foregroundStarted"] == true &&
                            serviceStatus["microphoneRecording"] == true &&
                            serviceStatus["wakeWordEnabled"] == true

                if (ready) {
                    emitEvent(
                        "wakeWordServiceReady",
                        mapOf(
                            "success" to true,
                            "wakeWord" to backgroundWakePhrase,
                            "assistantName" to assistantName,
                            "detector" to "sherpa-onnx",
                            "speakerVerification" to false,
                            "speakerVerificationRequired" to false,
                            "speakerEnrolled" to (managerStatus["speakerEnrolled"] == true),
                            "activationMode" to "wake_word_only",
                            "service" to serviceStatus,
                            "manager" to managerStatus
                        )
                    )
                    result.success(
                        mapOf(
                            "success" to true,
                            "message" to "$assistantName is listening for \"$backgroundWakePhrase\".",
                            "wakeWord" to backgroundWakePhrase,
                            "assistantName" to assistantName,
                            "speakerVerificationRequired" to false,
                            "status" to getVoiceStatus()
                        )
                    )
                    return
                }

                if (System.currentTimeMillis() - startedAt >= timeoutMs) {
                    val diagnostics = mapOf(
                        "stage" to "awaitSherpaPcmWakeWordReady",
                        "manager" to managerStatus,
                        "service" to serviceStatus,
                        "managerListening" to (managerStatus["listening"] == true),
                        "microphoneRecording" to (serviceStatus["microphoneRecording"] == true),
                        "timestampMillis" to System.currentTimeMillis()
                    )
                    Log.e(TAG, "Background Sherpa wake-word startup timed out: $diagnostics")
                    manager.stopListening()
                    backgroundWakeFlowActive = false
                    wakeWordStandbyRequested = false
                    VoiceForegroundService.setWakeWordManager(null)
                    VoiceForegroundService.stop(context) { released ->
                        if (disposed.get()) return@stop
                        result.error(
                            "WAKE_WORD_SERVICE_NOT_READY",
                            "Sherpa wake-word detection and continuous microphone capture did not become ready.",
                            diagnostics + mapOf("microphoneReleased" to released)
                        )
                    }
                    return
                }

                mainHandler.postDelayed(this, 300L)
            }
        }
        mainHandler.post(poll)
    }

    private fun stopWakeWordServiceAndWait(onComplete: (Boolean) -> Unit) {
        backgroundWakeFlowActive = false
        wakeWordManager?.stopListening()
        VoiceForegroundService.setWakeWordManager(null)
        VoiceForegroundService.stop(context) { released ->
            mainHandler.post { onComplete(released) }
        }
    }

    /**
     * Called by Flutter only after the "Bye Kutty" response has completed
     * speaking. It returns the same configured detector to standby and starts
     * the foreground microphone service again. No second AudioRecorder is
     * created here; VoiceForegroundService remains the sole wake-word recorder.
     */
    private fun returnToWakeWordStandby(result: MethodChannel.Result) {
        if (!wakeWordStandbyRequested) {
            result.success(mapOf(
                "success" to false,
                "standby" to false,
                "message" to "Wake-word standby was not requested."
            ))
            return
        }

        if (speechEngine.isListening() || activeSpeechSessionId != null) {
            result.error(
                "SPEECH_RECOGNIZER_BUSY",
                "Stop command speech recognition before returning to wake-word standby.",
                speechEngine.getRecognitionStatus()
            )
            return
        }

        if (ttsEngine.isSpeaking()) {
            result.error(
                "TTS_STILL_SPEAKING",
                "Wait until the goodbye response has finished speaking before restarting wake-word listening.",
                ttsEngine.getStatus()
            )
            return
        }

        startBackgroundWakeRecognition(
            wakePhrase = backgroundWakePhrase,
            assistantName = backgroundAssistantName,
            languageCode = lastWakeLanguageCode,
            result = result,
            activationMode = if (activeWakeActivationMode == "manual_wake_word_only") {
                "manual"
            } else {
                "background"
            }
        )
    }

    /**
     * Structured startup diagnostics for Flutter and Logcat.
     */
    private fun wakeWordStartupDiagnostics(
        stage: String,
        manager: WakeWordManager? = wakeWordManager,
        exception: Throwable? = null
    ): Map<String, Any?> {
        val managerStatus = manager?.getStatus() ?: emptyMap<String, Any?>()
        val serviceStatus = VoiceForegroundService.getAudioHealthStatusSnapshot()
        val permissionGranted = hasMicrophonePermission()

        val failureReason = when {
            !permissionGranted -> "MICROPHONE_PERMISSION_MISSING"
            exception != null -> exception.javaClass.name
            managerStatus["initialized"] != true -> "WAKE_WORD_MANAGER_NOT_INITIALIZED"
            managerStatus["listening"] != true -> "WAKE_WORD_DETECTOR_NOT_LISTENING"
            serviceStatus["serviceRunning"] != true -> "FOREGROUND_SERVICE_NOT_RUNNING"
            serviceStatus["foregroundStarted"] != true -> "FOREGROUND_NOTIFICATION_NOT_CONFIRMED"
            serviceStatus["microphoneRecording"] != true -> "AUDIO_RECORD_NOT_RECORDING"
            serviceStatus["wakeWordEnabled"] != true -> "WAKE_WORD_CAPTURE_NOT_ENABLED"
            else -> "UNKNOWN_STARTUP_FAILURE"
        }

        return mapOf(
            "stage" to stage,
            "failureReason" to failureReason,
            "exceptionClass" to exception?.javaClass?.name,
            "exceptionMessage" to exception?.message,
            "microphonePermissionGranted" to permissionGranted,
            "manager" to managerStatus,
            "speakerProfileSaved" to speakerProfileStorage.hasProfile(),
            "speakerProfileRestored" to speakerVerificationEngine.hasEnrolledSpeaker(),
            "service" to serviceStatus,
            "sdkInt" to android.os.Build.VERSION.SDK_INT,
            "manufacturer" to android.os.Build.MANUFACTURER,
            "deviceModel" to android.os.Build.MODEL,
            "timestampMillis" to System.currentTimeMillis()
        )
    }

    private fun wakeWordStartupErrorMessage(
        diagnostics: Map<String, Any?>,
        fallback: String
    ): String {
        val reason = diagnostics["failureReason"]?.toString() ?: "UNKNOWN_STARTUP_FAILURE"
        val detail = diagnostics["exceptionMessage"]?.toString()
            ?.takeIf { it.isNotBlank() }
        return buildString {
            append(fallback)
            append(" [")
            append(reason)
            append("]")
            if (detail != null) {
                append(" ")
                append(detail)
            }
        }
    }

    private fun startWakeWordDetection(result: MethodChannel.Result) {
        startBackgroundWakeRecognition(
            backgroundWakePhrase,
            backgroundAssistantName,
            DEFAULT_LANGUAGE,
            result
        )
    }

    private fun startBackgroundWakeRecognition(
        wakePhrase: String,
        assistantName: String,
        languageCode: String,
        result: MethodChannel.Result,
        activationMode: String = "background"
    ) {
        if (!hasMicrophonePermission()) {
            result.error("MIC_PERMISSION_DENIED", "Microphone permission is required.", null)
            return
        }

        // Never allow the wake-word recorder to start while command recognition
        // still owns (or is acquiring) the microphone. This also protects
        // goodbye/standby transitions from accidentally creating two mic owners.
        if (speechEngine.isListening() || activeSpeechSessionId != null) {
            result.error(
                "SPEECH_RECOGNIZER_BUSY",
                "Stop command speech recognition before starting wake-word standby.",
                speechEngine.getRecognitionStatus()
            )
            return
        }

        // Avoid listening to Kutty's own goodbye/acknowledgement audio.
        if (ttsEngine.isSpeaking()) {
            result.error(
                "TTS_STILL_SPEAKING",
                "Wait until Kutty has finished speaking before starting wake-word listening.",
                ttsEngine.getStatus()
            )
            return
        }

        if (wakePhrase.isBlank()) {
            result.error("INVALID_WAKE_PHRASE", "A non-empty wake phrase is required.", null)
            return
        }
        backgroundWakePhrase = wakePhrase
        backgroundAssistantName = assistantName
        lastWakeLanguageCode = languageCode.ifBlank { DEFAULT_LANGUAGE }
        wakeWordStandbyRequested = true
        activeWakeActivationMode =
            if (activationMode == "manual") "manual_wake_word_only"
            else "background_wake_word_only"

        if (!initializeWakeWordEngine()) {
            backgroundWakeFlowActive = false
            wakeWordStandbyRequested = false
            result.error(
                "WAKE_WORD_INITIALIZATION_FAILED",
                wakeWordManager?.getStatus()?.get("lastError") as? String
                    ?: "Unable to initialize wake-word detection.",
                wakeWordManager?.getStatus()
            )
            return
        }

        val manager = wakeWordManager
        if (manager == null) {
            result.error(
                "WAKE_WORD_MANAGER_UNAVAILABLE",
                "Wake-word manager is not available.",
                null
            )
            return
        }

        // Wake-word-only mode: no enrolled speaker profile or ECAPA check is
        // required for either manual or background activation.
        val managerStatus = manager.getStatus()

        backgroundWakeFlowActive = true

        if (!manager.startListening()) {
            backgroundWakeFlowActive = false
            wakeWordStandbyRequested = false
            result.error(
                "WAKE_WORD_START_FAILED",
                manager.getStatus()["lastError"] as? String
                    ?: "Unable to start Sherpa wake-word detection.",
                manager.getStatus()
            )
            return
        }

        VoiceForegroundService.setWakeWordManager(manager)

        try {
            val intent = Intent(context, VoiceForegroundService::class.java).apply {
                action = VoiceForegroundService.ACTION_START_VOICE_SERVICE
                putExtra(VoiceForegroundService.EXTRA_WAKE_PHRASE, wakePhrase)
                putExtra(VoiceForegroundService.EXTRA_ASSISTANT_NAME, assistantName)
            }
            ContextCompat.startForegroundService(context, intent)

            emitEvent(
                "wakeWordStatusChanged",
                mapOf(
                    "listening" to true,
                    "detectorListening" to true,
                    "speakerVerificationRequired" to false,
                    "activationMode" to activeWakeActivationMode,
                    "wakePhrase" to wakePhrase,
                    "status" to manager.getStatus(),
                    "service" to VoiceForegroundService.getAudioHealthStatusSnapshot(),
                    "reason" to "sherpaPcmWakeWordStarting"
                )
            )
            awaitWakeWordServiceReady(manager, assistantName, result)
        } catch (error: LinkageError) {
            backgroundWakeFlowActive = false
            wakeWordStandbyRequested = false
            Log.e(TAG, "Native wake-word service startup failed.", error)
            manager.stopListening()
            VoiceForegroundService.setWakeWordManager(null)
            VoiceForegroundService.stop(context) { released ->
                result.error(
                    "WAKE_WORD_START_FAILED",
                    "Native wake-word runtime failure: " +
                            (error.message ?: error.javaClass.simpleName),
                    mapOf("microphoneReleased" to released)
                )
            }
        } catch (exception: Exception) {
            backgroundWakeFlowActive = false
            wakeWordStandbyRequested = false
            manager.stopListening()
            VoiceForegroundService.setWakeWordManager(null)
            VoiceForegroundService.stop(context) { released ->
                result.error(
                    "WAKE_WORD_START_FAILED",
                    exception.message ?: "Unable to start background Sherpa wake-word detection.",
                    mapOf("microphoneReleased" to released)
                )
            }
        }
    }

    private fun stopWakeWordDetection(result: MethodChannel.Result) {
        try {
            wakeWordStandbyRequested = false
            backgroundWakeFlowActive = false
            wakeWordManager?.stopListening()
            VoiceForegroundService.setWakeWordManager(null)

            VoiceForegroundService.stop(context) { microphoneReleased ->
                if (disposed.get()) return@stop

                if (microphoneReleased) {
                    emitEvent(
                        "wakeWordStatusChanged",
                        mapOf(
                            "listening" to false,
                            "status" to wakeWordManager?.getStatus(),
                            "reason" to "stopped"
                        )
                    )
                    result.success(true)
                } else {
                    result.error(
                        "MICROPHONE_RELEASE_NOT_CONFIRMED",
                        "Kutty could not confirm that the wake-word microphone was released.",
                        wakeWordManager?.getStatus()
                    )
                }
            }
        } catch (error: LinkageError) {
            Log.e(TAG, "Native wake-word stop failed", error)
            backgroundWakeFlowActive = false
            result.error(
                "WAKE_WORD_STOP_FAILED",
                "Native wake-word runtime failure while stopping: " +
                        (error.message ?: error.javaClass.simpleName),
                VoiceForegroundService.getAudioHealthStatusSnapshot()
            )
        } catch (exception: Exception) {
            Log.e(TAG, "Wake-word stop failed", exception)
            result.error(
                "WAKE_WORD_STOP_FAILED",
                exception.message ?: "Unable to stop wake-word detection.",
                VoiceForegroundService.getAudioHealthStatusSnapshot()
            )
        }
    }

    // ---------------------------------------------------------
    // SHARED SPEAKER ENROLLMENT
    // ---------------------------------------------------------

    private fun createEnrollmentManager(
        minimumRecordings: Int = 3,
        maximumRecordings: Int = 5
    ): VoiceEnrollmentManager? {
        synchronized(enrollmentLock) {
            voiceEnrollmentManager?.let { existing ->
                val status = existing.getStatus()
                if ((status["minimumRecordings"] as? Int) == minimumRecordings &&
                    (status["maximumRecordings"] as? Int) == maximumRecordings
                ) return existing
                existing.release()
                // VoiceEnrollmentManager.release() clears only session data;
                // release its separately owned native embedding engine too.
                enrollmentEmbeddingEngine?.release()
                enrollmentEmbeddingEngine = null
                voiceEnrollmentManager = null
            }

            val embeddingEngine = SpeakerEmbeddingEngine(
                assetManager = context.applicationContext.assets,
                modelFile = speakerModelFile
            )
            if (!embeddingEngine.initialize()) {
                emitEvent("voiceEnrollmentError", mapOf(
                    "message" to (embeddingEngine.lastError
                        ?: "Unable to initialize speaker embedding model.")
                ))
                embeddingEngine.release()
                return null
            }

            val manager = try {
                VoiceEnrollmentManager(
                    speakerEmbeddingEngine = embeddingEngine,
                    speakerVerificationEngine = speakerVerificationEngine,
                    speakerProfileStorage = speakerProfileStorage,
                    minimumRecordings = minimumRecordings,
                    maximumRecordings = maximumRecordings
                )
            } catch (exception: Exception) {
                embeddingEngine.release()
                emitEvent("voiceEnrollmentError", mapOf(
                    "message" to (exception.message ?: "Unable to create enrollment manager.")
                ))
                return null
            }

            // Restore the encrypted profile into the SAME verification engine.
            // This preserves the old profile until a new enrollment is completed.
            if (speakerProfileStorage.hasProfile() &&
                !speakerVerificationEngine.hasEnrolledSpeaker()
            ) {
                if (!manager.restoreSavedProfile()) {
                    Log.w(TAG, manager.getLastError()
                        ?: "Existing speaker profile could not be restored.")
                }
            }

            enrollmentEmbeddingEngine = embeddingEngine
            voiceEnrollmentManager = manager
            return manager
        }
    }

    private fun startVoiceEnrollment(call: MethodCall, result: MethodChannel.Result) {
        val minimum = (call.argument<Number>("minimumRecordings")?.toInt() ?: 3).coerceIn(3, 5)
        val maximum = (call.argument<Number>("maximumRecordings")?.toInt() ?: 5).coerceIn(minimum, 5)
        if (!hasMicrophonePermission()) {
            result.error("MIC_PERMISSION_DENIED", "Microphone permission is required for voice enrollment.", null)
            return
        }

        stopWakeWordServiceAndWait { microphoneReleased ->
            if (disposed.get()) return@stopWakeWordServiceAndWait
            if (!microphoneReleased) {
                result.error("MICROPHONE_RELEASE_NOT_CONFIRMED",
                    "Voice enrollment was not started because Kutty could not confirm microphone release.",
                    VoiceForegroundService.getAudioHealthStatusSnapshot())
                return@stopWakeWordServiceAndWait
            }
            val manager = createEnrollmentManager(minimum, maximum)
            if (manager == null) {
                result.error("ENROLLMENT_INITIALIZATION_FAILED",
                    "Unable to initialize the local speaker model. Check that the speaker ONNX model is in app/src/main/assets.", null)
                return@stopWakeWordServiceAndWait
            }
            if (!manager.startEnrollment()) {
                result.error("ENROLLMENT_START_FAILED",
                    manager.getLastError() ?: "Unable to start voice enrollment.", manager.getStatus())
                return@stopWakeWordServiceAndWait
            }
            emitEvent("microphoneHandoverCompleted", mapOf(
                "target" to "voiceEnrollment", "microphoneReleased" to true))
            result.success(manager.getStatus())
        }
    }

    /**
     * Captures one three-second, 16 kHz mono PCM16 sample with the native
     * AudioRecorder. The raw recording is held only in memory and erased.
     */
    private fun captureEnrollmentSample(result: MethodChannel.Result) {
        if (!hasMicrophonePermission()) {
            result.error("MIC_PERMISSION_DENIED", "Microphone permission is required.", null)
            return
        }

        val audioStatus = VoiceForegroundService.getAudioHealthStatusSnapshot()
        if (audioStatus["microphoneRecording"] == true || audioStatus["serviceRunning"] == true) {
            result.error("MICROPHONE_BUSY",
                "Kutty's background microphone service is still active. Stop it before capturing an enrollment sample.",
                audioStatus)
            return
        }

        val manager = voiceEnrollmentManager
        if (manager == null) {
            result.error("ENROLLMENT_NOT_STARTED", "Start voice enrollment first.", null)
            return
        }

        Thread {
            val output = ByteArrayOutputStream()
            val latch = CountDownLatch(1)
            val finished = AtomicBoolean(false)
            val recorder = AudioRecorder(context.applicationContext)

            try {
                recorder.onAudioData = { pcm ->
                    if (!finished.get()) {
                        synchronized(output) {
                            val remaining = (16000 * 2 * 3) - output.size()
                            if (remaining > 0) {
                                output.write(pcm, 0, minOf(remaining, pcm.size))
                            }
                            if (output.size() >= 16000 * 2 * 3 &&
                                finished.compareAndSet(false, true)
                            ) latch.countDown()
                        }
                    }
                }
                recorder.onError = { message ->
                    Log.e(TAG, "Enrollment microphone error: $message")
                    if (finished.compareAndSet(false, true)) latch.countDown()
                }

                if (!recorder.start()) {
                    throw IllegalStateException(
                        recorder.getLastError() ?: "Unable to start enrollment recording."
                    )
                }

                val completed = latch.await(8, TimeUnit.SECONDS)
                finished.set(true)
                if (!completed || output.size() < 16000 * 2) {
                    throw IllegalStateException(
                        "Could not capture enough audio. Please speak clearly and try again."
                    )
                }

                val pcm = synchronized(output) { output.toByteArray() }
                try {
                    if (!manager.addRecording(pcm)) {
                        throw IllegalStateException(
                            manager.getLastError() ?: "Enrollment sample was rejected."
                        )
                    }
                } finally {
                    pcm.fill(0)
                }

                val status = manager.getStatus()
                mainHandler.post { result.success(status) }
            } catch (exception: Exception) {
                val message = exception.message ?: "Voice sample capture failed."
                mainHandler.post {
                    result.error("ENROLLMENT_CAPTURE_FAILED", message, manager.getStatus())
                }
            } finally {
                finished.set(true)
                try { recorder.stop() } catch (_: Exception) {}
                try { recorder.release() } catch (_: Exception) {}
                synchronized(output) {
                    val bytes = output.toByteArray()
                    bytes.fill(0)
                    output.reset()
                }
            }
        }.start()
    }

    private fun completeVoiceEnrollment(result: MethodChannel.Result) {
        val manager = voiceEnrollmentManager
        if (manager == null) {
            result.error("ENROLLMENT_NOT_STARTED", "Start voice enrollment first.", null)
            return
        }
        if (!manager.completeEnrollment()) {
            result.error("ENROLLMENT_FAILED",
                manager.getLastError() ?: "Voice enrollment could not be completed.",
                manager.getStatus())
            return
        }

        // Ensure the exact same in-memory verification object is ready for wake checks.
        val status = manager.getStatus()
        emitEvent("speakerProfileEnrolled", status)
        result.success(status)
    }

    private fun cancelVoiceEnrollment(result: MethodChannel.Result) {
        voiceEnrollmentManager?.cancelEnrollment()
        result.success(true)
    }

    private fun deleteEnrolledVoiceProfile(result: MethodChannel.Result) {
        try {
            val deleted = if (wakeWordManager != null) {
                wakeWordManager?.clearSpeakerProfile() == true
            } else {
                speakerVerificationEngine.clearEnrolledSpeaker()
                speakerProfileStorage.clearProfile()
            }
            if (!deleted) {
                result.error("PROFILE_DELETE_FAILED", "Unable to delete the encrypted speaker profile.", null)
                return
            }
            result.success(true)
            emitEvent("speakerProfileDeleted")
        } catch (exception: Exception) {
            result.error("PROFILE_DELETE_FAILED",
                exception.message ?: "Unable to delete speaker profile.", null)
        }
    }

    private fun getVoiceEnrollmentStatus(result: MethodChannel.Result) {
        val manager = voiceEnrollmentManager
        val status = manager?.getStatus() ?: mapOf(
            "recordingCount" to 0,
            "minimumRecordings" to 3,
            "maximumRecordings" to 5,
            "readyForEnrollment" to false,
            "enrollmentCompleted" to false,
            "speakerProfileSaved" to speakerProfileStorage.hasProfile(),
            "lastError" to null
        )
        result.success(status)
    }

    // ---------------------------------------------------------
    // SPEECH RECOGNITION CALLBACKS
    // ---------------------------------------------------------

    private fun configureSpeechCallbacks() {
        speechEngine.onReadyForSpeech = {
            activeSpeechSessionId?.let { sessionId ->
                emitEvent("speechStarted", mapOf(
                    "sessionId" to sessionId,
                    "source" to "speechRecognition",
                    "message" to "Ready for speech."
                ))
            }
        }

        speechEngine.onListeningStarted = {
            activeSpeechSessionId?.let { sessionId ->
                emitEvent("listeningStarted", mapOf(
                    "sessionId" to sessionId,
                    "source" to "speechRecognition"
                ))
            }
        }

        speechEngine.onPartialResult = { text ->
            activeSpeechSessionId?.let { sessionId ->
                emitEvent("speechPartial", mapOf(
                    "sessionId" to sessionId,
                    "text" to text,
                    "isFinal" to false
                ))
            }
        }

        speechEngine.onResult = { text ->
            activeSpeechSessionId?.let { sessionId ->
                emitEvent("speechFinal", mapOf(
                    "sessionId" to sessionId,
                    "text" to text,
                    "isFinal" to true
                ))
            }
        }

        speechEngine.onError = { message ->
            val sessionId = activeSpeechSessionId
            val errorData = mutableMapOf<String, Any?>(
                "source" to "speechRecognition",
                "message" to message,
                "error" to message
            )
            if (sessionId != null) errorData["sessionId"] = sessionId
            emitEvent("speechError", errorData)
        }

        speechEngine.onListeningStopped = {
            val sessionId = activeSpeechSessionId
            val stoppedData = mutableMapOf<String, Any?>(
                "source" to "speechRecognition"
            )
            if (sessionId != null) stoppedData["sessionId"] = sessionId
            emitEvent("listeningStopped", stoppedData)
            if (sessionId != null && activeSpeechSessionId == sessionId) {
                activeSpeechSessionId = null
            }
        }
    }

    // ---------------------------------------------------------
    // TEXT-TO-SPEECH CALLBACKS
    // ---------------------------------------------------------

    private fun configureTtsCallbacks() {

        ttsEngine.onInitialized = { success, message ->

            emitEvent(
                "ttsInitialized",
                mapOf(
                    "success" to success,
                    "message" to message,
                    "status" to ttsEngine.getStatus()
                )
            )

            if (!success) {
                Log.e(
                    TAG,
                    "TTS initialization failed: $message"
                )
            }
        }

        ttsEngine.onSpeechStarted = { utteranceId, text ->

            emitEvent(
                "ttsStarted",
                mapOf(
                    "utteranceId" to utteranceId,
                    "text" to text,
                    "isSpeaking" to true
                )
            )
        }

        ttsEngine.onSpeechCompleted = { utteranceId, text ->

            emitEvent(
                "ttsCompleted",
                mapOf(
                    "utteranceId" to utteranceId,
                    "text" to text,
                    "isSpeaking" to false
                )
            )
        }

        ttsEngine.onSpeechError = { utteranceId, message ->

            emitEvent(
                "ttsError",
                mapOf(
                    "utteranceId" to utteranceId,
                    "message" to message,
                    "isSpeaking" to false
                )
            )
        }

        ttsEngine.onSpeechStopped = { utteranceId, text ->

            emitEvent(
                "ttsStopped",
                mapOf(
                    "utteranceId" to utteranceId,
                    "text" to text,
                    "isSpeaking" to false
                )
            )
        }
    }

    /**
     * Wait until Android has actually released the command-recognition session.
     * The stop callback is asynchronous; returning success immediately can make
     * Flutter request wake-word standby while activeSpeechSessionId is still set.
     */
    private fun stopSpeechRecognitionAndWait(
        cancel: Boolean,
        result: MethodChannel.Result
    ) {
        try {
            if (cancel) {
                speechEngine.cancelListening()
            } else {
                speechEngine.stopListening()
            }
        } catch (exception: Exception) {
            result.error(
                "SPEECH_RECOGNITION_STOP_FAILED",
                exception.message ?: "Unable to stop speech recognition.",
                speechEngine.getRecognitionStatus()
            )
            return
        }

        val startedAt = System.currentTimeMillis()
        val timeoutMs = 3_000L
        val poll = object : Runnable {
            override fun run() {
                if (disposed.get()) return

                val idle = !speechEngine.isListening() && activeSpeechSessionId == null
                if (idle) {
                    result.success(true)
                    return
                }

                if (System.currentTimeMillis() - startedAt >= timeoutMs) {
                    result.error(
                        "SPEECH_RECOGNITION_STOP_NOT_CONFIRMED",
                        "Android did not confirm that command recognition had stopped.",
                        speechEngine.getRecognitionStatus()
                    )
                    return
                }

                mainHandler.postDelayed(this, 50L)
            }
        }
        mainHandler.post(poll)
    }

    // ---------------------------------------------------------
    // METHOD CHANNEL DISPATCHER
    // ---------------------------------------------------------

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        if (disposed.get()) {
            result.error(
                "VOICE_CHANNEL_DISPOSED",
                "Voice channel is no longer active.",
                null
            )
            return
        }

        when (call.method) {

            // ---------------------------------------------
            // EXISTING RAW RECORDING METHODS
            // ---------------------------------------------

            "startListening" ->
                startRawRecording(result)

            "stopListening" ->
                stopRawRecording(result)

            "checkMicrophonePermission" ->
                result.success(hasMicrophonePermission())

            "requestMicrophonePermission" ->
                requestMicrophonePermission(result)

            // ---------------------------------------------
            // EXISTING FOREGROUND SERVICE METHODS
            // ---------------------------------------------

            "startBackgroundService" ->
                startBackgroundService(call, result)

            "stopBackgroundService" ->
                stopBackgroundService(result)

            "isVoiceServiceRunning" ->
                result.success(VoiceForegroundService.isRunning())

            // ---------------------------------------------
            // SHERPA-ONNX WAKE-WORD DETECTION
            // ---------------------------------------------

            "initializeWakeWord" -> {
                if (initializeWakeWordEngine()) {
                    result.success(wakeWordManager?.getStatus())
                } else {
                    result.error(
                        "WAKE_WORD_INITIALIZATION_FAILED",
                        "Unable to initialize Sherpa-ONNX wake-word detector. Check Logcat for details.",
                        null
                    )
                }
            }

            "startWakeWordDetection" ->
                startWakeWordDetection(result)

            "stopWakeWordDetection" ->
                stopWakeWordDetection(result)

            "getWakeWordStatus" ->
                result.success(
                    wakeWordManager?.getStatus()
                        ?: mapOf(
                            "initialized" to false,
                            "listening" to false,
                            "enabled" to false,
                            "wakeWord" to "hey kutty",
                            "detector" to "sherpa-onnx"
                        )
                )

            // ---------------------------------------------
            // SPEAKER ENROLLMENT (Flutter NativeBridgeService API)
            // ---------------------------------------------

            "startVoiceEnrollment" ->
                startVoiceEnrollment(call, result)

            "captureEnrollmentSample" ->
                captureEnrollmentSample(result)

            "completeVoiceEnrollment" ->
                completeVoiceEnrollment(result)

            "cancelVoiceEnrollment" ->
                cancelVoiceEnrollment(result)

            "getVoiceEnrollmentStatus" ->
                getVoiceEnrollmentStatus(result)

            "hasEnrolledVoiceProfile" ->
                result.success(speakerProfileStorage.hasProfile() ||
                        speakerVerificationEngine.hasEnrolledSpeaker())

            "deleteEnrolledVoiceProfile" ->
                deleteEnrolledVoiceProfile(result)

            "startWakeWordListening" ->
                startWakeWordDetection(result)

            // A manual tap starts a one-shot wake-word-only session. It uses
            // the same Sherpa phrase detector as background mode and does not
            // depend on the Background Listening preference. After a phrase
            // match, the callback confirms microphone release before emitting
            // assistantActivated.
            "startManualWakeWordListening" -> {
                val phrase = call.argument<String>("wakePhrase")?.trim()
                    ?.takeIf { it.isNotBlank() } ?: backgroundWakePhrase
                val assistantName = call.argument<String>("assistantName")?.trim()
                    ?.takeIf { it.isNotBlank() } ?: backgroundAssistantName
                val language = call.argument<String>("languageCode")?.trim()
                    ?.takeIf { it.isNotBlank() } ?: DEFAULT_LANGUAGE
                startBackgroundWakeRecognition(
                    phrase,
                    assistantName,
                    language,
                    result,
                    activationMode = "manual"
                )
            }

            "stopWakeWordListening" ->
                stopWakeWordDetection(result)

            // Flutter calls this after the goodbye TTS utterance has emitted
            // ttsCompleted and command recognition has stopped.
            "returnToWakeWordStandby",
            "completeGoodbyeAndReturnToWakeWordStandby" ->
                returnToWakeWordStandby(result)

            "updateWakeWordConfiguration" -> {
                val phrase = call.argument<String>("wakePhrase")?.trim()
                if (phrase.isNullOrBlank()) {
                    result.error("INVALID_WAKE_PHRASE", "A non-empty wake phrase is required.", null)
                } else {
                    backgroundWakePhrase = phrase
                    result.success(mapOf("success" to true, "wakePhrase" to phrase))
                }
            }

            // ---------------------------------------------
            // TEXT-TO-SPEECH
            // ---------------------------------------------

            "speak" ->
                handleSpeak(call, result)

            "stopSpeaking",
            "cancelSpeaking" ->
                stopSpeaking(result)

            "isSpeaking" ->
                result.success(ttsEngine.isSpeaking())

            "isTtsReady",
            "isTextToSpeechReady" ->
                result.success(ttsEngine.isInitialized())

            // ---------------------------------------------
            // TTS LANGUAGE
            // ---------------------------------------------

            "setTtsLanguage",
            "setLanguage" ->
                setTtsLanguage(call, result)

            "getAvailableLanguages" ->
                getAvailableLanguages(result)

            // ---------------------------------------------
            // TTS VOICE SELECTION
            // ---------------------------------------------

            "setVoiceGender",
            "selectVoiceGender" ->
                setVoiceGender(call, result)

            "setVoice",
            "setVoiceByName",
            "selectVoice" ->
                setVoiceByName(call, result)

            "getAvailableVoices" ->
                getAvailableVoices(result)

            // ---------------------------------------------
            // TTS SPEECH CONFIGURATION
            // ---------------------------------------------

            "setSpeechRate" ->
                setSpeechRate(call, result)

            "setSpeechPitch" ->
                setSpeechPitch(call, result)

            // ---------------------------------------------
            // VOICE STATUS
            // ---------------------------------------------

            "getTtsStatus",
            "getTextToSpeechStatus" ->
                result.success(ttsEngine.getStatus())

            "getVoiceStatus" ->
                result.success(getVoiceStatus())

            // ---------------------------------------------
            // EXISTING SPEECH RECOGNITION
            // ---------------------------------------------

            "startSpeechRecognition" ->
                startSpeechRecognition(call, result)

            "stopSpeechRecognition" ->
                stopSpeechRecognitionAndWait(cancel = false, result = result)

            "cancelSpeechRecognition" ->
                stopSpeechRecognitionAndWait(cancel = true, result = result)

            else ->
                result.notImplemented()
        }
    }

    // ---------------------------------------------------------
    // TTS SPEAK
    // ---------------------------------------------------------

    private fun handleSpeak(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val text = call.argument<String>("text")
            ?.trim()

        if (text.isNullOrBlank()) {
            result.error(
                "INVALID_TEXT",
                "Text to speak cannot be empty.",
                null
            )
            return
        }

        if (!ttsEngine.isInitialized()) {
            result.error(
                "TTS_NOT_READY",
                "Text-to-Speech is not initialized yet.",
                ttsEngine.getStatus()
            )
            return
        }

        try {

            // Preserve the existing language argument.
            val language = call.argument<String>("language")
                ?: call.argument<String>("languageCode")

            if (!language.isNullOrBlank()) {
                if (!ttsEngine.setLanguage(language)) {
                    result.error(
                        "LANGUAGE_NOT_SUPPORTED",
                        "The selected TTS language is unavailable.",
                        mapOf("language" to language)
                    )
                    return
                }
            }

            // Optional gender preference.
            val gender = call.argument<String>("gender")
                ?: call.argument<String>("voiceGender")

            if (!gender.isNullOrBlank()) {
                if (!ttsEngine.setVoiceGender(gender)) {
                    result.error(
                        "VOICE_NOT_AVAILABLE",
                        "The requested voice gender is unavailable.",
                        mapOf("gender" to gender)
                    )
                    return
                }
            }

            // Optional exact installed voice.
            val voiceName = call.argument<String>("voiceName")

            if (!voiceName.isNullOrBlank()) {
                if (!ttsEngine.setVoiceByName(voiceName)) {
                    result.error(
                        "VOICE_NOT_AVAILABLE",
                        "The selected voice is unavailable.",
                        mapOf("voiceName" to voiceName)
                    )
                    return
                }
            }

            // Optional speech rate.
            call.argument<Number>("speechRate")?.toFloat()?.let {
                ttsEngine.setSpeechRate(it)
            }

            // Optional speech pitch.
            call.argument<Number>("speechPitch")?.toFloat()?.let {
                ttsEngine.setSpeechPitch(it)
            }

            // Preserve the existing queue/interrupt behavior.
            val flush = call.argument<Boolean>("flush") ?: true

            val utteranceId = ttsEngine.speakWithId(
                text = text,
                flush = flush
            )

            if (utteranceId != null) {
                // Return the same ID that Android TTS lifecycle callbacks use.
                // NativeBridgeService uses it to correlate completion/error/stop.
                result.success(mapOf("utteranceId" to utteranceId))
            } else {
                result.error(
                    "TTS_FAILED",
                    ttsEngine.getLastError()
                        ?: "Unable to start speech.",
                    ttsEngine.getStatus()
                )
            }

        } catch (exception: Exception) {

            Log.e(TAG, "TTS speak operation failed", exception)

            result.error(
                "TTS_FAILED",
                exception.message ?: "Unable to speak.",
                ttsEngine.getStatus()
            )
        }
    }

    // ---------------------------------------------------------
    // STOP / CANCEL SPEAKING
    // ---------------------------------------------------------

    private fun stopSpeaking(
        result: MethodChannel.Result
    ) {

        try {
            ttsEngine.stopSpeaking()
            result.success(true)

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to stop speech", exception)

            result.error(
                "TTS_STOP_FAILED",
                exception.message ?: "Unable to stop speech.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // LANGUAGE SELECTION
    // ---------------------------------------------------------

    private fun setTtsLanguage(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val language = (
                call.argument<String>("languageCode")
                    ?: call.argument<String>("language")
                )?.trim()

        if (language.isNullOrBlank()) {
            result.error(
                "INVALID_LANGUAGE",
                "A language code is required.",
                null
            )
            return
        }

        try {

            val success = ttsEngine.setLanguage(language)

            if (success) {
                result.success(
                    mapOf(
                        "success" to true,
                        "language" to language,
                        "status" to ttsEngine.getStatus()
                    )
                )
            } else {
                result.error(
                    "LANGUAGE_NOT_SUPPORTED",
                    "The selected language is not supported.",
                    mapOf("language" to language)
                )
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Language selection failed", exception)

            result.error(
                "LANGUAGE_SELECTION_FAILED",
                exception.message ?: "Unable to select language.",
                null
            )
        }
    }

    private fun getAvailableLanguages(
        result: MethodChannel.Result
    ) {
        try {
            result.success(
                ttsEngine.getAvailableLanguages()
            )
        } catch (exception: Exception) {
            result.error(
                "LANGUAGE_LIST_FAILED",
                exception.message ?: "Unable to retrieve languages.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // VOICE GENDER SELECTION
    // ---------------------------------------------------------

    private fun setVoiceGender(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val gender = (
                call.argument<String>("gender")
                    ?: call.argument<String>("voiceGender")
                )?.trim()?.lowercase()

        if (gender.isNullOrBlank()) {
            result.error(
                "INVALID_VOICE_GENDER",
                "A voice gender is required.",
                null
            )
            return
        }

        if (gender !in setOf("male", "female", "default")) {
            result.error(
                "INVALID_VOICE_GENDER",
                "Supported values are male, female and default.",
                mapOf("gender" to gender)
            )
            return
        }

        try {

            val success = ttsEngine.setVoiceGender(gender)

            if (success) {
                result.success(
                    mapOf(
                        "success" to true,
                        "gender" to gender,
                        "status" to ttsEngine.getStatus()
                    )
                )
            } else {
                result.error(
                    "VOICE_NOT_AVAILABLE",
                    "The requested voice gender is unavailable on this device.",
                    mapOf("gender" to gender)
                )
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Voice gender selection failed", exception)

            result.error(
                "VOICE_SELECTION_FAILED",
                exception.message ?: "Unable to select voice gender.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // EXACT VOICE SELECTION
    // ---------------------------------------------------------

    private fun setVoiceByName(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val voiceName = (
                call.argument<String>("voiceName")
                    ?: call.argument<String>("name")
                )?.trim()

        if (voiceName.isNullOrBlank()) {
            result.error(
                "INVALID_VOICE",
                "A voice name is required.",
                null
            )
            return
        }

        try {

            val success = ttsEngine.setVoiceByName(voiceName)

            if (success) {
                result.success(
                    mapOf(
                        "success" to true,
                        "voiceName" to voiceName,
                        "status" to ttsEngine.getStatus()
                    )
                )
            } else {
                result.error(
                    "VOICE_NOT_AVAILABLE",
                    "The selected installed voice could not be found.",
                    mapOf("voiceName" to voiceName)
                )
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Voice selection failed", exception)

            result.error(
                "VOICE_SELECTION_FAILED",
                exception.message ?: "Unable to select voice.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // AVAILABLE VOICES
    // ---------------------------------------------------------

    private fun getAvailableVoices(
        result: MethodChannel.Result
    ) {

        try {
            result.success(
                ttsEngine.getAvailableVoices()
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to retrieve available voices", exception)

            result.error(
                "VOICE_LIST_FAILED",
                exception.message ?: "Unable to retrieve available voices.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // SPEECH RATE
    // ---------------------------------------------------------

    private fun setSpeechRate(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val rate = call.argument<Number>("rate")
            ?.toFloat()
            ?: call.argument<Number>("speechRate")?.toFloat()

        if (rate == null || !rate.isFinite() || rate <= 0f) {
            result.error(
                "INVALID_SPEECH_RATE",
                "A valid positive speech rate is required.",
                null
            )
            return
        }

        try {

            ttsEngine.setSpeechRate(rate)

            result.success(
                mapOf(
                    "success" to true,
                    "speechRate" to rate
                )
            )

        } catch (exception: Exception) {

            result.error(
                "SPEECH_RATE_FAILED",
                exception.message ?: "Unable to change speech rate.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // SPEECH PITCH
    // ---------------------------------------------------------

    private fun setSpeechPitch(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val pitch = call.argument<Number>("pitch")
            ?.toFloat()
            ?: call.argument<Number>("speechPitch")?.toFloat()

        if (pitch == null || !pitch.isFinite() || pitch <= 0f) {
            result.error(
                "INVALID_SPEECH_PITCH",
                "A valid positive speech pitch is required.",
                null
            )
            return
        }

        try {

            ttsEngine.setSpeechPitch(pitch)

            result.success(
                mapOf(
                    "success" to true,
                    "speechPitch" to pitch
                )
            )

        } catch (exception: Exception) {

            result.error(
                "SPEECH_PITCH_FAILED",
                exception.message ?: "Unable to change speech pitch.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // COMBINED VOICE STATUS
    // ---------------------------------------------------------

    private fun getVoiceStatus(): Map<String, Any?> {

        return mapOf(
            "microphonePermission" to hasMicrophonePermission(),

            "voiceServiceRunning" to
                    VoiceForegroundService.isRunning(),

            "wakeWord" to
                    (wakeWordManager?.getStatus() ?: mapOf(
                        "initialized" to false,
                        "listening" to false,
                        "wakeWord" to "hey kutty",
                        "detector" to "sherpa-onnx"
                    )),

            "wakeWordServiceEnabled" to
                    VoiceForegroundService.isWakeWordEnabled(),

            "backgroundWakeRecognitionActive" to backgroundWakeFlowActive,
            "wakeWordStandbyRequested" to wakeWordStandbyRequested,
            "wakeWordListening" to
                    (wakeWordManager?.getStatus()?.get("listening") == true &&
                            backgroundWakeFlowActive),
            "speechRecognitionActive" to
                    (speechEngine.isListening() || activeSpeechSessionId != null),
            "wakeActivationMode" to activeWakeActivationMode,
            "backgroundWakePhrase" to backgroundWakePhrase,
            "wakeLanguageCode" to lastWakeLanguageCode,

            "wakeWordService" to VoiceForegroundService.getAudioHealthStatusSnapshot(),

            "speakerVerification" to mapOf(
                "required" to false,
                "profileEnrolled" to (
                        wakeWordManager?.getStatus()?.get("speakerEnrolled") == true &&
                                speakerVerificationEngine.hasEnrolledSpeaker()
                        ),
                "profileSaved" to speakerProfileStorage.hasProfile(),
                "profileRestored" to speakerVerificationEngine.hasEnrolledSpeaker(),
                "verificationResult" to "Reported per activation event; not inferred from profile existence."
            ),

            "speechRecognition" to
                    speechEngine.getRecognitionStatus(),

            "textToSpeechReady" to
                    ttsEngine.isInitialized(),

            "textToSpeech" to
                    ttsEngine.getStatus()
        )
    }

    // ---------------------------------------------------------
    // SPEECH-TO-TEXT RECOGNITION
    // ---------------------------------------------------------

    private fun startSpeechRecognition(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        if (!hasMicrophonePermission()) {
            result.error("MIC_PERMISSION_DENIED", "Please grant microphone permission to Kutty.", null)
            return
        }
        val languageCode = call.argument<String>("languageCode")?.trim().orEmpty()
        if (languageCode.isBlank()) {
            result.error("INVALID_ARGUMENT", "A speech recognition language is required.", null)
            return
        }
        if (speechEngine.isListening() || activeSpeechSessionId != null) {
            result.error("RECOGNIZER_BUSY", "Speech recognition is already running or starting.", null)
            return
        }
        val requireOffline = call.argument<Boolean>("requireOffline") ?: true
        speechEngine.setOfflineOnly(requireOffline)
        speechEngine.setPartialResultsEnabled(true)
        if (!speechEngine.setLanguage(languageCode)) {
            result.error("INVALID_LANGUAGE", "The selected speech language is invalid.", null)
            return
        }

        val wakeServiceBeforeHandover =
            VoiceForegroundService.getAudioHealthStatusSnapshot()
        val handoverSource =
            if (wakeServiceBeforeHandover["serviceRunning"] == true ||
                wakeServiceBeforeHandover["microphoneRecording"] == true
            ) "wakeWord" else "idle"

        emitEvent("microphoneHandoverStarted", mapOf(
            "from" to handoverSource,
            "to" to "speechRecognition",
            "reason" to "speechRecognitionRequested",
            "serviceBeforeHandover" to wakeServiceBeforeHandover
        ))
        stopWakeWordServiceAndWait { microphoneReleased ->
            if (disposed.get()) return@stopWakeWordServiceAndWait
            if (!microphoneReleased) {
                emitEvent("microphoneHandoverFailed", mapOf(
                    "from" to "wakeWord",
                    "to" to "speechRecognition",
                    "microphoneReleased" to false,
                    "service" to VoiceForegroundService.getAudioHealthStatusSnapshot()
                ))
                result.error("MICROPHONE_RELEASE_NOT_CONFIRMED",
                    "Speech recognition was not started because Kutty's wake-word microphone has not been released.",
                    VoiceForegroundService.getAudioHealthStatusSnapshot())
                return@stopWakeWordServiceAndWait
            }
            emitEvent("microphoneHandoverCompleted", mapOf(
                "from" to "wakeWord",
                "to" to "speechRecognition",
                "microphoneReleased" to true
            ))
            speechEngine.initialize { initialized, message ->
                if (disposed.get()) return@initialize
                if (!initialized) {
                    emitEvent("microphoneHandoverFailed", mapOf(
                        "from" to handoverSource,
                        "to" to "speechRecognition",
                        "microphoneReleased" to true,
                        "stage" to "speechRecognizerInitialization",
                        "message" to (message ?: "Unable to initialize speech recognition.")
                    ))
                    val errorCode = when {
                        !hasMicrophonePermission() -> "MIC_PERMISSION_DENIED"
                        requireOffline && !speechEngine.isOfflineRecognitionAvailable() ->
                            "OFFLINE_RECOGNITION_UNAVAILABLE"
                        else -> "SPEECH_RECOGNIZER_INIT_FAILED"
                    }
                    result.error(errorCode, message ?: "Unable to initialize speech recognition.",
                        speechEngine.getRecognitionStatus())
                    return@initialize
                }
                val sessionId = UUID.randomUUID().toString()
                // Set the session before startListening(): some recognizers can
                // deliver onReady/onError synchronously during that call.
                activeSpeechSessionId = sessionId
                if (speechEngine.startListening()) {
                    emitEvent("speechRecognitionSessionStarted", mapOf(
                        "sessionId" to sessionId,
                        "languageCode" to languageCode,
                        "offlineOnly" to requireOffline
                    ))
                    // Keep the boolean response expected by NativeBridgeService.
                    result.success(true)
                } else {
                    if (activeSpeechSessionId == sessionId) activeSpeechSessionId = null
                    emitEvent("microphoneHandoverFailed", mapOf(
                        "from" to handoverSource,
                        "to" to "speechRecognition",
                        "microphoneReleased" to true,
                        "stage" to "speechRecognizerStart",
                        "message" to (speechEngine.getLastError()
                            ?: "Unable to start speech recognition.")
                    ))
                    emitEvent("speechRecognitionStartFailed", mapOf(
                        "sessionId" to sessionId,
                        "message" to (speechEngine.getLastError() ?: "Unable to start speech recognition.")
                    ))
                    result.error("SPEECH_RECOGNITION_START_FAILED",
                        speechEngine.getLastError() ?: "Unable to start speech recognition.",
                        speechEngine.getRecognitionStatus())
                }
            }
        }
    }

    // ---------------------------------------------------------
    // RAW AUDIO RECORDING
    // ---------------------------------------------------------

    private fun startRawRecording(
        result: MethodChannel.Result
    ) {

        if (!hasMicrophonePermission()) {
            result.error(
                "MIC_PERMISSION_DENIED",
                "Please grant microphone permission to Kutty.",
                null
            )
            return
        }

        val wakeAudioStatus = VoiceForegroundService.getAudioHealthStatusSnapshot()
        if (wakeAudioStatus["serviceRunning"] == true ||
            wakeAudioStatus["microphoneRecording"] == true ||
            speechEngine.isListening() ||
            activeSpeechSessionId != null
        ) {
            result.error(
                "MICROPHONE_BUSY",
                "The microphone is owned by Kutty's wake-word service or speech recognizer. Complete that session before starting raw recording.",
                wakeAudioStatus
            )
            return
        }

        try {

            val recorder = audioRecorder
                ?: AudioRecorder(context.applicationContext)
            audioRecorder = recorder

            if (recorder.start()) {

                result.success(true)

            } else {

                val message = recorder.getLastError()
                    ?: "Unable to start microphone recording."

                recorder.release()
                audioRecorder = null

                result.error(
                    "AUDIO_START_FAILED",
                    message,
                    null
                )
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Audio recording start failed", exception)

            result.error(
                "AUDIO_START_FAILED",
                exception.message ?: "Unable to start microphone.",
                null
            )
        }
    }

    private fun stopRawRecording(
        result: MethodChannel.Result
    ) {

        try {

            val recorder = audioRecorder
            if (recorder == null) {
                result.success(true)
                return
            }
            val stopped = recorder.stop()
            val released = recorder.release()
            if (!stopped || !released) {
                result.error(
                    "MICROPHONE_RELEASE_NOT_CONFIRMED",
                    "Raw microphone recording did not confirm a complete stop and release.",
                    mapOf(
                        "stopped" to stopped,
                        "released" to released,
                        "lastError" to recorder.getLastError()
                    )
                )
                return
            }
            audioRecorder = null
            emitEvent("microphoneHandoverCompleted", mapOf(
                "from" to "rawRecording",
                "to" to "idle",
                "microphoneReleased" to true
            ))
            result.success(true)

        } catch (exception: Exception) {

            Log.e(TAG, "Audio recording stop failed", exception)

            result.error(
                "AUDIO_STOP_FAILED",
                exception.message ?: "Unable to stop microphone.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // FOREGROUND VOICE SERVICE
    // ---------------------------------------------------------

    private fun startBackgroundService(
        call: MethodCall,
        result: MethodChannel.Result
    ) {
        val wakePhrase = call.argument<String>("wakePhrase")?.trim()
            ?.takeIf { it.isNotBlank() } ?: backgroundWakePhrase
        val assistantName = call.argument<String>("assistantName")?.trim()
            ?.takeIf { it.isNotBlank() } ?: "Kutty"
        val languageCode = call.argument<String>("languageCode")?.trim()
            ?.takeIf { it.isNotBlank() } ?: DEFAULT_LANGUAGE

        startBackgroundWakeRecognition(wakePhrase, assistantName, languageCode, result)
    }

    private fun stopBackgroundService(result: MethodChannel.Result) {
        wakeWordStandbyRequested = false
        backgroundWakeFlowActive = false
        stopWakeWordServiceAndWait { microphoneReleased ->
            if (disposed.get()) return@stopWakeWordServiceAndWait
            if (microphoneReleased) {
                emitEvent("wakeWordStatusChanged", mapOf(
                    "listening" to false,
                    "service" to VoiceForegroundService.getAudioHealthStatusSnapshot(),
                    "reason" to "stopped"))
                result.success(mapOf(
                    "success" to true, "microphoneReleased" to true,
                    "status" to VoiceForegroundService.getAudioHealthStatusSnapshot()))
            } else {
                result.error("SERVICE_STOP_NOT_CONFIRMED",
                    "The voice service did not confirm microphone release.",
                    VoiceForegroundService.getAudioHealthStatusSnapshot())
            }
        }
    }

    // ---------------------------------------------------------
    // MICROPHONE PERMISSION
    // ---------------------------------------------------------

    private fun hasMicrophonePermission(): Boolean {

        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    /** Requests RECORD_AUDIO through the foreground FlutterActivity. */
    private fun requestMicrophonePermission(result: MethodChannel.Result) {
        if (hasMicrophonePermission()) {
            result.success(permissionResult(true, "Microphone permission already granted."))
            return
        }

        val activity = activityProvider()
        if (activity == null || activity.isFinishing || activity.isDestroyed) {
            result.error(
                "ACTIVITY_UNAVAILABLE",
                "Open Kutty before requesting microphone permission.",
                null
            )
            return
        }

        if (pendingMicrophonePermissionResult != null) {
            result.error(
                "PERMISSION_REQUEST_IN_PROGRESS",
                "A microphone permission request is already in progress.",
                null
            )
            return
        }

        pendingMicrophonePermissionResult = result
        try {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                REQUEST_MICROPHONE_PERMISSION
            )
        } catch (exception: Exception) {
            pendingMicrophonePermissionResult = null
            Log.e(TAG, "Unable to request microphone permission", exception)
            result.error(
                "PERMISSION_REQUEST_FAILED",
                exception.message ?: "Unable to request microphone permission.",
                null
            )
        }
    }

    /** Receives the permission decision from MainActivity. */
    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != REQUEST_MICROPHONE_PERMISSION) return false

        val granted = hasMicrophonePermission() ||
                grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        val pending = pendingMicrophonePermissionResult
        pendingMicrophonePermissionResult = null

        pending?.success(
            permissionResult(
                granted,
                if (granted) {
                    "Microphone permission granted."
                } else {
                    "Microphone permission was denied. You can enable it in Android app settings."
                }
            )
        )
        return true
    }

    private fun permissionResult(
        granted: Boolean,
        message: String
    ): Map<String, Any> = mapOf(
        "permissionId" to "microphone",
        "isGranted" to granted,
        "isRequired" to true,
        "isSpecialAccess" to false,
        "message" to message
    )

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun dispose() {
        if (!disposed.compareAndSet(false, true)) return

        // Stop any recognizer owned by this channel before releasing engines.
        activeSpeechSessionId = null
        try {
            speechEngine.cancelListening()
        } catch (exception: Exception) {
            Log.w(TAG, "Speech recognizer cancellation failed.", exception)
        }

        try {
            audioRecorder?.let { recorder ->
                val stopped = recorder.stop()
                val released = recorder.release()
                if (!stopped || !released) {
                    Log.w(TAG, "Raw recorder shutdown was not fully confirmed.")
                }
            }
        } catch (exception: Exception) {
            Log.w(TAG, "Raw audio recorder cleanup failed.", exception)
        }
        audioRecorder = null

        // Stop PCM wake-word detection and detach the manager before shutdown.
        wakeWordStandbyRequested = false
        backgroundWakeFlowActive = false
        wakeWordManager?.stopListening()
        val stopAccepted = VoiceForegroundService.stop(context) { microphoneReleased ->
            VoiceForegroundService.setWakeWordManager(null)

            if (microphoneReleased) {
                try {
                    wakeWordManager?.release()
                } catch (exception: Exception) {
                    Log.w(TAG, "Wake-word manager cleanup failed.", exception)
                }
                wakeWordManager = null
                wakeWordEngine = null
            } else {
                // Do not release an engine that a surviving recorder thread
                // might still be using. Detaching prevents new PCM dispatch.
                Log.e(TAG, "Microphone release was not confirmed during dispose; manager retained safely.")
            }

            synchronized(enrollmentLock) {
                voiceEnrollmentManager?.release()
                voiceEnrollmentManager = null
                enrollmentEmbeddingEngine?.release()
                enrollmentEmbeddingEngine = null
            }

            try {
                speechEngine.release()
            } catch (exception: Exception) {
                Log.w(TAG, "Speech engine cleanup failed.", exception)
            }

            pendingMicrophonePermissionResult?.error(
                "VOICE_CHANNEL_DISPOSED",
                "Voice channel was closed before the permission request completed.",
                null
            )
            pendingMicrophonePermissionResult = null

            try {
                ttsEngine.stopSpeaking()
                ttsEngine.shutdown()
            } catch (exception: Exception) {
                Log.e(TAG, "TTS cleanup failed.", exception)
            }

            eventSink = null
            synchronized(pendingEventLock) { pendingEvents.clear() }
            methodChannel?.setMethodCallHandler(null)
            methodChannel = null
        }

        if (!stopAccepted) {
            Log.e(TAG, "Voice service stop request was rejected during dispose.")
            // The stop helper reports failure through its callback when the
            // request cannot be accepted; do not release the wake manager here.
        }
    }


    /**
     * Detaches the Flutter MethodChannel without destroying the engines.
     * Use dispose() when the owning Android lifecycle is ending.
     */
    fun unregister() {

        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }
}
