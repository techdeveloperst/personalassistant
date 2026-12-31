
package com.example.personalassistant.kutty.device

import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.util.Log
import kotlin.math.roundToInt

class VolumeManager(context: Context) {

    companion object {
        private const val TAG = "KuttyVolumeManager"

        const val STREAM_MEDIA = "media"
        const val STREAM_RING = "ring"
        const val STREAM_ALARM = "alarm"
        const val STREAM_NOTIFICATION = "notification"
        const val STREAM_CALL = "call"
        const val STREAM_SYSTEM = "system"
    }

    private val appContext = context.applicationContext

    private val audioManager: AudioManager =
        appContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    // ---------------------------------------------------------
    // STREAM MAPPING
    // ---------------------------------------------------------

    private fun getStreamType(stream: String): Int? {
        return when (stream.lowercase()) {
            STREAM_MEDIA -> AudioManager.STREAM_MUSIC
            STREAM_RING -> AudioManager.STREAM_RING
            STREAM_ALARM -> AudioManager.STREAM_ALARM
            STREAM_NOTIFICATION -> AudioManager.STREAM_NOTIFICATION
            STREAM_CALL -> AudioManager.STREAM_VOICE_CALL
            STREAM_SYSTEM -> AudioManager.STREAM_SYSTEM
            else -> null
        }
    }

    // ---------------------------------------------------------
    // GET VOLUME INFORMATION
    // ---------------------------------------------------------

    fun getVolume(stream: String): Int? {
        val streamType = getStreamType(stream) ?: return null

        return try {
            audioManager.getStreamVolume(streamType)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to get $stream volume", exception)
            null
        }
    }

    fun getMaximumVolume(stream: String): Int? {
        val streamType = getStreamType(stream) ?: return null

        return try {
            audioManager.getStreamMaxVolume(streamType)
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to get maximum $stream volume", exception)
            null
        }
    }

    fun getMinimumVolume(stream: String): Int {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val streamType = getStreamType(stream) ?: return 0

            return try {
                audioManager.getStreamMinVolume(streamType)
            } catch (exception: Exception) {
                Log.e(TAG, "Unable to get minimum volume", exception)
                0
            }
        }

        return 0
    }

    // ---------------------------------------------------------
    // GET VOLUME PERCENTAGE
    // ---------------------------------------------------------

    fun getVolumePercentage(stream: String): Int? {
        val current = getVolume(stream) ?: return null
        val maximum = getMaximumVolume(stream) ?: return null

        if (maximum <= 0) return 0

        return ((current.toFloat() / maximum) * 100)
            .roundToInt()
            .coerceIn(0, 100)
    }

    // ---------------------------------------------------------
    // SET VOLUME BY LEVEL
    // ---------------------------------------------------------

    fun setVolume(stream: String, volume: Int): Boolean {
        val streamType = getStreamType(stream) ?: return false

        return try {
            val minimum = getMinimumVolume(stream)
            val maximum = audioManager.getStreamMaxVolume(streamType)

            val safeVolume = volume.coerceIn(minimum, maximum)

            audioManager.setStreamVolume(
                streamType,
                safeVolume,
                0
            )

            Log.d(TAG, "$stream volume set to $safeVolume")
            true

        } catch (exception: SecurityException) {
            Log.e(TAG, "Permission or policy blocked volume change", exception)
            false

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to set $stream volume", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // SET VOLUME BY PERCENTAGE
    // ---------------------------------------------------------

    fun setVolumePercentage(
        stream: String,
        percentage: Int
    ): Boolean {

        val streamType = getStreamType(stream) ?: return false

        return try {
            val minimum = getMinimumVolume(stream)
            val maximum = audioManager.getStreamMaxVolume(streamType)

            val safePercentage = percentage.coerceIn(0, 100)

            val volume = (
                    minimum +
                            (maximum - minimum) * safePercentage / 100f
                    ).roundToInt()

            setVolume(stream, volume)

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to set volume percentage", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // INCREASE / DECREASE VOLUME
    // ---------------------------------------------------------

    fun increaseVolume(
        stream: String,
        steps: Int = 1
    ): Boolean {

        val current = getVolume(stream) ?: return false

        return setVolume(
            stream,
            current + steps.coerceAtLeast(1)
        )
    }

    fun decreaseVolume(
        stream: String,
        steps: Int = 1
    ): Boolean {

        val current = getVolume(stream) ?: return false

        return setVolume(
            stream,
            current - steps.coerceAtLeast(1)
        )
    }

    // ---------------------------------------------------------
    // MUTE / UNMUTE
    // ---------------------------------------------------------

    /**
     * Sets the selected stream to its minimum volume.
     * This does not change the device-wide mute state.
     */
    fun mute(stream: String): Boolean {
        return setVolume(stream, getMinimumVolume(stream))
    }

    /**
     * Restores a practical default level.
     * This does not restore the previous volume automatically.
     */
    fun unmute(stream: String): Boolean {
        val maximum = getMaximumVolume(stream) ?: return false
        val minimum = getMinimumVolume(stream)

        val restoreLevel = (maximum * 0.5f)
            .roundToInt()
            .coerceAtLeast(minimum)

        return setVolume(stream, restoreLevel)
    }

    // ---------------------------------------------------------
    // STREAM-SPECIFIC HELPERS
    // ---------------------------------------------------------

    fun getMediaVolume(): Int? =
        getVolume(STREAM_MEDIA)

    fun setMediaVolume(volume: Int): Boolean =
        setVolume(STREAM_MEDIA, volume)

    fun getRingVolume(): Int? =
        getVolume(STREAM_RING)

    fun setRingVolume(volume: Int): Boolean =
        setVolume(STREAM_RING, volume)

    fun getAlarmVolume(): Int? =
        getVolume(STREAM_ALARM)

    fun setAlarmVolume(volume: Int): Boolean =
        setVolume(STREAM_ALARM, volume)

    fun getNotificationVolume(): Int? =
        getVolume(STREAM_NOTIFICATION)

    fun setNotificationVolume(volume: Int): Boolean =
        setVolume(STREAM_NOTIFICATION, volume)

    fun getCallVolume(): Int? =
        getVolume(STREAM_CALL)

    fun setCallVolume(volume: Int): Boolean =
        setVolume(STREAM_CALL, volume)

    // ---------------------------------------------------------
    // DEVICE VOLUME STATUS
    // ---------------------------------------------------------

    fun getAllVolumeInfo(): Map<String, Any?> {

        val streams = listOf(
            STREAM_MEDIA,
            STREAM_RING,
            STREAM_ALARM,
            STREAM_NOTIFICATION,
            STREAM_CALL,
            STREAM_SYSTEM
        )

        val result = mutableMapOf<String, Any?>()

        for (stream in streams) {
            result[stream] = mapOf(
                "current" to getVolume(stream),
                "minimum" to getMinimumVolume(stream),
                "maximum" to getMaximumVolume(stream),
                "percentage" to getVolumePercentage(stream)
            )
        }

        result["ringerMode"] = getRingerMode()
        result["musicActive"] = isMusicActive()

        return result
    }

    // ---------------------------------------------------------
    // RINGER MODE
    // ---------------------------------------------------------

    fun getRingerMode(): String {
        return when (audioManager.ringerMode) {
            AudioManager.RINGER_MODE_NORMAL -> "normal"
            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            AudioManager.RINGER_MODE_SILENT -> "silent"
            else -> "unknown"
        }
    }

    fun isRingerModeNormal(): Boolean =
        audioManager.ringerMode == AudioManager.RINGER_MODE_NORMAL

    fun isRingerModeVibrate(): Boolean =
        audioManager.ringerMode == AudioManager.RINGER_MODE_VIBRATE

    fun isRingerModeSilent(): Boolean =
        audioManager.ringerMode == AudioManager.RINGER_MODE_SILENT

    // ---------------------------------------------------------
    // AUDIO STATUS
    // ---------------------------------------------------------

    fun isMusicActive(): Boolean {
        return try {
            audioManager.isMusicActive
        } catch (exception: Exception) {
            false
        }
    }

    fun isSpeakerphoneOn(): Boolean {
        return try {
            audioManager.isSpeakerphoneOn
        } catch (exception: Exception) {
            false
        }
    }

    fun isMicrophoneMuted(): Boolean {
        return try {
            audioManager.isMicrophoneMute
        } catch (exception: Exception) {
            false
        }
    }

    // ---------------------------------------------------------
    // VOLUME STATUS FOR FLUTTER
    // ---------------------------------------------------------

    fun getVolumeStatus(): Map<String, Any?> {
        return mapOf(
            "success" to true,
            "volumes" to getAllVolumeInfo(),
            "ringerMode" to getRingerMode(),
            "musicActive" to isMusicActive(),
            "speakerphoneOn" to isSpeakerphoneOn(),
            "microphoneMuted" to isMicrophoneMuted()
        )
    }
}
