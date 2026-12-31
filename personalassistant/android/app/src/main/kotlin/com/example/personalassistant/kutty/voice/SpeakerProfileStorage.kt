
package com.example.personalassistant.kutty.voice

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Secure local storage for the enrolled WeSpeaker ECAPA speaker embedding.
 *
 * Encryption:
 * - AES-256-GCM
 * - Android Keystore protected key
 *
 * Profile format:
 * - Version 2
 * - Exactly 192 embedding dimensions
 * - Model identifier stored in the file header
 *
 * Old model profiles are rejected.
 */
class SpeakerProfileStorage(context: Context) {

    companion object {
        private const val TAG = "SpeakerProfileStorage"

        private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val KEY_ALIAS =
            "kutty_speaker_profile_encryption_key"

        private const val TRANSFORMATION = "AES/GCM/NoPadding"

        private const val GCM_TAG_LENGTH_BITS = 128
        private const val GCM_TAG_LENGTH_BYTES = 16

        private const val FILE_NAME = "kutty_speaker_profile.enc"
        private const val FILE_MAGIC = 0x4B555454 // KUTT

        // Version 1 belonged to the previous speaker-model format.
        // Version 2 is reserved for WeSpeaker ECAPA.
        private const val FILE_VERSION = 2

        private const val MODEL_ID =
            "wespeaker-ecapa-tdnn512-lm-d71b85d9b48058ef68004f04f1b78acebefb9dfcf542e19b976a12a5ad1f10b0"

        private const val EXPECTED_EMBEDDING_SIZE = 192

        private const val NONCE_LENGTH = 12

        // magic + version + dimension + model ID length
        private const val FIXED_HEADER_LENGTH = 4 + 4 + 4 + 4

        private const val MIN_MODEL_ID_LENGTH = 1
        private const val MAX_MODEL_ID_LENGTH = 256
    }

    private val appContext = context.applicationContext

    private val profileFile: File
        get() = File(appContext.filesDir, FILE_NAME)

    private val temporaryFile: File
        get() = File(appContext.filesDir, "$FILE_NAME.tmp")

    private val backupFile: File
        get() = File(appContext.filesDir, "$FILE_NAME.bak")

    private val modelIdBytes: ByteArray
        get() = MODEL_ID.toByteArray(Charsets.UTF_8)

    /**
     * Saves exactly one 192-dimensional ECAPA embedding.
     *
     * Existing profile is retained as a backup until the new profile
     * has been successfully decrypted and verified.
     */
    @Synchronized
    fun saveProfile(embedding: FloatArray): Boolean {

        if (!isValidEmbedding(embedding)) {
            Log.w(
                TAG,
                "Invalid ECAPA embedding. Expected exactly " +
                        "$EXPECTED_EMBEDDING_SIZE finite values."
            )
            return false
        }

        var plainBytes: ByteArray? = null
        var encryptedBytes: ByteArray? = null
        var fileBytes: ByteArray? = null
        var previousProfileMoved = false

        try {
            cleanupTemporaryFile()

            val secretKey = getOrCreateSecretKey()

            plainBytes = embeddingToBytes(embedding)

            val modelBytes = modelIdBytes

            val header = ByteBuffer.allocate(
                FIXED_HEADER_LENGTH + modelBytes.size
            ).order(ByteOrder.BIG_ENDIAN)

            header.putInt(FILE_MAGIC)
            header.putInt(FILE_VERSION)
            header.putInt(EXPECTED_EMBEDDING_SIZE)
            header.putInt(modelBytes.size)
            header.put(modelBytes)

            val headerBytes = header.array()

            val cipher = Cipher.getInstance(TRANSFORMATION)

            cipher.init(
                Cipher.ENCRYPT_MODE,
                secretKey
            )

            val iv = cipher.iv
                ?: throw IllegalStateException(
                    "Encryption IV unavailable."
                )

            require(iv.size == NONCE_LENGTH) {
                "Invalid encryption IV length."
            }

            // Authenticate the header as well as the encrypted embedding.
            cipher.updateAAD(headerBytes)

            encryptedBytes = cipher.doFinal(plainBytes)

            val output = ByteBuffer.allocate(
                headerBytes.size +
                        NONCE_LENGTH +
                        encryptedBytes.size
            ).order(ByteOrder.BIG_ENDIAN)

            output.put(headerBytes)
            output.put(iv)
            output.put(encryptedBytes)

            fileBytes = output.array()

            writeFileSafely(temporaryFile, fileBytes)

            // Never discard the only recoverable profile. If a backup
            // already exists, first require a valid primary profile before
            // rotating that backup.
            if (backupFile.exists()) {
                val existingPrimary = if (profileFile.isFile) {
                    decryptProfileFile(profileFile)
                } else {
                    null
                }

                if (existingPrimary == null) {
                    throw IllegalStateException(
                        "A backup profile exists but the primary profile " +
                                "is missing or invalid. Preserve the backup " +
                                "and recover it before enrolling a replacement."
                    )
                }

                existingPrimary.fill(0f)

                if (!backupFile.delete()) {
                    throw IllegalStateException(
                        "Could not remove superseded backup profile."
                    )
                }
            }

            if (profileFile.exists()) {
                if (!profileFile.renameTo(backupFile)) {
                    throw IllegalStateException(
                        "Could not back up existing speaker profile."
                    )
                }

                previousProfileMoved = true
            }

            if (!temporaryFile.renameTo(profileFile)) {
                throw IllegalStateException(
                    "Could not install new ECAPA profile."
                )
            }

            val verification = decryptProfileFile(profileFile)
                ?: throw IllegalStateException(
                    "New ECAPA profile failed decryption verification."
                )

            verification.fill(0f)

            // New profile is verified. Old model backup is no longer needed.
            if (backupFile.exists() && !backupFile.delete()) {
                Log.w(
                    TAG,
                    "New profile saved, but old backup could not be deleted."
                )
            }

            Log.i(
                TAG,
                "Encrypted WeSpeaker ECAPA profile saved successfully. " +
                        "dimensions=$EXPECTED_EMBEDDING_SIZE"
            )

            return true

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Failed to save ECAPA speaker profile.",
                exception
            )

            // Restore the previous file if the new installation failed.
            if (previousProfileMoved && backupFile.exists()) {

                if (profileFile.exists() && !profileFile.delete()) {
                    Log.e(
                        TAG,
                        "Could not remove failed replacement profile."
                    )
                }

                if (!profileFile.exists()) {
                    if (!backupFile.renameTo(profileFile)) {
                        Log.e(
                            TAG,
                            "Could not restore previous profile backup."
                        )
                    }
                }
            }

            cleanupTemporaryFile()

            return false

        } finally {
            plainBytes?.fill(0)
            encryptedBytes?.fill(0)
            fileBytes?.fill(0)
        }
    }

    /**
     * Loads only a valid version-2 WeSpeaker ECAPA profile.
     *
     * Version-1 profiles and profiles belonging to another model
     * are rejected.
     */
    @Synchronized
    fun loadProfile(): FloatArray? {

        cleanupTemporaryFile()

        if (profileFile.exists()) {

            val primaryEmbedding = decryptProfileFile(profileFile)

            if (primaryEmbedding != null) {
                deleteBackupAfterVerifiedMain()

                Log.i(
                    TAG,
                    "ECAPA speaker profile loaded from primary file."
                )

                return primaryEmbedding
            }

            Log.w(
                TAG,
                "Primary profile is invalid or belongs to an old model."
            )
        }

        if (backupFile.exists()) {

            val backupEmbedding = decryptProfileFile(backupFile)

            if (backupEmbedding != null) {

                if (restoreBackupAsPrimary()) {
                    Log.i(
                        TAG,
                        "Valid ECAPA backup profile restored."
                    )
                } else {
                    Log.w(
                        TAG,
                        "Valid backup could not be moved to primary."
                    )
                }

                return backupEmbedding
            }

            Log.w(
                TAG,
                "Backup profile is invalid or belongs to another model."
            )
        }

        Log.i(TAG, "No valid WeSpeaker ECAPA profile found.")

        return null
    }

    /**
     * True only when a compatible ECAPA profile can be decrypted.
     */
    @Synchronized
    fun hasProfile(): Boolean {

        val embedding = loadProfile() ?: return false

        embedding.fill(0f)

        return true
    }

    /**
     * Checks encrypted file presence only.
     *
     * This does not mean the file belongs to the current model.
     */
    @Synchronized
    fun hasProfileFile(): Boolean {

        return (profileFile.isFile && profileFile.length() > 0L) ||
                (backupFile.isFile && backupFile.length() > 0L)
    }

    /**
     * Deletes profile files and the associated Android Keystore key.
     */
    @Synchronized
    fun clearProfile(): Boolean {

        return try {

            var filesDeleted = true

            listOf(
                profileFile,
                temporaryFile,
                backupFile
            ).forEach { file ->

                if (file.exists() && !file.delete()) {
                    filesDeleted = false

                    Log.e(
                        TAG,
                        "Could not delete profile file: ${file.name}"
                    )
                }
            }

            if (!filesDeleted) {
                Log.e(
                    TAG,
                    "Some profile files remain. Keystore key retained."
                )
                return false
            }

            val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER)
            keyStore.load(null)

            if (keyStore.containsAlias(KEY_ALIAS)) {
                keyStore.deleteEntry(KEY_ALIAS)
            }

            Log.i(
                TAG,
                "Speaker profile files and encryption key cleared."
            )

            true

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Failed to clear speaker profile.",
                exception
            )

            false
        }
    }

    /**
     * Decrypts and validates a single profile file.
     *
     * Only version 2 and the exact ECAPA model identifier are accepted.
     */
    private fun decryptProfileFile(file: File): FloatArray? {

        var fileBytes: ByteArray? = null
        var headerBytes: ByteArray? = null
        var storedModelBytes: ByteArray? = null
        var iv: ByteArray? = null
        var encryptedBytes: ByteArray? = null
        var plainBytes: ByteArray? = null
        var embedding: FloatArray? = null

        return try {

            if (!file.isFile) {
                return null
            }

            fileBytes = file.readBytes()

            require(fileBytes.size >=
                    FIXED_HEADER_LENGTH +
                    MIN_MODEL_ID_LENGTH +
                    NONCE_LENGTH +
                    GCM_TAG_LENGTH_BYTES
            ) {
                "Speaker profile file is incomplete."
            }

            val input = ByteBuffer.wrap(fileBytes)
                .order(ByteOrder.BIG_ENDIAN)

            val magic = input.int
            val version = input.int
            val embeddingSize = input.int
            val modelIdLength = input.int

            require(magic == FILE_MAGIC) {
                "Invalid speaker profile magic."
            }

            require(version == FILE_VERSION) {
                "Old or unsupported speaker profile version: $version."
            }

            require(embeddingSize == EXPECTED_EMBEDDING_SIZE) {
                "Invalid ECAPA embedding dimension: $embeddingSize."
            }

            require(
                modelIdLength in MIN_MODEL_ID_LENGTH..MAX_MODEL_ID_LENGTH
            ) {
                "Invalid speaker model identifier length."
            }

            val expectedHeaderLength =
                FIXED_HEADER_LENGTH + modelIdLength

            require(
                input.remaining() >=
                        modelIdLength +
                        NONCE_LENGTH +
                        GCM_TAG_LENGTH_BYTES
            ) {
                "Invalid speaker profile file length."
            }

            headerBytes = fileBytes.copyOfRange(
                0,
                expectedHeaderLength
            )

            storedModelBytes = ByteArray(modelIdLength)
            input.get(storedModelBytes)

            val storedModelId = String(
                storedModelBytes,
                Charsets.UTF_8
            )

            require(storedModelId == MODEL_ID) {
                "Speaker profile belongs to a different model. " +
                        "Stored model=$storedModelId."
            }

            val expectedPlainSize =
                EXPECTED_EMBEDDING_SIZE * Float.SIZE_BYTES

            val expectedCipherSize =
                expectedPlainSize + GCM_TAG_LENGTH_BYTES

            require(
                input.remaining() ==
                        NONCE_LENGTH + expectedCipherSize
            ) {
                "Invalid encrypted ECAPA profile length."
            }

            iv = ByteArray(NONCE_LENGTH)
            input.get(iv)

            encryptedBytes = ByteArray(input.remaining())
            input.get(encryptedBytes)

            val cipher = Cipher.getInstance(TRANSFORMATION)

            cipher.init(
                Cipher.DECRYPT_MODE,
                getExistingSecretKey(),
                GCMParameterSpec(
                    GCM_TAG_LENGTH_BITS,
                    iv
                )
            )

            cipher.updateAAD(headerBytes)

            plainBytes = cipher.doFinal(encryptedBytes)

            require(plainBytes.size == expectedPlainSize) {
                "Decrypted ECAPA embedding has an invalid size."
            }

            embedding = bytesToEmbedding(plainBytes)

            require(isValidEmbedding(embedding)) {
                "Decrypted ECAPA embedding is invalid."
            }

            val result = embedding

            // Transfer ownership to caller.
            embedding = null

            result

        } catch (exception: Exception) {

            embedding?.fill(0f)

            Log.w(
                TAG,
                "Could not load ${file.name}: ${exception.message}"
            )

            null

        } finally {

            fileBytes?.fill(0)
            headerBytes?.fill(0)
            storedModelBytes?.fill(0)
            iv?.fill(0)
            encryptedBytes?.fill(0)
            plainBytes?.fill(0)
        }
    }

    /**
     * Restores a valid backup file as the primary file.
     */
    private fun restoreBackupAsPrimary(): Boolean {

        if (!backupFile.exists()) {
            return false
        }

        if (!profileFile.exists()) {
            return backupFile.renameTo(profileFile)
        }

        if (
            temporaryFile.exists() &&
            !temporaryFile.delete()
        ) {
            return false
        }

        if (!profileFile.renameTo(temporaryFile)) {
            return false
        }

        if (backupFile.renameTo(profileFile)) {

            if (
                temporaryFile.exists() &&
                !temporaryFile.delete()
            ) {
                Log.w(
                    TAG,
                    "Could not remove previous primary file."
                )
            }

            return true
        }

        if (!profileFile.exists()) {
            temporaryFile.renameTo(profileFile)
        }

        return false
    }

    /**
     * Delete backup only after primary profile is verified.
     */
    private fun deleteBackupAfterVerifiedMain() {

        if (backupFile.exists() && !backupFile.delete()) {
            Log.w(
                TAG,
                "Could not delete old backup profile."
            )
        }
    }

    private fun cleanupTemporaryFile() {

        if (temporaryFile.exists() && !temporaryFile.delete()) {
            Log.w(
                TAG,
                "Could not remove temporary profile file."
            )
        }
    }

    private fun writeFileSafely(
        file: File,
        bytes: ByteArray
    ) {

        FileOutputStream(file, false).use { output ->

            output.write(bytes)
            output.flush()
            output.fd.sync()
        }
    }

    /**
     * Creates or retrieves the AES-256 Android Keystore key.
     */
    private fun getOrCreateSecretKey(): SecretKey {

        val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER)
        keyStore.load(null)

        val existingKey = keyStore.getKey(KEY_ALIAS, null)

        if (existingKey is SecretKey) {
            return existingKey
        }

        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            KEYSTORE_PROVIDER
        )

        val keySpec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or
                    KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(
                KeyProperties.ENCRYPTION_PADDING_NONE
            )
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()

        keyGenerator.init(keySpec)

        return keyGenerator.generateKey()
    }

    private fun getExistingSecretKey(): SecretKey {

        val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER)
        keyStore.load(null)

        return keyStore.getKey(KEY_ALIAS, null) as? SecretKey
            ?: throw IllegalStateException(
                "Speaker profile encryption key is missing."
            )
    }

    /**
     * Serializes 192 floats into little-endian bytes.
     */
    private fun embeddingToBytes(
        embedding: FloatArray
    ): ByteArray {

        val buffer = ByteBuffer.allocate(
            embedding.size * Float.SIZE_BYTES
        ).order(ByteOrder.LITTLE_ENDIAN)

        embedding.forEach { value ->
            buffer.putFloat(value)
        }

        return buffer.array()
    }

    private fun bytesToEmbedding(
        bytes: ByteArray
    ): FloatArray {

        require(bytes.size % Float.SIZE_BYTES == 0) {
            "Invalid embedding byte count."
        }

        val buffer = ByteBuffer.wrap(bytes)
            .order(ByteOrder.LITTLE_ENDIAN)

        val count = bytes.size / Float.SIZE_BYTES

        return FloatArray(count) {
            buffer.float
        }
    }

    /**
     * Validates the ECAPA embedding.
     */
    private fun isValidEmbedding(
        embedding: FloatArray
    ): Boolean {

        if (embedding.size != EXPECTED_EMBEDDING_SIZE) {
            return false
        }

        var magnitudeSquared = 0.0

        for (value in embedding) {

            if (!value.isFinite()) {
                return false
            }

            magnitudeSquared +=
                value.toDouble() * value.toDouble()
        }

        return magnitudeSquared.isFinite() &&
                magnitudeSquared > 1.0e-10
    }
}
