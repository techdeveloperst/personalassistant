
package com.example.personalassistant.kutty.voice

import android.util.Log
import kotlin.math.sqrt

/**
 * Compares a current WeSpeaker ECAPA embedding with the enrolled
 * speaker reference profile.
 *
 * This class performs local cosine-similarity verification only.
 * It does not record audio or extract embeddings.
 *
 * Expected embedding:
 * - Model: WeSpeaker ECAPA-TDNN512-LM
 * - Dimension: 192
 *
 * Important:
 * - The threshold is provisional and must be calibrated.
 * - Cosine similarity is not liveness detection.
 * - Replay and synthetic-voice attacks are not prevented by
 *   cosine similarity alone.
 */
class SpeakerVerificationEngine(
    defaultThreshold: Float = DEFAULT_THRESHOLD
) {

    companion object {
        private const val TAG = "SpeakerVerificationEngine"

        const val EXPECTED_EMBEDDING_DIMENSION = 192

        /**
         * Provisional starting value only.
         * Must be calibrated using genuine and impostor recordings.
         */
        const val DEFAULT_THRESHOLD = 0.75f

        private const val MIN_THRESHOLD = 0.0f
        private const val MAX_THRESHOLD = 1.0f
        private const val EPSILON = 1e-10
    }

    enum class RejectionReason {
        NONE,
        NO_ENROLLED_PROFILE,
        INVALID_EMBEDDING,
        DIMENSION_MISMATCH,
        SIMILARITY_CALCULATION_FAILED,
        BELOW_THRESHOLD
    }

    data class VerificationResult(
        val accepted: Boolean,
        val similarity: Float?,
        val threshold: Float,
        val reason: RejectionReason
    )

    /**
     * The enrolled 192-dimensional ECAPA reference embedding.
     *
     * Access is synchronized to prevent concurrent replacement
     * while verification is running.
     */
    @Volatile
    private var enrolledEmbedding: FloatArray? = null

    @Volatile
    private var verificationThreshold: Float = defaultThreshold

    init {
        require(isThresholdValid(defaultThreshold)) {
            "Verification threshold must be a finite value between 0.0 and 1.0."
        }
    }

    /**
     * Enrolls an already extracted ECAPA embedding.
     *
     * A defensive copy is stored so callers cannot modify the
     * enrolled profile after registration.
     *
     * Existing profile is retained when the supplied embedding
     * is invalid.
     */
    @Synchronized
    fun enrollSpeaker(embedding: FloatArray): Boolean {

        val replacement = embedding.copyOf()

        if (!isValidEmbedding(replacement)) {
            replacement.fill(0f)

            Log.w(
                TAG,
                "Cannot enroll invalid ECAPA embedding. " +
                        "Expected $EXPECTED_EMBEDDING_DIMENSION finite values."
            )

            return false
        }

        val previous = enrolledEmbedding

        enrolledEmbedding = replacement

        previous?.fill(0f)

        Log.i(
            TAG,
            "ECAPA speaker enrolled successfully. " +
                    "Dimensions=${replacement.size}"
        )

        return true
    }

    /**
     * Backwards-compatible Boolean verification API.
     */
    @Synchronized
    fun verifySpeaker(currentEmbedding: FloatArray): Boolean {
        return verifySpeakerWithResult(currentEmbedding).accepted
    }

    /**
     * Compares a new ECAPA embedding against the enrolled profile.
     *
     * Returns an explicit rejection reason when verification fails.
     */
    @Synchronized
    fun verifySpeakerWithResult(
        currentEmbedding: FloatArray
    ): VerificationResult {

        val threshold = verificationThreshold

        val profile = enrolledEmbedding?.copyOf()
            ?: return reject(
                threshold,
                RejectionReason.NO_ENROLLED_PROFILE
            )

        val currentSnapshot = currentEmbedding.copyOf()

        try {

            // Check dimensions before general validity so the caller
            // receives the specific DIMENSION_MISMATCH reason.
            if (currentSnapshot.size != profile.size) {

                Log.w(
                    TAG,
                    "Embedding dimensions do not match. " +
                            "Current=${currentSnapshot.size}, " +
                            "enrolled=${profile.size}"
                )

                return reject(
                    threshold,
                    RejectionReason.DIMENSION_MISMATCH
                )
            }

            if (!isValidEmbedding(currentSnapshot)) {

                Log.w(
                    TAG,
                    "Current ECAPA embedding is invalid."
                )

                return reject(
                    threshold,
                    RejectionReason.INVALID_EMBEDDING
                )
            }

            val similarity = calculateCosineSimilarity(
                currentSnapshot,
                profile
            ) ?: return reject(
                threshold,
                RejectionReason.SIMILARITY_CALCULATION_FAILED
            )

            val accepted = similarity >= threshold

            val reason = if (accepted) {
                RejectionReason.NONE
            } else {
                RejectionReason.BELOW_THRESHOLD
            }

            Log.i(
                TAG,
                "ECAPA verification result: " +
                        "similarity=$similarity, " +
                        "threshold=$threshold, " +
                        "accepted=$accepted, " +
                        "reason=$reason"
            )

            return VerificationResult(
                accepted = accepted,
                similarity = similarity,
                threshold = threshold,
                reason = reason
            )

        } finally {

            profile.fill(0f)
            currentSnapshot.fill(0f)
        }
    }

    /**
     * Calculates cosine similarity between two embeddings.
     *
     * Formula:
     *
     * similarity(A, B) =
     *     (A dot B) / (||A|| * ||B||)
     *
     * Returns a value between -1 and +1.
     *
     * Returns null for invalid or incompatible embeddings.
     */
    fun calculateCosineSimilarity(
        first: FloatArray,
        second: FloatArray
    ): Float? {

        if (
            first.size != EXPECTED_EMBEDDING_DIMENSION ||
            second.size != EXPECTED_EMBEDDING_DIMENSION
        ) {
            return null
        }

        if (
            !isValidEmbedding(first) ||
            !isValidEmbedding(second)
        ) {
            return null
        }

        var dotProduct = 0.0
        var firstMagnitudeSquared = 0.0
        var secondMagnitudeSquared = 0.0

        for (index in first.indices) {

            val a = first[index].toDouble()
            val b = second[index].toDouble()

            dotProduct += a * b

            firstMagnitudeSquared += a * a

            secondMagnitudeSquared += b * b
        }

        if (
            !dotProduct.isFinite() ||
            !firstMagnitudeSquared.isFinite() ||
            !secondMagnitudeSquared.isFinite() ||
            firstMagnitudeSquared <= EPSILON ||
            secondMagnitudeSquared <= EPSILON
        ) {
            return null
        }

        val denominator =
            sqrt(firstMagnitudeSquared) *
                    sqrt(secondMagnitudeSquared)

        if (
            !denominator.isFinite() ||
            denominator <= EPSILON
        ) {
            return null
        }

        val similarity = dotProduct / denominator

        if (!similarity.isFinite()) {
            return null
        }

        return similarity.coerceIn(-1.0, 1.0).toFloat()
    }

    /**
     * Updates the verification threshold.
     *
     * The method validates only the numerical range.
     * It does not guarantee that the selected threshold
     * is suitable for real-world speaker verification.
     */
    @Synchronized
    fun setThreshold(threshold: Float): Boolean {

        if (!isThresholdValid(threshold)) {

            Log.w(
                TAG,
                "Rejected invalid verification threshold: $threshold"
            )

            return false
        }

        verificationThreshold = threshold

        Log.i(
            TAG,
            "ECAPA verification threshold updated: $threshold"
        )

        return true
    }

    fun getThreshold(): Float {
        return verificationThreshold
    }

    /**
     * Returns true if an ECAPA reference embedding is enrolled.
     */
    @Synchronized
    fun hasEnrolledSpeaker(): Boolean {

        val profile = enrolledEmbedding ?: return false

        return isValidEmbedding(profile)
    }

    /**
     * Returns a defensive copy of the enrolled ECAPA embedding.
     */
    @Synchronized
    fun getEnrolledEmbedding(): FloatArray? {

        return enrolledEmbedding?.copyOf()
    }

    /**
     * Removes the enrolled speaker profile from memory.
     *
     * Does not delete the encrypted profile on disk.
     */
    @Synchronized
    fun clearEnrolledSpeaker() {

        enrolledEmbedding?.fill(0f)

        enrolledEmbedding = null

        Log.i(
            TAG,
            "Enrolled ECAPA speaker profile cleared from memory."
        )
    }

    /**
     * Creates a failed verification result.
     */
    private fun reject(
        threshold: Float,
        reason: RejectionReason
    ): VerificationResult {

        Log.d(
            TAG,
            "ECAPA speaker verification rejected: reason=$reason"
        )

        return VerificationResult(
            accepted = false,
            similarity = null,
            threshold = threshold,
            reason = reason
        )
    }

    /**
     * Validates threshold range.
     */
    private fun isThresholdValid(
        threshold: Float
    ): Boolean {

        return threshold.isFinite() &&
                threshold in MIN_THRESHOLD..MAX_THRESHOLD
    }

    /**
     * Validates a 192-dimensional ECAPA embedding.
     */
    private fun isValidEmbedding(
        embedding: FloatArray
    ): Boolean {

        if (embedding.size != EXPECTED_EMBEDDING_DIMENSION) {
            return false
        }

        var magnitudeSquared = 0.0

        for (value in embedding) {

            if (!value.isFinite()) {
                return false
            }

            val number = value.toDouble()

            magnitudeSquared += number * number
        }

        return magnitudeSquared.isFinite() &&
                magnitudeSquared > EPSILON
    }
}
