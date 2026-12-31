package com.example.personalassistant.kutty.voice

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.core.content.ContextCompat
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

class SpeechRecognitionEngine(
    private val context: Context
) {

    companion object {
        private const val TAG = "KuttySpeechEngine"
        private const val CONTINUOUS_RESTART_DELAY_MS = 350L
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    private var speechRecognizer: SpeechRecognizer? = null

    private val isListening = AtomicBoolean(false)

    // Prevents duplicate startListening() calls while Android is preparing the recognizer.
    private val startRequested = AtomicBoolean(false)

    // Invalidates callbacks from a start request cancelled before Android is ready.
    private val lifecycleGeneration = java.util.concurrent.atomic.AtomicLong(0L)
    @Volatile private var pendingStartGeneration: Long = 0L

    @Volatile
    private var isInitialized = false

    @Volatile
    private var lastError: String? = null

    @Volatile
    private var recognizedText: String = ""

    @Volatile
    private var selectedLanguage: String =
        Locale.getDefault().toLanguageTag()

    @Volatile
    private var offlineOnly: Boolean = true

    @Volatile
    private var partialResultsEnabled: Boolean = true

    // Background mode keeps requesting a new recognition session after each
    // completed utterance. Manual mode remains single-session by default.
    private val continuousListening = AtomicBoolean(false)
    private val restartPending = AtomicBoolean(false)

    // ---------------------------------------------------------
    // CALLBACKS
    // ---------------------------------------------------------

    @Volatile
    var onResult: ((String) -> Unit)? = null

    @Volatile
    var onPartialResult: ((String) -> Unit)? = null

    @Volatile
    var onError: ((String) -> Unit)? = null

    @Volatile
    var onReadyForSpeech: (() -> Unit)? = null

    @Volatile
    var onListeningStarted: (() -> Unit)? = null

    @Volatile
    var onListeningStopped: (() -> Unit)? = null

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
    // AVAILABILITY
    // ---------------------------------------------------------

    fun isRecognitionAvailable(): Boolean {
        return try {
            SpeechRecognizer.isRecognitionAvailable(context)
        } catch (exception: Exception) {
            Log.e(TAG, "Recognition availability check failed", exception)
            false
        }
    }

    fun isOfflineRecognitionAvailable(): Boolean {
        return try {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
        } catch (exception: Exception) {
            Log.e(TAG, "Offline availability check failed", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // LANGUAGE
    // ---------------------------------------------------------

    fun setLanguage(languageTag: String): Boolean {
        if (languageTag.isBlank()) {
            return false
        }

        return try {
            val requestedTag = languageTag.trim().replace('_', '-')
            val locale = Locale.forLanguageTag(requestedTag)
            // Reject malformed/undefined tags instead of silently selecting a default.
            if (locale.language.isBlank() || locale.language == "und") return false
            val canonicalTag = locale.toLanguageTag()
            if (canonicalTag == "und") return false
            selectedLanguage = canonicalTag
            true
        } catch (_: Exception) {
            false
        }
    }

    fun getLanguage(): String {
        return selectedLanguage
    }

    /**
     * When true, Kutty refuses to use a recognizer that may rely
     * on remote processing.
     *
     * When false, the default Android recognition service may be used.
     */
    fun setOfflineOnly(enabled: Boolean) {
        offlineOnly = enabled
    }

    fun isOfflineOnly(): Boolean {
        return offlineOnly
    }

    fun setPartialResultsEnabled(enabled: Boolean) {
        partialResultsEnabled = enabled
    }

    // ---------------------------------------------------------
    // INITIALIZATION
    // ---------------------------------------------------------

    fun initialize(
        callback: ((Boolean, String?) -> Unit)? = null
    ) {
        val posted = mainHandler.post {

            if (!hasMicrophonePermission()) {
                lastError = "Microphone permission has not been granted."
                callback?.invoke(false, lastError)
                reportError(lastError!!)
                return@post
            }

            if (offlineOnly && !isOfflineRecognitionAvailable()) {
                lastError =
                    "On-device speech recognition is unavailable on this device."
                callback?.invoke(false, lastError)
                reportError(lastError!!)
                return@post
            }

            if (!offlineOnly && !isRecognitionAvailable()) {
                lastError =
                    "No Android speech recognition service is available."
                callback?.invoke(false, lastError)
                reportError(lastError!!)
                return@post
            }

            try {
                destroyRecognizer()

                speechRecognizer = if (offlineOnly) {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                        throw UnsupportedOperationException(
                            "On-device recognition requires Android 12 or later."
                        )
                    }

                    SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
                } else {
                    SpeechRecognizer.createSpeechRecognizer(context)
                }

                speechRecognizer?.setRecognitionListener(
                    createRecognitionListener()
                )

                isInitialized = true
                lastError = null

                callback?.invoke(true, null)

            } catch (exception: Exception) {
                Log.e(TAG, "Speech recognizer initialization failed", exception)

                isInitialized = false
                lastError =
                    exception.message ?: "Unable to initialize speech recognition."

                destroyRecognizer()

                callback?.invoke(false, lastError)
                reportError(lastError!!)
            }
        }

        if (!posted) {
            isInitialized = false
            lastError = "Unable to schedule speech recognizer initialization on the Android main thread."
            callback?.invoke(false, lastError)
            reportError(lastError!!)
        }
    }

    // ---------------------------------------------------------
    // START LISTENING
    // ---------------------------------------------------------

    /**
     * Starts one recognition session. This preserves the existing manual flow.
     */
    fun startListening(): Boolean {
        continuousListening.set(false)
        return requestListeningStart()
    }

    /**
     * Starts background-style recognition that restarts after each completed
     * utterance. The caller must run this only while an appropriate foreground
     * microphone service is active and must stop it during microphone handover.
     */
    fun startContinuousListening(): Boolean {
        continuousListening.set(true)
        return requestListeningStart()
    }

    /**
     * Stops continuous mode and the current recognition session.
     */
    fun stopContinuousListening() {
        continuousListening.set(false)
        restartPending.set(false)
        stopListening()
    }

    private fun requestListeningStart(): Boolean {
        if (!hasMicrophonePermission()) {
            isListening.set(false)
            reportError("Microphone permission has not been granted.")
            return false
        }

        if (isListening.get() || startRequested.get()) {
            return true
        }

        if (!isInitialized) {
            isListening.set(false)
            reportError("Speech recognizer is not initialized.")
            return false
        }

        if (!startRequested.compareAndSet(false, true)) {
            return true
        }

        pendingStartGeneration = lifecycleGeneration.incrementAndGet()
        val requestGeneration = pendingStartGeneration
        val posted = mainHandler.post {
            if (requestGeneration != lifecycleGeneration.get() ||
                !startRequested.get()
            ) {
                return@post
            }
            startRecognitionInternal()
        }

        if (!posted) {
            startRequested.set(false)
            isListening.set(false)
            reportError("Unable to schedule speech recognition on the Android main thread.")
            return false
        }

        // This only means the start request was queued. The engine becomes
        // listening only after Android calls onReadyForSpeech().
        return true
    }

    private fun startRecognitionInternal() {

        if (!isInitialized) {
            failStart("Speech recognizer is not initialized.")
            return
        }

        if (isListening.get()) {
            startRequested.set(false)
            return
        }

        val recognizer = speechRecognizer

        if (recognizer == null) {
            failStart("Speech recognizer is unavailable.")
            return
        }

        try {
            recognizedText = ""
            lastError = null

            val intent = Intent(
                RecognizerIntent.ACTION_RECOGNIZE_SPEECH
            ).apply {

                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                )

                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE,
                    selectedLanguage
                )

                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE,
                    selectedLanguage
                )

                putExtra(
                    RecognizerIntent.EXTRA_PARTIAL_RESULTS,
                    partialResultsEnabled
                )

                putExtra(
                    RecognizerIntent.EXTRA_MAX_RESULTS,
                    5
                )

                putExtra(
                    RecognizerIntent.EXTRA_CALLING_PACKAGE,
                    context.packageName
                )

                putExtra(
                    RecognizerIntent.EXTRA_PREFER_OFFLINE,
                    offlineOnly
                )

                putExtra(
                    RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS,
                    1200L
                )

                putExtra(
                    RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS,
                    800L
                )
            }

            // Do not mark the engine as listening yet. Android confirms
            // that state through RecognitionListener.onReadyForSpeech().
            isListening.set(false)

            recognizer.startListening(intent)

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to start speech recognition", exception)

            failStart(
                exception.message ?: "Unable to start speech recognition."
            )
        }
    }

    private fun failStart(message: String) {
        startRequested.set(false)
        isListening.set(false)
        lastError = message
        safelyInvoke("Listening-stopped callback failed") {
            onListeningStopped?.invoke()
        }
        reportError(message)
    }

    // ---------------------------------------------------------
    // STOP LISTENING
    // ---------------------------------------------------------

    fun stopListening() {
        continuousListening.set(false)
        restartPending.set(false)
        val wasStarting = startRequested.getAndSet(false)
        lifecycleGeneration.incrementAndGet()
        mainHandler.post {
            try {
                if (wasStarting && !isListening.get()) {
                    // Android has not confirmed readiness yet. Cancel the pending
                    // request rather than calling stopListening() too early.
                    speechRecognizer?.cancel()
                    isListening.set(false)
                    safelyInvoke("Listening-stopped callback failed") {
                        onListeningStopped?.invoke()
                    }
                } else if (isListening.get()) {
                    speechRecognizer?.stopListening()
                }
            } catch (exception: Exception) {
                startRequested.set(false)
                isListening.set(false)
                Log.e(TAG, "Stop listening failed", exception)
                reportError("Unable to stop speech recognition.")
            }
        }
    }

    // ---------------------------------------------------------
    // CANCEL LISTENING
    // ---------------------------------------------------------

    fun cancelListening() {
        continuousListening.set(false)
        restartPending.set(false)
        lifecycleGeneration.incrementAndGet()
        startRequested.set(false)
        mainHandler.post {
            try {
                speechRecognizer?.cancel()
            } catch (exception: Exception) {
                Log.e(TAG, "Cancel listening failed", exception)
            } finally {
                startRequested.set(false)
                isListening.set(false)
                safelyInvoke("Listening-stop callback failed") {
                    onListeningStopped?.invoke()
                }
            }
        }
    }

    // ---------------------------------------------------------
    // RECOGNITION LISTENER
    // ---------------------------------------------------------

    private fun createRecognitionListener(): RecognitionListener {

        return object : RecognitionListener {

            override fun onReadyForSpeech(params: Bundle?) {
                // Ignore a late ready callback after stop/cancel/release.
                if (!startRequested.get() ||
                    pendingStartGeneration != lifecycleGeneration.get()
                ) {
                    Log.d(TAG, "Ignoring stale onReadyForSpeech callback.")
                    try { speechRecognizer?.cancel() } catch (_: Exception) { }
                    return
                }
                startRequested.set(false)
                isListening.set(true)
                safelyInvoke("Ready-for-speech callback failed") {
                    onReadyForSpeech?.invoke()
                }
                safelyInvoke("Listening-start callback failed") {
                    onListeningStarted?.invoke()
                }
            }

            override fun onBeginningOfSpeech() {
                Log.d(TAG, "Speech detected")
            }

            override fun onRmsChanged(rmsdB: Float) {
                // Audio input level is available here if required.
            }

            override fun onBufferReceived(buffer: ByteArray?) {
                // Optional raw audio callback from the recognition service.
            }

            override fun onEndOfSpeech() {
                Log.d(TAG, "End of speech detected")
            }

            override fun onError(error: Int) {
                startRequested.set(false)
                isListening.set(false)

                val message = getErrorMessage(error)
                lastError = message

                Log.e(TAG, "Recognition error: $message (code=$error)")

                reportError(message)

                if (continuousListening.get() && isRecoverableContinuousError(error)) {
                    scheduleContinuousRestart("recoverable error $error")
                } else {
                    continuousListening.set(false)
                    restartPending.set(false)
                    safelyInvoke("Listening-stop callback failed") {
                        onListeningStopped?.invoke()
                    }
                }
            }

            override fun onResults(results: Bundle?) {
                startRequested.set(false)
                isListening.set(false)

                val matches = results?.getStringArrayList(
                    SpeechRecognizer.RESULTS_RECOGNITION
                )

                val result = matches
                    ?.firstOrNull()
                    ?.trim()
                    .orEmpty()

                if (result.isNotBlank()) {
                    recognizedText = result
                    lastError = null
                    safelyInvoke("Recognition-result callback failed") {
                        onResult?.invoke(result)
                    }
                } else {
                    lastError = "No speech was recognized."
                    reportError(lastError!!)
                }

                if (continuousListening.get()) {
                    scheduleContinuousRestart("recognition result")
                } else {
                    safelyInvoke("Listening-stop callback failed") {
                        onListeningStopped?.invoke()
                    }
                }
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val matches = partialResults?.getStringArrayList(
                    SpeechRecognizer.RESULTS_RECOGNITION
                )

                val result = matches
                    ?.firstOrNull()
                    ?.trim()
                    .orEmpty()

                if (result.isNotBlank()) {
                    safelyInvoke("Partial-result callback failed") {
                        onPartialResult?.invoke(result)
                    }
                }
            }

            override fun onEvent(
                eventType: Int,
                params: Bundle?
            ) {
                Log.d(TAG, "Recognition event: $eventType")
            }
        }
    }

    // ---------------------------------------------------------
    // CONTINUOUS BACKGROUND RECOGNITION
    // ---------------------------------------------------------

    private fun isRecoverableContinuousError(error: Int): Boolean {
        return error == SpeechRecognizer.ERROR_NO_MATCH ||
                error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT ||
                error == SpeechRecognizer.ERROR_RECOGNIZER_BUSY
    }

    private fun scheduleContinuousRestart(reason: String) {
        if (!continuousListening.get()) return
        if (!restartPending.compareAndSet(false, true)) return

        Log.d(TAG, "Scheduling continuous recognition restart: $reason")

        mainHandler.postDelayed({
            restartPending.set(false)

            // A wake phrase callback may have stopped background recognition
            // to hand the microphone to command recognition.
            if (!continuousListening.get()) return@postDelayed

            if (!isInitialized || speechRecognizer == null) {
                continuousListening.set(false)
                Log.e(TAG, "Continuous recognition stopped: recognizer is unavailable.")
                onListeningStopped?.invoke()
                return@postDelayed
            }

            val restarted = requestListeningStart()
            if (!restarted) {
                continuousListening.set(false)
                onListeningStopped?.invoke()
            }
        }, CONTINUOUS_RESTART_DELAY_MS)
    }

    // ---------------------------------------------------------
    // ERROR MESSAGES
    // ---------------------------------------------------------

    private fun getErrorMessage(error: Int): String {
        return when (error) {

            SpeechRecognizer.ERROR_AUDIO ->
                "Audio recording error."

            SpeechRecognizer.ERROR_CLIENT ->
                "Speech recognition client error."

            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                "Microphone permission is required."

            SpeechRecognizer.ERROR_NETWORK ->
                "Network error during speech recognition."

            SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                "Speech recognition network timeout."

            SpeechRecognizer.ERROR_NO_MATCH ->
                "No matching speech was found."

            SpeechRecognizer.ERROR_RECOGNIZER_BUSY ->
                "Speech recognizer is busy. Please try again."

            SpeechRecognizer.ERROR_SERVER ->
                "Speech recognition service error."

            SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                "No speech was detected."

            SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                if (offlineOnly) {
                    "The offline speech language '$selectedLanguage' is not installed or supported by this device. " +
                            "Install the language pack in your Android speech recognition settings, then try again. " +
                            "Kutty is still in offline-only mode and has not switched to online recognition."
                } else {
                    "The speech language '$selectedLanguage' is unavailable in the Android speech recognition service. " +
                            "Choose another supported language and try again."
                }

            else ->
                "Speech recognition failed. Error code: $error"
        }
    }

    private inline fun safelyInvoke(
        label: String,
        callback: () -> Unit
    ) {
        try {
            callback()
        } catch (exception: Exception) {
            Log.e(TAG, label, exception)
        }
    }

    private fun reportError(message: String) {
        lastError = message

        mainHandler.post {
            onError?.invoke(message)
        }
    }

    // ---------------------------------------------------------
    // STATUS
    // ---------------------------------------------------------

    fun isListening(): Boolean {
        return isListening.get()
    }

    fun isContinuousListening(): Boolean {
        return continuousListening.get()
    }

    fun isInitialized(): Boolean {
        return isInitialized
    }

    fun getLastRecognizedText(): String {
        return recognizedText
    }

    fun getLastError(): String? {
        return lastError
    }

    fun getRecognitionStatus(): Map<String, Any?> {
        return mapOf(
            "isInitialized" to isInitialized,
            "isListening" to isListening(),
            "continuousListening" to isContinuousListening(),
            "restartPending" to restartPending.get(),
            "startRequested" to startRequested.get(),
            "lifecycleGeneration" to lifecycleGeneration.get(),
            "hasMicrophonePermission" to hasMicrophonePermission(),
            "recognitionAvailable" to isRecognitionAvailable(),
            "offlineRecognitionAvailable" to isOfflineRecognitionAvailable(),
            "offlineOnly" to offlineOnly,
            "language" to selectedLanguage,
            "lastRecognizedText" to recognizedText,
            "lastError" to lastError
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun release() {
        continuousListening.set(false)
        restartPending.set(false)
        lifecycleGeneration.incrementAndGet()
        startRequested.set(false)
        isListening.set(false)
        mainHandler.post {
            startRequested.set(false)
            isListening.set(false)
            destroyRecognizer()

            isInitialized = false
            recognizedText = ""

            onResult = null
            onPartialResult = null
            onError = null
            onReadyForSpeech = null
            onListeningStarted = null
            onListeningStopped = null
        }
    }

    private fun destroyRecognizer() {
        try {
            speechRecognizer?.cancel()
            speechRecognizer?.destroy()
        } catch (exception: Exception) {
            Log.w(TAG, "Recognizer cleanup failed", exception)
        } finally {
            speechRecognizer = null
            isInitialized = false
            startRequested.set(false)
            isListening.set(false)
            restartPending.set(false)
        }
    }
}
