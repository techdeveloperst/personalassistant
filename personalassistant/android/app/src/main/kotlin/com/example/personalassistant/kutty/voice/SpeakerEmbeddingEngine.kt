
package com.example.personalassistant.kutty.voice

import android.content.res.AssetManager
import android.util.Log
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import java.lang.reflect.Array as ReflectArray
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import kotlin.math.sqrt

/**
 * Extracts WeSpeaker ECAPA speaker embeddings using ONNX Runtime.
 *
 * Input:
 * - 16 kHz
 * - Mono
 * - Signed PCM 16-bit little-endian
 *
 * Model asset:
 * speaker/voxceleb_ECAPA512_LM.onnx
 *
 * The model receives [1, frames, 80] FBank features.
 */
class SpeakerEmbeddingEngine(
    private val assetManager: AssetManager,
    private val modelFile: String = "speaker/voxceleb_ECAPA512_LM.onnx",
    private val numThreads: Int = 2
) {
    companion object {
        private const val TAG = "SpeakerEmbeddingEngine"
        private const val SAMPLE_RATE = 16000
        private const val BYTES_PER_SAMPLE = 2
        private const val MIN_AUDIO_SAMPLES = SAMPLE_RATE
        private const val FEATURE_DIM = 80
        private const val EXPECTED_EMBEDDING_DIM = 192

        private const val INPUT_NAME = "feats"
        private const val OUTPUT_NAME = "embs"
    }

    private val environment: OrtEnvironment by lazy {
        OrtEnvironment.getEnvironment()
    }

    private var session: OrtSession? = null

    @Volatile
    private var initialized = false

    @Volatile
    var lastError: String? = null
        private set

    @Synchronized
    fun initialize(): Boolean {
        release()

        var options: OrtSession.SessionOptions? = null
        var loadedSession: OrtSession? = null
        var modelBytes: ByteArray? = null

        return try {
            require(modelFile.isNotBlank()) {
                "Speaker embedding model filename is not configured."
            }

            modelBytes = assetManager.open(modelFile).use {
                it.readBytes()
            }

            require(modelBytes.isNotEmpty()) {
                "Speaker embedding model asset is empty."
            }

            options = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(numThreads.coerceAtLeast(1))
                setInterOpNumThreads(1)
            }

            loadedSession = environment.createSession(modelBytes, options)

            val inputNames = loadedSession.inputNames
            val outputNames = loadedSession.outputNames

            require(inputNames.isNotEmpty()) {
                "The ONNX model has no input nodes."
            }
            require(outputNames.isNotEmpty()) {
                "The ONNX model has no output nodes."
            }

            val selectedInput = if (INPUT_NAME in inputNames) {
                INPUT_NAME
            } else {
                inputNames.first()
            }

            val selectedOutput = if (OUTPUT_NAME in outputNames) {
                OUTPUT_NAME
            } else {
                outputNames.first()
            }

            session = loadedSession
            loadedSession = null

            inputNodeName = selectedInput
            outputNodeName = selectedOutput

            initialized = true
            lastError = null

            Log.i(
                TAG,
                "WeSpeaker ONNX model initialized. " +
                        "model=$modelFile, input=$inputNodeName, " +
                        "output=$outputNodeName, inputs=$inputNames, " +
                        "outputs=$outputNames"
            )
            true
        } catch (error: LinkageError) {
            initialized = false
            lastError = "ONNX Runtime native library loading failed: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, lastError ?: "ONNX native loading failed.", error)
            false
        } catch (exception: Exception) {
            initialized = false
            lastError = exception.message
                ?: "Unable to initialize WeSpeaker model."
            Log.e(TAG, lastError ?: "Initialization failed.", exception)
            false
        } finally {
            modelBytes?.fill(0)
            try {
                loadedSession?.close()
            } catch (exception: Exception) {
                Log.w(TAG, "Unable to close failed ONNX session.", exception)
            }

            try {
                options?.close()
            } catch (exception: Exception) {
                Log.w(TAG, "Unable to close ONNX session options.", exception)
            }
        }
    }

    private var inputNodeName: String = INPUT_NAME
    private var outputNodeName: String = OUTPUT_NAME

    /**
     * Extracts one embedding from a complete PCM recording.
     * Returns null when input is invalid or inference fails.
     */
    @Synchronized
    fun extractEmbedding(
        pcmAudio: ByteArray,
        sampleRate: Int = SAMPLE_RATE
    ): FloatArray? {
        if (!initialized) {
            lastError = "Speaker embedding engine is not initialized."
            return null
        }

        if (sampleRate != SAMPLE_RATE) {
            lastError = "Expected 16000 Hz audio, received $sampleRate Hz."
            return null
        }

        if (pcmAudio.isEmpty() || pcmAudio.size % BYTES_PER_SAMPLE != 0) {
            lastError = "Invalid PCM audio. Expected non-empty PCM16 data."
            return null
        }

        val sampleCount = pcmAudio.size / BYTES_PER_SAMPLE
        if (sampleCount < MIN_AUDIO_SAMPLES) {
            lastError = "Please provide at least one second of audio."
            return null
        }

        val activeSession = session
        if (activeSession == null) {
            lastError = "ONNX speaker model session is unavailable."
            return null
        }

        val waveform = FloatArray(sampleCount)
        var features: FloatArray? = null
        var inputTensor: OnnxTensor? = null

        try {
            // Keep PCM amplitude in the original int16 scale.
            // WeSpeaker's reference path loads audio with normalize=False.
            var byteIndex = 0
            for (index in waveform.indices) {
                val low = pcmAudio[byteIndex].toInt() and 0xFF
                val high = pcmAudio[byteIndex + 1].toInt()
                waveform[index] = ((high shl 8) or low).toShort().toFloat()
                byteIndex += BYTES_PER_SAMPLE
            }

            var sumSquares = 0.0
            for (sample in waveform) {
                val normalized = sample / 32768.0
                sumSquares += normalized * normalized
            }

            val rms = sqrt(sumSquares / waveform.size).toFloat()
            if (!rms.isFinite() || rms < 0.001f) {
                throw IllegalArgumentException(
                    "Recording is silent or too quiet. Please record again."
                )
            }

            features = WeSpeakerFbankExtractor.extract(
                waveform = waveform,
                sampleRate = SAMPLE_RATE
            )

            val frameCount = features.size / FEATURE_DIM
            require(frameCount > 0 && features.size == frameCount * FEATURE_DIM) {
                "Invalid FBank feature dimensions."
            }

            val featureBuffer = ByteBuffer
                .allocateDirect(features.size * Float.SIZE_BYTES)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()

            featureBuffer.put(features)
            featureBuffer.rewind()

            inputTensor = OnnxTensor.createTensor(
                environment,
                featureBuffer,
                longArrayOf(1L, frameCount.toLong(), FEATURE_DIM.toLong())
            )

            activeSession.run(
                mapOf(inputNodeName to inputTensor)
            ).use { result ->
                val outputValue = result.get(outputNodeName).orElseThrow {
                    IllegalStateException(
                        "ONNX output '$outputNodeName' was not returned."
                    )
                }

                val rawOutput = outputValue.value
                val embedding = flattenFloatOutput(rawOutput)

                require(embedding.isNotEmpty()) {
                    "Speaker embedding output is empty."
                }

                require(embedding.size == EXPECTED_EMBEDDING_DIM) {
                    "Expected $EXPECTED_EMBEDDING_DIM embedding values, " +
                            "received ${embedding.size}. Check the ONNX model."
                }

                require(embedding.all { it.isFinite() }) {
                    "Speaker embedding contains invalid numeric values."
                }

                var normSquared = 0.0
                for (value in embedding) {
                    normSquared += value.toDouble() * value.toDouble()
                }

                require(normSquared.isFinite() && normSquared > 1.0e-12) {
                    "Speaker embedding has zero or invalid magnitude."
                }

                lastError = null

                Log.d(
                    TAG,
                    "ECAPA embedding extracted. " +
                            "dimensions=${embedding.size}, " +
                            "frames=$frameCount, " +
                            "duration=${String.format(
                                Locale.US,
                                "%.2f",
                                sampleCount.toDouble() / SAMPLE_RATE
                            )}s, rms=${String.format(Locale.US, "%.4f", rms)}"
                )

                return embedding
            }
        } catch (error: LinkageError) {
            lastError = "ONNX Runtime native inference failed: " +
                    (error.message ?: error.javaClass.simpleName)
            Log.e(TAG, lastError ?: "ONNX native inference failed.", error)
            return null
        } catch (exception: Exception) {
            lastError = exception.message
                ?: "Speaker embedding extraction failed."
            Log.e(TAG, lastError ?: "Embedding extraction failed.", exception)
            return null
        } finally {
            try {
                inputTensor?.close()
            } catch (error: LinkageError) {
                Log.e(TAG, "Native tensor cleanup failed.", error)
            } catch (exception: Exception) {
                Log.w(TAG, "Unable to close ONNX input tensor.", exception)
            }
            features?.fill(0f)
            waveform.fill(0f)
        }
    }

    /**
     * Handles nested ONNX output arrays without assuming a particular
     * Java array nesting depth.
     */
    private fun flattenFloatOutput(value: Any?): FloatArray {
        val output = ArrayList<Float>()

        fun visit(item: Any?) {
            if (item == null) return

            when {
                item is Float -> output.add(item)
                item is Number -> output.add(item.toFloat())
                item.javaClass.isArray -> {
                    val length = ReflectArray.getLength(item)
                    for (index in 0 until length) {
                        visit(ReflectArray.get(item, index))
                    }
                }
                else -> throw IllegalStateException(
                    "Unexpected ONNX output value type: ${item.javaClass.name}"
                )
            }
        }

        visit(value)
        return output.toFloatArray()
    }

    fun getEmbeddingDimension(): Int {
        return if (initialized) EXPECTED_EMBEDDING_DIM else 0
    }

    fun isInitialized(): Boolean = initialized

    @Synchronized
    fun release() {
        initialized = false

        try {
            session?.close()
        } catch (error: LinkageError) {
            Log.e(TAG, "ONNX native session release failed.", error)
        } catch (exception: Exception) {
            Log.w(TAG, "Unable to close ONNX speaker session.", exception)
        } finally {
            session = null
        }

        Log.d(TAG, "WeSpeaker embedding engine released.")
    }
}
