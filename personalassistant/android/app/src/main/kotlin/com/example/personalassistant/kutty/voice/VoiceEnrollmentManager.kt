
package com.example.personalassistant.kutty.voice

import android.util.Log
import kotlin.math.sqrt

/**
 * Manages multi-recording speaker enrollment for Kutty.
 *
 * ECAPA enrollment process:
 * 1. Collect 3 to 5 separate voice recordings.
 * 2. Extract a WeSpeaker ECAPA embedding from each recording.
 * 3. Require exactly 192 dimensions for every embedding.
 * 4. Average the embeddings.
 * 5. L2-normalize the averaged embedding.
 * 6. Register the reference embedding in SpeakerVerificationEngine.
 * 7. Save the reference embedding using encrypted SpeakerProfileStorage.
 *
 * Raw PCM recordings are not retained.
 */
class VoiceEnrollmentManager(
    private val speakerEmbeddingEngine: SpeakerEmbeddingEngine,
    private val speakerVerificationEngine: SpeakerVerificationEngine,
    private val speakerProfileStorage: SpeakerProfileStorage,
    private val minimumRecordings: Int = 3,
    private val maximumRecordings: Int = 5
) {

    companion object {
        private const val TAG = "VoiceEnrollmentManager"

        private const val SAMPLE_RATE = 16000
        private const val BYTES_PER_SAMPLE = 2
        private const val MIN_AUDIO_SECONDS = 1

        private const val EXPECTED_EMBEDDING_DIMENSION = 192
        private const val EPSILON = 1e-10

        private const val MIN_ALLOWED_RECORDINGS = 3
        private const val MAX_ALLOWED_RECORDINGS = 5
    }

    private val enrollmentEmbeddings = mutableListOf<FloatArray>()

    @Volatile
    private var enrollmentCompleted = false

    @Volatile
    private var enrollmentSessionActive = false

    @Volatile
    private var profileRestored = false

    @Volatile
    private var lastError: String? = null

    init {
        require(
            minimumRecordings in
                    MIN_ALLOWED_RECORDINGS..MAX_ALLOWED_RECORDINGS
        ) {
            "Minimum recordings must be between 3 and 5."
        }

        require(
            maximumRecordings in
                    minimumRecordings..MAX_ALLOWED_RECORDINGS
        ) {
            "Maximum recordings must be at least the minimum and cannot exceed 5."
        }
    }

    /**
     * Starts a new enrollment session.
     *
     * An existing compatible saved profile is preserved until
     * the new enrollment is successfully saved.
     */
    @Synchronized
    fun startEnrollment(): Boolean {

        if (!speakerEmbeddingEngine.isInitialized()) {
            lastError = "Speaker embedding engine is not initialized."
            return false
        }

        if (
            speakerEmbeddingEngine.getEmbeddingDimension() !=
            EXPECTED_EMBEDDING_DIMENSION
        ) {
            lastError =
                "The active speaker model does not return " +
                        "$EXPECTED_EMBEDDING_DIMENSION-dimensional ECAPA embeddings."
            return false
        }

        clearPendingRecordings()

        enrollmentSessionActive = true
        enrollmentCompleted = false

        profileRestored =
            profileRestored &&
                    speakerVerificationEngine.hasEnrolledSpeaker()

        lastError = null

        Log.i(
            TAG,
            "New ECAPA voice enrollment session started."
        )

        return true
    }

    /**
     * Adds one recording to the enrollment session.
     *
     * Audio:
     * - 16 kHz
     * - Mono
     * - Signed PCM16
     * - Little-endian
     * - Minimum one second
     *
     * Each accepted recording produces one 192-dimensional embedding.
     */
    @Synchronized
    fun addRecording(pcmAudio: ByteArray): Boolean {

        if (!enrollmentSessionActive) {
            lastError =
                "Start a voice enrollment session before recording."
            return false
        }

        if (!speakerEmbeddingEngine.isInitialized()) {
            lastError = "Speaker embedding engine is not initialized."
            return false
        }

        if (
            speakerEmbeddingEngine.getEmbeddingDimension() !=
            EXPECTED_EMBEDDING_DIMENSION
        ) {
            lastError =
                "ECAPA model must return exactly " +
                        "$EXPECTED_EMBEDDING_DIMENSION dimensions."
            return false
        }

        if (enrollmentEmbeddings.size >= maximumRecordings) {
            lastError =
                "Maximum recording count has been reached."
            return false
        }

        if (
            pcmAudio.isEmpty() ||
            pcmAudio.size % BYTES_PER_SAMPLE != 0
        ) {
            lastError = "Invalid PCM recording."
            return false
        }

        val minimumBytes =
            SAMPLE_RATE *
                    BYTES_PER_SAMPLE *
                    MIN_AUDIO_SECONDS

        if (pcmAudio.size < minimumBytes) {
            lastError =
                "Recording must contain at least one second of audio."
            return false
        }

        val embedding = speakerEmbeddingEngine.extractEmbedding(
            pcmAudio = pcmAudio,
            sampleRate = SAMPLE_RATE
        )

        if (embedding == null) {
            lastError = speakerEmbeddingEngine.lastError
                ?: "Unable to extract ECAPA speaker embedding."

            Log.e(
                TAG,
                lastError ?: "Embedding extraction failed."
            )

            return false
        }

        try {

            if (embedding.size != EXPECTED_EMBEDDING_DIMENSION) {
                lastError =
                    "Invalid ECAPA embedding dimension. " +
                            "Expected $EXPECTED_EMBEDDING_DIMENSION, " +
                            "received ${embedding.size}."

                Log.e(TAG, lastError ?: "Invalid embedding dimension.")

                return false
            }

            if (embedding.any { !it.isFinite() }) {
                lastError =
                    "Recording produced invalid speaker embedding values."
                return false
            }

            if (
                enrollmentEmbeddings.isNotEmpty() &&
                embedding.size != enrollmentEmbeddings.first().size
            ) {
                lastError =
                    "Speaker embedding dimensions do not match."
                return false
            }

            var magnitudeSquared = 0.0

            for (value in embedding) {
                magnitudeSquared +=
                    value.toDouble() * value.toDouble()
            }

            if (
                !magnitudeSquared.isFinite() ||
                magnitudeSquared <= EPSILON
            ) {
                lastError =
                    "Recording produced an invalid or zero-magnitude embedding."
                return false
            }

            // Store a copy; the temporary extracted embedding is cleared below.
            enrollmentEmbeddings.add(embedding.copyOf())

            lastError = null

            Log.i(
                TAG,
                "ECAPA recording accepted: " +
                        "${enrollmentEmbeddings.size}/$maximumRecordings, " +
                        "dimensions=${embedding.size}"
            )

            return true

        } finally {
            embedding.fill(0f)
        }
    }

    /**
     * Completes enrollment after the minimum number of recordings.
     *
     * The new reference embedding is created by averaging all accepted
     * embeddings and applying L2 normalization.
     *
     * The previous in-memory profile is restored if registration or
     * persistence fails.
     */
    @Synchronized
    fun completeEnrollment(): Boolean {

        if (!enrollmentSessionActive) {
            lastError =
                "Start a voice enrollment session before completing it."
            return false
        }

        if (enrollmentEmbeddings.size < minimumRecordings) {
            lastError =
                "At least $minimumRecordings recordings are required. " +
                        "Current count: ${enrollmentEmbeddings.size}."

            return false
        }

        if (enrollmentEmbeddings.size > maximumRecordings) {
            lastError =
                "No more than $maximumRecordings recordings are allowed."
            return false
        }

        var combinedEmbedding: FloatArray? = null
        var previousEmbedding: FloatArray? = null
        var previousSavedEmbedding: FloatArray? = null

        var profileChanged = false
        var newProfileSaved = false

        try {

            if (!speakerEmbeddingEngine.isInitialized()) {
                throw IllegalStateException(
                    "Speaker embedding engine is not initialized."
                )
            }

            combinedEmbedding = createAverageEmbedding()
                ?: throw IllegalStateException(
                    "Unable to create the combined ECAPA speaker profile."
                )

            require(
                combinedEmbedding.size == EXPECTED_EMBEDDING_DIMENSION
            ) {
                "Combined ECAPA profile must contain " +
                        "$EXPECTED_EMBEDDING_DIMENSION dimensions."
            }

            // Preserve the old in-memory reference.
            previousEmbedding =
                speakerVerificationEngine.getEnrolledEmbedding()

            // Storage returns only a valid current-model ECAPA profile.
            // An old-model profile is rejected by SpeakerProfileStorage.
            previousSavedEmbedding =
                speakerProfileStorage.loadProfile()

            // Register the new reference embedding.
            val enrolled = speakerVerificationEngine.enrollSpeaker(
                combinedEmbedding
            )

            if (!enrolled) {
                throw IllegalStateException(
                    "Unable to register the ECAPA speaker profile."
                )
            }

            profileChanged = true

            // Persist the same combined reference embedding.
            val saved = speakerProfileStorage.saveProfile(
                combinedEmbedding
            )

            if (!saved) {
                // SpeakerProfileStorage performs its own file rollback
                // when saving fails. Do not clear the old profile here.
                throw IllegalStateException(
                    "Unable to save the encrypted ECAPA speaker profile."
                )
            }

            newProfileSaved = true

            enrollmentCompleted = true
            enrollmentSessionActive = false

            profileRestored =
                speakerVerificationEngine.hasEnrolledSpeaker()

            lastError = null

            Log.i(
                TAG,
                "ECAPA voice enrollment completed using " +
                        "${enrollmentEmbeddings.size} recordings."
            )

            Log.i(
                TAG,
                "192-dimensional encrypted ECAPA reference profile saved."
            )

            clearPendingRecordings()

            return true

        } catch (error: LinkageError) {

            lastError = "Native speaker engine failure during enrollment: " +
                    (error.message ?: error.javaClass.simpleName)

            Log.e(TAG, lastError ?: "Native enrollment failure.", error)

            // Keep the session available for an explicit retry, but never
            // report enrollment success after a native inference failure.

            // If a new profile was already saved and a later operation
            // failed, restore the previous compatible encrypted profile.
            //
            // If saveProfile itself failed, it is responsible for its
            // own rollback. Do not overwrite or delete its backup.
            if (newProfileSaved) {
                try {

                    if (previousSavedEmbedding != null) {

                        if (
                            !speakerProfileStorage.saveProfile(
                                previousSavedEmbedding
                            )
                        ) {
                            Log.e(
                                TAG,
                                "Failed to restore previous encrypted ECAPA profile."
                            )
                        }

                    } else {

                        if (!speakerProfileStorage.clearProfile()) {
                            Log.e(
                                TAG,
                                "Could not clear failed new ECAPA profile."
                            )
                        }
                    }

                } catch (rollbackException: Exception) {

                    Log.e(
                        TAG,
                        "Error rolling back encrypted ECAPA profile.",
                        rollbackException
                    )
                }
            }

            // Restore the previous in-memory reference.
            if (profileChanged) {

                restorePreviousInMemoryProfile(
                    previousEmbedding
                )

                profileRestored =
                    previousEmbedding != null &&
                            previousEmbedding.size ==
                            EXPECTED_EMBEDDING_DIMENSION &&
                            speakerVerificationEngine.hasEnrolledSpeaker()
            }

            enrollmentCompleted =
                speakerProfileStorage.hasProfile()

            // Keep the current enrollment session active so that
            // the user can retry or cancel.
            return false

        } finally {

            combinedEmbedding?.fill(0f)
            previousEmbedding?.fill(0f)
            previousSavedEmbedding?.fill(0f)
        }
    }

    /**
     * Restores the previous in-memory speaker profile.
     *
     * Only a 192-dimensional reference is accepted.
     */
    private fun restorePreviousInMemoryProfile(
        previousEmbedding: FloatArray?
    ) {

        try {

            if (
                previousEmbedding != null &&
                previousEmbedding.size ==
                EXPECTED_EMBEDDING_DIMENSION &&
                previousEmbedding.all { it.isFinite() }
            ) {

                val restored =
                    speakerVerificationEngine.enrollSpeaker(
                        previousEmbedding
                    )

                if (!restored) {
                    Log.e(
                        TAG,
                        "Failed to restore previous ECAPA profile."
                    )
                }

            } else {

                speakerVerificationEngine.clearEnrolledSpeaker()
            }

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Error restoring previous speaker profile.",
                exception
            )
        }
    }

    /**
     * Averages the collected 192-dimensional embeddings
     * and L2-normalizes the resulting reference profile.
     */
    private fun createAverageEmbedding(): FloatArray? {

        if (enrollmentEmbeddings.size < minimumRecordings) {
            return null
        }

        if (enrollmentEmbeddings.size > maximumRecordings) {
            return null
        }

        if (
            enrollmentEmbeddings.any {
                it.size != EXPECTED_EMBEDDING_DIMENSION
            }
        ) {
            Log.e(
                TAG,
                "One or more enrollment embeddings have invalid dimensions."
            )
            return null
        }

        val dimensions = EXPECTED_EMBEDDING_DIMENSION
        val average = DoubleArray(dimensions)

        try {

            // Sum all enrollment embeddings.
            for (embedding in enrollmentEmbeddings) {

                for (index in embedding.indices) {
                    average[index] += embedding[index].toDouble()
                }
            }

            // Calculate the arithmetic mean.
            val count = enrollmentEmbeddings.size.toDouble()

            for (index in average.indices) {
                average[index] /= count
            }

            // Calculate L2 magnitude.
            var magnitudeSquared = 0.0

            for (value in average) {
                magnitudeSquared += value * value
            }

            val magnitude = sqrt(magnitudeSquared)

            if (
                !magnitude.isFinite() ||
                magnitude <= EPSILON
            ) {
                Log.e(
                    TAG,
                    "Combined ECAPA embedding has invalid magnitude."
                )
                return null
            }

            // L2 normalization.
            val result = FloatArray(dimensions) { index ->
                (average[index] / magnitude).toFloat()
            }

            if (
                result.size != EXPECTED_EMBEDDING_DIMENSION ||
                result.any { !it.isFinite() }
            ) {
                result.fill(0f)
                return null
            }

            return result

        } finally {
            average.fill(0.0)
        }
    }

    /**
     * Restores the encrypted ECAPA profile into the shared
     * SpeakerVerificationEngine.
     */
    @Synchronized
    fun restoreSavedProfile(): Boolean {

        if (!speakerEmbeddingEngine.isInitialized()) {
            profileRestored = false
            lastError =
                "Speaker embedding engine is not initialized."
            return false
        }

        if (
            speakerEmbeddingEngine.getEmbeddingDimension() !=
            EXPECTED_EMBEDDING_DIMENSION
        ) {
            profileRestored = false
            lastError =
                "Active speaker model is not the expected ECAPA model."
            return false
        }

        val embedding = speakerProfileStorage.loadProfile()

        if (embedding == null) {

            profileRestored = false
            enrollmentCompleted = false
            enrollmentSessionActive = false

            lastError =
                "No valid saved ECAPA speaker profile exists. " +
                        "Please complete voice enrollment again."

            return false
        }

        try {

            if (embedding.size != EXPECTED_EMBEDDING_DIMENSION) {

                profileRestored = false
                enrollmentCompleted = false

                lastError =
                    "Saved ECAPA profile has an invalid dimension."

                return false
            }

            if (embedding.any { !it.isFinite() }) {

                profileRestored = false
                enrollmentCompleted = false

                lastError =
                    "Saved ECAPA profile contains invalid values."

                return false
            }

            val restored =
                speakerVerificationEngine.enrollSpeaker(embedding)

            if (!restored) {

                profileRestored = false
                enrollmentCompleted = false

                lastError =
                    "Unable to register the saved ECAPA profile."

                return false
            }

            profileRestored = true
            enrollmentCompleted = true
            enrollmentSessionActive = false

            lastError = null

            Log.i(
                TAG,
                "Saved 192-dimensional ECAPA profile restored."
            )

            return true

        } catch (error: LinkageError) {

            profileRestored = false
            enrollmentCompleted = false

            lastError = "Native speaker engine failure while restoring profile: " +
                    (error.message ?: error.javaClass.simpleName)

            Log.e(TAG, lastError ?: "Native profile restoration failure.", error)

            return false

        } catch (exception: Exception) {

            profileRestored = false
            enrollmentCompleted = false

            lastError = exception.message
                ?: "Unexpected error restoring ECAPA profile."

            Log.e(
                TAG,
                lastError ?: "Profile restoration failed.",
                exception
            )

            return false

        } finally {
            embedding.fill(0f)
        }
    }

    /**
     * Checks whether a valid encrypted ECAPA profile exists.
     */
    @Synchronized
    fun hasSavedProfile(): Boolean {
        return speakerProfileStorage.hasProfile()
    }

    /**
     * True when the saved ECAPA embedding is registered
     * in the shared verification engine.
     */
    @Synchronized
    fun isProfileRestored(): Boolean {

        return profileRestored &&
                speakerVerificationEngine.hasEnrolledSpeaker()
    }

    /**
     * Cancels pending enrollment recordings.
     *
     * Does not delete the existing saved profile.
     */
    @Synchronized
    fun cancelEnrollment() {

        clearPendingRecordings()

        enrollmentSessionActive = false

        enrollmentCompleted =
            speakerProfileStorage.hasProfile()

        profileRestored =
            profileRestored &&
                    speakerVerificationEngine.hasEnrolledSpeaker()

        lastError = null

        Log.i(
            TAG,
            "Voice enrollment cancelled; saved profile preserved."
        )
    }

    /**
     * Clears temporary enrollment embeddings from memory.
     */
    @Synchronized
    private fun clearPendingRecordings() {

        enrollmentEmbeddings.forEach { embedding ->
            embedding.fill(0f)
        }

        enrollmentEmbeddings.clear()
    }

    @Synchronized
    fun getRecordingCount(): Int {
        return enrollmentEmbeddings.size
    }

    fun getMinimumRecordingCount(): Int {
        return minimumRecordings
    }

    fun getMaximumRecordingCount(): Int {
        return maximumRecordings
    }

    @Synchronized
    fun isReadyForEnrollment(): Boolean {
        return enrollmentEmbeddings.size >= minimumRecordings
    }

    @Synchronized
    fun isEnrollmentCompleted(): Boolean {

        return !enrollmentSessionActive &&
                (
                        enrollmentCompleted ||
                                speakerProfileStorage.hasProfile()
                        )
    }

    /**
     * Returns the current enrollment status.
     */
    @Synchronized
    fun getStatus(): Map<String, Any?> {

        val saved = speakerProfileStorage.hasProfile()

        val enrolledInMemory =
            speakerVerificationEngine.hasEnrolledSpeaker()

        val restored =
            profileRestored && enrolledInMemory

        return mapOf(
            "recordingCount" to enrollmentEmbeddings.size,
            "enrollmentSessionActive" to enrollmentSessionActive,
            "minimumRecordings" to minimumRecordings,
            "maximumRecordings" to maximumRecordings,
            "expectedEmbeddingDimension" to
                    EXPECTED_EMBEDDING_DIMENSION,
            "readyForEnrollment" to
                    (enrollmentEmbeddings.size >= minimumRecordings),
            "enrollmentCompleted" to
                    (
                            !enrollmentSessionActive &&
                                    (enrollmentCompleted || saved)
                            ),
            "speakerProfileSaved" to saved,
            "hasSavedProfile" to saved,
            "speakerEnrolled" to enrolledInMemory,
            "profileRestored" to restored,
            "lastError" to lastError
        )
    }

    @Synchronized
    fun getLastError(): String? {
        return lastError
    }

    /**
     * Releases temporary enrollment data.
     *
     * Does not delete the saved ECAPA profile or Keystore key.
     */
    @Synchronized
    fun release() {

        clearPendingRecordings()

        enrollmentSessionActive = false

        val savedProfilePreserved = speakerProfileStorage.hasProfile()

        enrollmentCompleted =
            enrollmentCompleted || savedProfilePreserved

        profileRestored =
            profileRestored &&
                    speakerVerificationEngine.hasEnrolledSpeaker()

        lastError = null

        Log.i(
            TAG,
            "Voice enrollment manager released. " +
                    "Saved ECAPA profile preserved=$savedProfilePreserved"
        )
    }
}
