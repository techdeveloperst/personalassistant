
package com.example.personalassistant.kutty.voice

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.sin

/**
 * Kaldi-style FBank feature extraction for WeSpeaker.
 *
 * Input:
 * - Mono float waveform in signed PCM16 amplitude scale.
 * - 16 kHz sample rate.
 *
 * Output:
 * - Flattened [frames, 80] feature array.
 * - Per-feature mean normalization across frames.
 *
 * Parameters follow the WeSpeaker reference FBank configuration:
 * 80 mel bins, 25 ms frames, 10 ms shift, Hamming window.
 */
internal object WeSpeakerFbankExtractor {

    private const val SAMPLE_RATE = 16000
    private const val FRAME_LENGTH = 400
    private const val FRAME_SHIFT = 160
    private const val FFT_SIZE = 512
    private const val NUM_MEL_BINS = 80
    private const val LOW_FREQUENCY = 20.0
    private const val PREEMPHASIS = 0.97
    private const val LOG_EPSILON = 1.0e-10

    fun extract(
        waveform: FloatArray,
        sampleRate: Int
    ): FloatArray {
        require(sampleRate == SAMPLE_RATE) {
            "WeSpeaker FBank expects 16000 Hz audio."
        }
        require(waveform.size >= FRAME_LENGTH) {
            "Audio is too short for FBank extraction."
        }

        val frameCount =
            1 + (waveform.size - FRAME_LENGTH) / FRAME_SHIFT

        require(frameCount > 0) {
            "No valid audio frames available."
        }

        val melFilters = createMelFilters()
        val window = createHammingWindow()

        val features = FloatArray(frameCount * NUM_MEL_BINS)

        val frame = DoubleArray(FFT_SIZE)
        val real = DoubleArray(FFT_SIZE)
        val imaginary = DoubleArray(FFT_SIZE)
        val powerSpectrum = DoubleArray(FFT_SIZE / 2 + 1)

        for (frameIndex in 0 until frameCount) {
            val start = frameIndex * FRAME_SHIFT

            // Remove DC offset from this frame.
            var mean = 0.0
            for (i in 0 until FRAME_LENGTH) {
                mean += waveform[start + i].toDouble()
            }
            mean /= FRAME_LENGTH.toDouble()

            for (i in 0 until FRAME_LENGTH) {
                val current = waveform[start + i].toDouble() - mean
                val previous = if (i == 0) {
                    waveform[start].toDouble() - mean
                } else {
                    waveform[start + i - 1].toDouble() - mean
                }

                val emphasized = current - PREEMPHASIS * previous
                frame[i] = emphasized * window[i]
            }

            for (i in FRAME_LENGTH until FFT_SIZE) {
                frame[i] = 0.0
            }

            for (i in 0 until FFT_SIZE) {
                real[i] = frame[i]
                imaginary[i] = 0.0
            }

            fft(real, imaginary)

            for (bin in powerSpectrum.indices) {
                powerSpectrum[bin] =
                    real[bin] * real[bin] +
                            imaginary[bin] * imaginary[bin]
            }

            val featureOffset = frameIndex * NUM_MEL_BINS

            for (melIndex in 0 until NUM_MEL_BINS) {
                var energy = 0.0
                val filter = melFilters[melIndex]

                for (bin in powerSpectrum.indices) {
                    energy += powerSpectrum[bin] * filter[bin]
                }

                features[featureOffset + melIndex] =
                    ln(max(energy, LOG_EPSILON)).toFloat()
            }
        }

        // Utterance-level mean normalization:
        // feat = feat - mean(feat, dim=0)
        val means = FloatArray(NUM_MEL_BINS)

        for (frameIndex in 0 until frameCount) {
            val offset = frameIndex * NUM_MEL_BINS
            for (melIndex in 0 until NUM_MEL_BINS) {
                means[melIndex] += features[offset + melIndex]
            }
        }

        for (melIndex in 0 until NUM_MEL_BINS) {
            means[melIndex] /= frameCount.toFloat()
        }

        for (frameIndex in 0 until frameCount) {
            val offset = frameIndex * NUM_MEL_BINS
            for (melIndex in 0 until NUM_MEL_BINS) {
                features[offset + melIndex] -= means[melIndex]
            }
        }

        means.fill(0f)
        frame.fill(0.0)
        real.fill(0.0)
        imaginary.fill(0.0)
        powerSpectrum.fill(0.0)

        return features
    }

    private fun createHammingWindow(): DoubleArray {
        return DoubleArray(FRAME_LENGTH) { index ->
            0.54 - 0.46 * cos(
                2.0 * PI * index / (FRAME_LENGTH - 1)
            )
        }
    }

    private fun hzToMel(hz: Double): Double {
        return 1127.0 * ln(1.0 + hz / 700.0)
    }

    private fun melToHz(mel: Double): Double {
        return 700.0 * (kotlin.math.exp(mel / 1127.0) - 1.0)
    }

    private fun createMelFilters(): Array<DoubleArray> {
        val nyquist = SAMPLE_RATE / 2.0
        val lowMel = hzToMel(LOW_FREQUENCY)
        val highMel = hzToMel(nyquist)

        val melPoints = DoubleArray(NUM_MEL_BINS + 2) { index ->
            lowMel +
                    (highMel - lowMel) * index /
                    (NUM_MEL_BINS + 1).toDouble()
        }

        val frequencyPoints = DoubleArray(NUM_MEL_BINS + 2) { index ->
            melToHz(melPoints[index])
        }

        val filters = Array(NUM_MEL_BINS) {
            DoubleArray(FFT_SIZE / 2 + 1)
        }

        for (melIndex in 0 until NUM_MEL_BINS) {
            val left = frequencyPoints[melIndex]
            val center = frequencyPoints[melIndex + 1]
            val right = frequencyPoints[melIndex + 2]

            for (bin in 0..FFT_SIZE / 2) {
                val frequency = bin.toDouble() * SAMPLE_RATE / FFT_SIZE

                val weight = when {
                    frequency < left || frequency > right -> 0.0
                    frequency <= center ->
                        (frequency - left) / max(center - left, 1.0e-12)
                    else ->
                        (right - frequency) / max(right - center, 1.0e-12)
                }

                filters[melIndex][bin] = max(weight, 0.0)
            }
        }

        return filters
    }

    /**
     * In-place radix-2 Cooley-Tukey FFT.
     * FFT_SIZE is fixed at 512.
     */
    private fun fft(
        real: DoubleArray,
        imaginary: DoubleArray
    ) {
        val n = real.size
        require(n == FFT_SIZE) {
            "Unexpected FFT size: $n"
        }

        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while ((j and bit) != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit

            if (i < j) {
                val tempReal = real[i]
                real[i] = real[j]
                real[j] = tempReal

                val tempImaginary = imaginary[i]
                imaginary[i] = imaginary[j]
                imaginary[j] = tempImaginary
            }
        }

        var length = 2
        while (length <= n) {
            val angle = -2.0 * PI / length
            val wLengthReal = cos(angle)
            val wLengthImaginary = sin(angle)
            val halfLength = length / 2

            var start = 0
            while (start < n) {
                var wReal = 1.0
                var wImaginary = 0.0

                for (offset in 0 until halfLength) {
                    val evenIndex = start + offset
                    val oddIndex = evenIndex + halfLength

                    val oddReal =
                        real[oddIndex] * wReal -
                                imaginary[oddIndex] * wImaginary

                    val oddImaginary =
                        real[oddIndex] * wImaginary +
                                imaginary[oddIndex] * wReal

                    val evenReal = real[evenIndex]
                    val evenImaginary = imaginary[evenIndex]

                    real[evenIndex] = evenReal + oddReal
                    imaginary[evenIndex] = evenImaginary + oddImaginary

                    real[oddIndex] = evenReal - oddReal
                    imaginary[oddIndex] = evenImaginary - oddImaginary

                    val nextWReal =
                        wReal * wLengthReal -
                                wImaginary * wLengthImaginary

                    val nextWImaginary =
                        wReal * wLengthImaginary +
                                wImaginary * wLengthReal

                    wReal = nextWReal
                    wImaginary = nextWImaginary
                }

                start += length
            }

            length = length shl 1
        }
    }
}
