package com.example.personalassistant.kutty.voice

import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Kutty Native Text-To-Speech Engine.
 *
 * Single owner of Android TextToSpeech.
 *
 * Responsibilities:
 * - TTS initialization
 * - Language selection
 * - Voice selection
 * - Male / female voice preference
 * - Speech rate and pitch
 * - Speech queue management
 * - Speech progress callbacks
 * - Speech cancellation
 * - TTS status reporting
 *
 * Flutter must access this engine through VoiceChannel.
 */
class TextToSpeechEngine(
    private val context: Context
) : TextToSpeech.OnInitListener {

    companion object {
        private const val TAG = "KuttyTTS"

        private const val DEFAULT_LANGUAGE = "en-IN"
        private const val DEFAULT_SPEECH_RATE = 1.0f
        private const val DEFAULT_PITCH = 1.0f

        private const val MIN_SPEECH_RATE = 0.5f
        private const val MAX_SPEECH_RATE = 2.0f

        private const val MIN_SPEECH_PITCH = 0.5f
        private const val MAX_SPEECH_PITCH = 2.0f
    }

    // ---------------------------------------------------------
    // ANDROID TTS INSTANCE
    // ---------------------------------------------------------

    @Volatile
    private var textToSpeech: TextToSpeech? = null

    @Volatile
    private var initialized = false

    @Volatile
    private var initializing = false

    @Volatile
    private var initializationStatus = TextToSpeech.ERROR

    @Volatile
    private var shuttingDown = false

    // ---------------------------------------------------------
    // SELECTED SETTINGS
    // ---------------------------------------------------------

    @Volatile
    private var selectedLanguage = DEFAULT_LANGUAGE

    @Volatile
    private var selectedVoiceName: String? = null

    @Volatile
    private var selectedGender = "default"

    @Volatile
    private var speechRate = DEFAULT_SPEECH_RATE

    @Volatile
    private var speechPitch = DEFAULT_PITCH

    // ---------------------------------------------------------
    // STATUS
    // ---------------------------------------------------------

    @Volatile
    private var lastError: String? = null

    @Volatile
    private var speaking = false

    /**
     * Maps utterance IDs to actual speech text.
     * This prevents Flutter from receiving internal IDs
     * instead of the text being spoken.
     */
    private val pendingUtterances =
        ConcurrentHashMap<String, String>()

    // ---------------------------------------------------------
    // CALLBACKS
    // ---------------------------------------------------------

    /**
     * Initialization callback.
     */
    @Volatile
    var onInitialized: ((Boolean, String?) -> Unit)? = null

    /**
     * Called when speech starts.
     *
     * First parameter: exact Android utterance ID returned by speakWithId().
     * Second parameter: actual spoken text.
     */
    @Volatile
    var onSpeechStarted: ((String, String) -> Unit)? = null

    /**
     * Called when speech completes.
     *
     * First parameter: exact Android utterance ID returned by speakWithId().
     * Second parameter: actual spoken text.
     */
    @Volatile
    var onSpeechCompleted: ((String, String) -> Unit)? = null

    /**
     * Called when speech encounters an error.
     *
     * First parameter: utterance ID.
     * Second parameter: error message.
     */
    @Volatile
    var onSpeechError: ((String, String) -> Unit)? = null

    /**
     * Called when speech is cancelled or interrupted.
     *
     * First parameter: exact Android utterance ID returned by speakWithId().
     * Second parameter: actual spoken text.
     */
    @Volatile
    var onSpeechStopped: ((String, String) -> Unit)? = null

    // ---------------------------------------------------------
    // INITIALIZATION
    // ---------------------------------------------------------

    @Synchronized
    fun initialize() {

        if (initialized || initializing || shuttingDown) {
            return
        }

        try {

            initializing = true
            lastError = null

            textToSpeech = TextToSpeech(
                context.applicationContext,
                this
            )

            Log.d(TAG, "TTS initialization requested.")

        } catch (exception: Exception) {

            initializing = false
            initialized = false

            lastError = exception.message
                ?: "Unable to initialize text-to-speech."

            Log.e(TAG, "Initialization failed", exception)

            onInitialized?.invoke(false, lastError)
        }
    }

    /**
     * Android initialization callback.
     */
    override fun onInit(status: Int) {

        if (shuttingDown) return

        initializationStatus = status
        initializing = false

        if (status != TextToSpeech.SUCCESS) {

            initialized = false

            lastError =
                "Android text-to-speech initialization failed."

            Log.e(TAG, lastError ?: "TTS initialization failed")

            onInitialized?.invoke(false, lastError)

            return
        }

        initialized = true

        configureProgressListener()

        // Apply the user's selected language.
        val languageSuccess = setLanguage(selectedLanguage)

        if (!languageSuccess) {

            lastError =
                "Default language is unavailable. Select an installed language."

            Log.w(TAG, lastError ?: "Language unavailable.")
        }

        // Apply the selected voice preference.
        if (selectedGender != "default") {

            if (!setVoiceGender(selectedGender)) {
                Log.w(
                    TAG,
                    "Saved voice preference is unavailable: $selectedGender"
                )
            }

        } else if (!selectedVoiceName.isNullOrBlank()) {

            setVoiceByName(selectedVoiceName!!)
        }

        // Apply saved speech configuration.
        applySpeechSettings()

        Log.d(TAG, "TTS initialized successfully.")

        onInitialized?.invoke(
            true,
            lastError
        )
    }

    // ---------------------------------------------------------
    // SPEAK
    // ---------------------------------------------------------

    /**
     * Backward-compatible Boolean API for existing native callers.
     * New Flutter bridge calls should use [speakWithId] so each request
     * can be correlated with its lifecycle events.
     */
    @Synchronized
    fun speak(
        text: String,
        flush: Boolean = true
    ): Boolean = speakWithId(text, flush) != null

    /**
     * Queues speech and returns the exact utterance ID used by Android TTS.
     * Returns null when the utterance could not be queued.
     */
    @Synchronized
    fun speakWithId(
        text: String,
        flush: Boolean = true
    ): String? {

        if (text.isBlank()) {

            lastError = "Speech text cannot be empty."

            return null
        }

        if (!initialized || shuttingDown) {

            lastError = "Text-to-speech is not initialized."

            return null
        }

        val engine = textToSpeech

        if (engine == null) {

            lastError = "Text-to-speech engine is unavailable."

            return null
        }

        var registeredUtteranceId: String? = null

        return try {

            val utteranceId = UUID.randomUUID().toString()
            registeredUtteranceId = utteranceId

            val queueMode = if (flush) {
                TextToSpeech.QUEUE_FLUSH
            } else {
                TextToSpeech.QUEUE_ADD
            }

            // QUEUE_FLUSH interrupts every currently queued utterance.
            // Notify Flutter before removing their IDs so it can close each
            // corresponding lifecycle entry exactly once. Later Android
            // onStop callbacks will find no entry and will be ignored.
            if (flush) {
                val interrupted = pendingUtterances.entries
                    .map { entry -> entry.key to entry.value }

                pendingUtterances.clear()
                speaking = false

                interrupted.forEach { (oldId, oldText) ->
                    notifySpeechStopped(oldId, oldText)
                }
            }

            pendingUtterances[utteranceId] = text.trim()

            val result = engine.speak(
                text.trim(),
                queueMode,
                Bundle(),
                utteranceId
            )

            if (result == TextToSpeech.ERROR) {

                pendingUtterances.remove(utteranceId)

                speaking = pendingUtterances.isNotEmpty()

                lastError = "Unable to start speech."

                Log.e(TAG, lastError ?: "Speech failed.")

                null

            } else {

                lastError = null

                Log.d(
                    TAG,
                    "Speech queued. Utterance ID: $utteranceId"
                )

                utteranceId
            }

        } catch (exception: Exception) {

            // If Android throws after the ID was registered, do not leave
            // a stale pending utterance behind.
            registeredUtteranceId?.let { pendingUtterances.remove(it) }

            speaking = pendingUtterances.isNotEmpty()
            Log.e(TAG, "Speech failed", exception)

            lastError = exception.message
                ?: "Unable to speak the requested text."

            null
        }
    }

    // ---------------------------------------------------------
    // SPEECH PROGRESS LISTENER
    // ---------------------------------------------------------

    private fun configureProgressListener() {

        textToSpeech?.setOnUtteranceProgressListener(

            object : UtteranceProgressListener() {

                override fun onStart(utteranceId: String?) {

                    if (shuttingDown) return

                    val id = utteranceId ?: return
                    val spokenText = pendingUtterances[id] ?: return

                    speaking = true

                    Log.d(TAG, "Speech started. Utterance ID: $id")

                    notifySpeechStarted(id, spokenText)
                }

                override fun onDone(utteranceId: String?) {

                    if (shuttingDown) return

                    val id = utteranceId ?: return
                    val spokenText = pendingUtterances.remove(id)

                    // Publish the completed/idle state before notifying the
                    // bridge. A goodbye completion callback may immediately
                    // hand the microphone back to wake-word standby.
                    speaking = pendingUtterances.isNotEmpty()

                    if (spokenText != null) {
                        Log.d(TAG, "Speech completed. Utterance ID: $id")
                        notifySpeechCompleted(id, spokenText)
                    }
                }

                @Deprecated("Deprecated by Android")
                override fun onError(utteranceId: String?) {

                    handleUtteranceError(
                        utteranceId,
                        "Speech playback failed."
                    )
                }

                override fun onError(
                    utteranceId: String?,
                    errorCode: Int
                ) {

                    handleUtteranceError(
                        utteranceId,
                        "Speech playback failed. Error code: $errorCode"
                    )
                }

                override fun onStop(
                    utteranceId: String?,
                    interrupted: Boolean
                ) {

                    if (shuttingDown) return

                    val id = utteranceId ?: return
                    val spokenText = pendingUtterances.remove(id)

                    speaking = pendingUtterances.isNotEmpty()

                    if (spokenText != null) {

                        Log.d(
                            TAG,
                            "Speech stopped. Utterance ID: $id. Interrupted: $interrupted"
                        )

                        notifySpeechStopped(id, spokenText)
                    }
                }
            }
        )
    }

    // ---------------------------------------------------------
    // HANDLE SPEECH ERRORS
    // ---------------------------------------------------------

    private fun handleUtteranceError(
        utteranceId: String?,
        message: String
    ) {

        if (shuttingDown) return

        lastError = message

        val failedUtterances = if (utteranceId != null) {
            val text = pendingUtterances.remove(utteranceId)
            if (text != null) listOf(utteranceId to text) else emptyList()
        } else {
            // Some TTS providers may omit the ID. Avoid leaving the queue
            // permanently marked as speaking; report each unresolved item
            // using its real ID rather than inventing an "UNKNOWN" ID.
            val unresolved = pendingUtterances.entries
                .map { entry -> entry.key to entry.value }
            pendingUtterances.clear()
            unresolved
        }

        speaking = pendingUtterances.isNotEmpty()

        if (failedUtterances.isEmpty()) {
            Log.e(
                TAG,
                "Speech error could not be correlated to a pending utterance. " +
                        "Provider ID: ${utteranceId ?: "<missing>"}. $message"
            )
            return
        }

        failedUtterances.forEach { (id, _) ->
            Log.e(TAG, "Speech error. Utterance ID: $id. $message")
            notifySpeechError(id, message)
        }
    }

    // ---------------------------------------------------------
    // SAFE CALLBACK DISPATCH
    // ---------------------------------------------------------

    /**
     * Every lifecycle event carries the same ID that was supplied to
     * Android TextToSpeech.speak(). Never substitute text or a generated
     * Flutter-side queue ID here.
     */
    private fun notifySpeechStarted(utteranceId: String, text: String) {
        try {
            onSpeechStarted?.invoke(utteranceId, text)
        } catch (exception: Exception) {
            Log.e(TAG, "Speech-start callback failed for $utteranceId", exception)
        }
    }

    private fun notifySpeechCompleted(utteranceId: String, text: String) {
        try {
            onSpeechCompleted?.invoke(utteranceId, text)
        } catch (exception: Exception) {
            Log.e(TAG, "Speech-complete callback failed for $utteranceId", exception)
        }
    }

    private fun notifySpeechStopped(utteranceId: String, text: String) {
        try {
            onSpeechStopped?.invoke(utteranceId, text)
        } catch (exception: Exception) {
            Log.e(TAG, "Speech-stop callback failed for $utteranceId", exception)
        }
    }

    private fun notifySpeechError(utteranceId: String, message: String) {
        try {
            onSpeechError?.invoke(utteranceId, message)
        } catch (exception: Exception) {
            Log.e(TAG, "Speech-error callback failed for $utteranceId", exception)
        }
    }

    // ---------------------------------------------------------
    // STOP / CANCEL SPEAKING
    // ---------------------------------------------------------

    @Synchronized
    fun stopSpeaking(): Boolean {

        return try {

            val engine = textToSpeech

            if (engine == null) {

                pendingUtterances.clear()
                speaking = false

                return true
            }

            val stopResult = engine.stop()

            // Android may also send onStop callbacks.
            // Clearing here ensures the engine immediately reports idle.
            val cancelledUtterances = pendingUtterances.entries
                .map { entry -> entry.key to entry.value }

            pendingUtterances.clear()

            speaking = false

            if (stopResult == TextToSpeech.ERROR) {

                lastError = "Unable to stop speech."

                false

            } else {

                cancelledUtterances.forEach { (utteranceId, text) ->
                    notifySpeechStopped(utteranceId, text)
                }

                lastError = null

                true
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Stop speech failed", exception)

            lastError = exception.message
                ?: "Unable to stop speech."

            false
        }
    }

    // ---------------------------------------------------------
    // LANGUAGE SELECTION
    // ---------------------------------------------------------

    @Synchronized
    fun setLanguage(languageTag: String): Boolean {

        if (languageTag.isBlank()) {
            lastError = "Language code cannot be empty."
            return false
        }

        if (shuttingDown) return false

        val locale = Locale.forLanguageTag(languageTag)

        if (locale.language.isBlank() || locale.language == "und") {
            lastError = "Invalid language code: $languageTag"
            return false
        }

        // Store preference before initialization.
        if (!initialized) {

            selectedLanguage = locale.toLanguageTag()

            return true
        }

        return try {

            val result = textToSpeech?.setLanguage(locale)
                ?: TextToSpeech.ERROR

            if (
                result == TextToSpeech.LANG_MISSING_DATA ||
                result == TextToSpeech.LANG_NOT_SUPPORTED
            ) {

                lastError =
                    "Selected language is not available: $languageTag"

                false

            } else {

                selectedLanguage = locale.toLanguageTag()

                selectedVoiceName = null
                selectedGender = "default"

                lastError = null

                applySpeechSettings()

                Log.d(
                    TAG,
                    "Language selected: $selectedLanguage"
                )

                true
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Language selection failed", exception)

            lastError =
                exception.message ?: "Unable to select the requested language."

            false
        }
    }

    fun getSelectedLanguage(): String {
        return selectedLanguage
    }

    // ---------------------------------------------------------
    // AVAILABLE LANGUAGES
    // ---------------------------------------------------------

    fun getAvailableLanguages(): List<Map<String, String>> {

        if (!initialized || shuttingDown) {
            return emptyList()
        }

        return try {

            textToSpeech?.availableLanguages
                ?.sortedBy { it.displayName }
                ?.map { locale ->

                    mapOf(
                        "languageTag" to locale.toLanguageTag(),
                        "languageName" to locale.displayName,
                        "languageCode" to locale.language,
                        "countryCode" to locale.country
                    )
                }
                ?: emptyList()

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to get languages", exception)

            emptyList()
        }
    }

    // ---------------------------------------------------------
    // VOICE GENDER SELECTION
    // ---------------------------------------------------------

    /**
     * Selects an installed voice using a gender preference.
     *
     * Android does not guarantee gender metadata.
     * Voice-name matching is therefore a best-effort preference.
     *
     * Returns false if no matching voice is found.
     */
    @Synchronized
    fun setVoiceGender(gender: String): Boolean {

        val normalizedGender = gender.trim().lowercase(Locale.ROOT)

        if (
            normalizedGender !in listOf(
                "male",
                "female",
                "default"
            )
        ) {

            lastError = "Unsupported voice preference."

            return false
        }

        if (shuttingDown) return false

        // Save preference before initialization.
        if (!initialized) {

            selectedGender = normalizedGender

            if (normalizedGender == "default") {
                selectedVoiceName = null
            }

            return true
        }

        if (normalizedGender == "default") {

            selectedGender = "default"
            selectedVoiceName = null

            return applyDefaultVoice()
        }

        val selectedLocale = Locale.forLanguageTag(selectedLanguage)

        val voices = textToSpeech?.voices ?: emptySet()

        val matchingVoice = voices
            .asSequence()
            .filter { voice ->

                voice.locale.language.equals(
                    selectedLocale.language,
                    ignoreCase = true
                )
            }
            .filter { voice ->

                !voice.isNetworkConnectionRequired
            }
            .filter { voice ->

                val name = voice.name.lowercase(Locale.ROOT)

                when (normalizedGender) {

                    "female" ->
                        name.contains("female") ||
                                name.contains("woman") ||
                                name.contains("feminine")

                    "male" ->
                        !name.contains("female") &&
                                !name.contains("woman") &&
                                !name.contains("feminine") &&
                                (
                                        name.contains("male") ||
                                                name.contains("man") ||
                                                name.contains("masculine")
                                        )

                    else -> false
                }
            }
            .maxByOrNull { it.quality }

        if (matchingVoice == null) {

            lastError =
                "No matching installed $normalizedGender voice was found."

            return false
        }

        return try {

            val result = textToSpeech?.setVoice(matchingVoice)
                ?: TextToSpeech.ERROR

            if (result == TextToSpeech.SUCCESS) {

                selectedGender = normalizedGender

                selectedVoiceName = matchingVoice.name

                lastError = null

                Log.d(
                    TAG,
                    "Selected voice: ${matchingVoice.name}"
                )

                true

            } else {

                lastError = "Unable to select the requested voice."

                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Voice selection failed", exception)

            lastError = exception.message
                ?: "Unable to select the requested voice."

            false
        }
    }

    // ---------------------------------------------------------
    // EXACT VOICE SELECTION
    // ---------------------------------------------------------

    @Synchronized
    fun setVoiceByName(voiceName: String): Boolean {

        if (voiceName.isBlank() || shuttingDown) {
            return false
        }

        // Save requested voice before initialization.
        if (!initialized) {

            selectedVoiceName = voiceName

            return true
        }

        return try {

            val voice = textToSpeech?.voices
                ?.firstOrNull { it.name == voiceName }

            if (voice == null) {

                lastError = "Selected voice was not found."

                return false
            }

            if (voice.isNetworkConnectionRequired) {

                lastError =
                    "This voice requires a network connection."

                return false
            }

            val result = textToSpeech?.setVoice(voice)
                ?: TextToSpeech.ERROR

            if (result == TextToSpeech.SUCCESS) {

                selectedVoiceName = voice.name

                selectedGender = "default"

                lastError = null

                Log.d(
                    TAG,
                    "Exact voice selected: ${voice.name}"
                )

                true

            } else {

                lastError = "Unable to select the requested voice."

                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Voice selection failed", exception)

            lastError = exception.message
                ?: "Unable to select the requested voice."

            false
        }
    }

    // ---------------------------------------------------------
    // AVAILABLE VOICES
    // ---------------------------------------------------------

    fun getAvailableVoices(): List<Map<String, Any>> {

        if (!initialized || shuttingDown) {
            return emptyList()
        }

        return try {

            textToSpeech?.voices
                ?.sortedWith(
                    compareBy(
                        { it.locale.displayName },
                        { it.name }
                    )
                )
                ?.map { voice ->

                    mapOf(
                        "name" to voice.name,

                        "languageTag" to
                                voice.locale.toLanguageTag(),

                        "languageName" to
                                voice.locale.displayName,

                        "languageCode" to
                                voice.locale.language,

                        "countryCode" to
                                voice.locale.country,

                        "isNetworkRequired" to
                                voice.isNetworkConnectionRequired,

                        "quality" to
                                voice.quality,

                        "latency" to
                                voice.latency,

                        "isSelected" to
                                (voice.name == selectedVoiceName)
                    )
                }
                ?: emptyList()

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to retrieve voices", exception)

            emptyList()
        }
    }

    // ---------------------------------------------------------
    // DEFAULT VOICE
    // ---------------------------------------------------------

    private fun applyDefaultVoice(): Boolean {

        return try {

            val locale = Locale.forLanguageTag(selectedLanguage)

            val result = textToSpeech?.setLanguage(locale)
                ?: TextToSpeech.ERROR

            val success =
                result != TextToSpeech.ERROR &&
                        result != TextToSpeech.LANG_MISSING_DATA &&
                        result != TextToSpeech.LANG_NOT_SUPPORTED

            if (success) {
                lastError = null
            } else {
                lastError = "Default voice is unavailable."
            }

            success

        } catch (exception: Exception) {

            Log.e(TAG, "Default voice selection failed", exception)

            lastError = exception.message
                ?: "Unable to apply default voice."

            false
        }
    }

    // ---------------------------------------------------------
    // SPEECH RATE
    // ---------------------------------------------------------

    @Synchronized
    fun setSpeechRate(rate: Float): Boolean {

        if (
            !rate.isFinite() ||
            rate !in MIN_SPEECH_RATE..MAX_SPEECH_RATE
        ) {

            lastError =
                "Speech rate must be between 0.5 and 2.0."

            return false
        }

        if (shuttingDown) return false

        // Save setting before initialization.
        speechRate = rate

        if (!initialized) {
            return true
        }

        return try {

            val result = textToSpeech?.setSpeechRate(rate)
                ?: TextToSpeech.ERROR

            if (result == TextToSpeech.SUCCESS) {

                lastError = null

                true

            } else {

                lastError = "Unable to update speech rate."

                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Speech rate update failed", exception)

            lastError = exception.message
                ?: "Unable to update speech rate."

            false
        }
    }

    fun getSpeechRate(): Float {
        return speechRate
    }

    // ---------------------------------------------------------
    // SPEECH PITCH
    // ---------------------------------------------------------

    @Synchronized
    fun setSpeechPitch(pitch: Float): Boolean {

        if (
            !pitch.isFinite() ||
            pitch !in MIN_SPEECH_PITCH..MAX_SPEECH_PITCH
        ) {

            lastError =
                "Speech pitch must be between 0.5 and 2.0."

            return false
        }

        if (shuttingDown) return false

        // Save setting before initialization.
        speechPitch = pitch

        if (!initialized) {
            return true
        }

        return try {

            val result = textToSpeech?.setPitch(pitch)
                ?: TextToSpeech.ERROR

            if (result == TextToSpeech.SUCCESS) {

                lastError = null

                true

            } else {

                lastError = "Unable to update speech pitch."

                false
            }

        } catch (exception: Exception) {

            Log.e(TAG, "Speech pitch update failed", exception)

            lastError = exception.message
                ?: "Unable to update speech pitch."

            false
        }
    }

    fun getSpeechPitch(): Float {
        return speechPitch
    }

    // ---------------------------------------------------------
    // APPLY SPEECH SETTINGS
    // ---------------------------------------------------------

    private fun applySpeechSettings() {

        try {

            textToSpeech?.setSpeechRate(speechRate)

            textToSpeech?.setPitch(speechPitch)

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to apply speech settings", exception)
        }
    }

    // ---------------------------------------------------------
    // STATUS
    // ---------------------------------------------------------

    fun isInitialized(): Boolean {
        return initialized
    }

    fun isInitializing(): Boolean {
        return initializing
    }

    fun isSpeaking(): Boolean {
        return speaking || pendingUtterances.isNotEmpty()
    }

    fun getLastError(): String? {
        return lastError
    }

    fun getStatus(): Map<String, Any?> {

        return mapOf(

            "isInitialized" to initialized,

            "isInitializing" to initializing,

            "isSpeaking" to isSpeaking(),

            "initializationStatus" to initializationStatus,

            "language" to selectedLanguage,

            "voiceGender" to selectedGender,

            "voiceName" to selectedVoiceName,

            "speechRate" to speechRate,

            "speechPitch" to speechPitch,

            "availableLanguages" to
                    getAvailableLanguages().size,

            "availableVoices" to
                    getAvailableVoices().size,

            "pendingUtterances" to
                    pendingUtterances.size,

            "pendingUtteranceIds" to
                    pendingUtterances.keys().toList(),

            "lastError" to lastError
        )
    }

    // ---------------------------------------------------------
    // CLEANUP / SHUTDOWN
    // ---------------------------------------------------------

    @Synchronized
    fun shutdown() {

        if (shuttingDown) return

        shuttingDown = true

        try {

            pendingUtterances.clear()

            speaking = false

            textToSpeech?.let { engine ->

                engine.stop()

                engine.shutdown()
            }

            Log.d(TAG, "TTS engine shut down.")

        } catch (exception: Exception) {

            Log.e(TAG, "TTS shutdown failed", exception)

        } finally {

            textToSpeech = null

            initialized = false

            initializing = false

            initializationStatus = TextToSpeech.ERROR

            onInitialized = null

            onSpeechStarted = null

            onSpeechCompleted = null

            onSpeechError = null

            onSpeechStopped = null
        }
    }
}
