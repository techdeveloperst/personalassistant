
package com.example.personalassistant

import android.util.Log
import com.example.personalassistant.kutty.apps.AppCommandExecutor
import com.example.personalassistant.kutty.bridge.AlarmChannel
import com.example.personalassistant.kutty.bridge.AppChannel
import com.example.personalassistant.kutty.bridge.BluetoothChannel
import com.example.personalassistant.kutty.bridge.ContactChannel
import com.example.personalassistant.kutty.bridge.CustomCommandChannel
import com.example.personalassistant.kutty.bridge.DeviceChannel
import com.example.personalassistant.kutty.bridge.NotificationChannel
import com.example.personalassistant.kutty.bridge.ReminderChannel
import com.example.personalassistant.kutty.bridge.VoiceChannel
import com.example.personalassistant.kutty.voice.VoiceServiceNotification
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * Android entry point for Personal Assistant - Kutty.
 *
 * Registers native MethodChannels and the voice EventChannel used by Flutter.
 *
 * The existing voice EventChannel carries:
 * - Speech recognition events
 * - TTS initialization events
 * - TTS started events
 * - TTS completed events
 * - TTS error events
 *
 * Keep channel names and method contracts synchronized with the Dart services.
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "KuttyMainActivity"
    }

    private var registeredEngine: FlutterEngine? = null

    private var alarmChannel: AlarmChannel? = null
    private var appChannel: AppChannel? = null
    private var bluetoothChannel: BluetoothChannel? = null
    private var contactChannel: ContactChannel? = null
    private var customCommandChannel: CustomCommandChannel? = null
    private var deviceChannel: DeviceChannel? = null
    private var notificationChannel: NotificationChannel? = null
    private var reminderChannel: ReminderChannel? = null
    private var voiceChannel: VoiceChannel? = null

    private var voiceEventsChannel: EventChannel? = null
    private var voiceServiceNotification: VoiceServiceNotification? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        if (
            registeredEngine === flutterEngine &&
            voiceChannel != null &&
            voiceEventsChannel != null
        ) {
            Log.d(TAG, "Kutty native channels are already registered for this engine")
            return
        }

        // If a previous registration stopped part-way through, clear its
        // handlers before registering again.
        if (registeredEngine != null || voiceChannel != null || voiceEventsChannel != null) {
            unregisterRegisteredChannels()
        }

        registeredEngine = flutterEngine

        val appContext = applicationContext

        try {
            // Alarm scheduling and alarm notifications.
            alarmChannel = AlarmChannel(
                context = appContext,
                activityProvider = { this }
            ).also {
                it.register(flutterEngine)
            }

            // Installed-app discovery and launching.
            appChannel = AppChannel(appContext).also {
                it.register(flutterEngine)
            }

            // Bluetooth status and supported Bluetooth settings actions.
            bluetoothChannel = BluetoothChannel(appContext).also {
                it.register(flutterEngine)
            }

            // Contacts access and lookup.
            contactChannel = ContactChannel(appContext).also {
                it.register(flutterEngine)
            }

            // Device information, volume, flashlight and settings.
            deviceChannel = DeviceChannel(appContext).also {
                it.register(flutterEngine)
            }

            // General app notification channels.
            notificationChannel = NotificationChannel(appContext).also {
                it.register(flutterEngine)
                it.createNotificationChannels()
            }

            // Create the dedicated foreground-service notification channel early.
            // VoiceForegroundService still owns startForeground()/stopForeground().
            voiceServiceNotification = VoiceServiceNotification(appContext).also {
                it.createNotificationChannel()
            }

            // Reminder scheduling and reminder notifications.
            reminderChannel = ReminderChannel(appContext).also {
                it.register(flutterEngine)
            }

            /*
             * Voice MethodChannel.
             *
             * VoiceChannel.register() registers the existing voice
             * MethodChannel and its native method handlers.
             *
             * TTS methods are handled by VoiceChannel and delegated
             * to TextToSpeechEngine.
             */
            val registeredVoiceChannel = VoiceChannel(
                context = appContext,
                activityProvider = { this }
            ).also {
                it.register(flutterEngine)
            }

            voiceChannel = registeredVoiceChannel

            /*
             * Existing voice EventChannel.
             *
             * Do not create a separate TTS EventChannel.
             *
             * Speech recognition and TextToSpeechEngine both forward
             * their events through this same VoiceChannel event sink.
             */
            voiceEventsChannel = EventChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                VoiceChannel.EVENTS_CHANNEL_NAME
            ).also { eventChannel ->

                eventChannel.setStreamHandler(
                    object : EventChannel.StreamHandler {

                        override fun onListen(
                            arguments: Any?,
                            events: EventChannel.EventSink
                        ) {
                            registeredVoiceChannel.setEventSink(events)

                            Log.d(
                                TAG,
                                "Kutty voice event listener attached"
                            )
                        }

                        override fun onCancel(arguments: Any?) {
                            registeredVoiceChannel.setEventSink(null)

                            Log.d(
                                TAG,
                                "Kutty voice event listener detached"
                            )
                        }
                    }
                )
            }

            /*
             * App-command execution remains fail-closed until the native
             * side is connected to the authoritative local Approved Apps
             * repository.
             *
             * Never approve an app based on a Flutter-supplied boolean.
             */
            val localAppAccessPolicy =
                object : AppCommandExecutor.AppAccessPolicy {

                    override fun isAppApproved(
                        packageName: String
                    ): Boolean {
                        return false
                    }

                    override fun isCapabilityApproved(
                        packageName: String,
                        capability: String
                    ): Boolean {
                        return false
                    }
                }

            customCommandChannel = CustomCommandChannel(
                context = appContext,
                accessPolicy = localAppAccessPolicy
            ).also {
                it.register(flutterEngine)
            }

            Log.i(TAG, "Kutty native channels registered successfully")

        } catch (error: Exception) {
            Log.e(
                TAG,
                "Failed to register one or more Kutty channels; rolling back partial registration",
                error
            )

            // Roll back handlers already attached to this messenger. Do not
            // dispose the voice pipeline or stop its foreground service here.
            unregisterRegisteredChannels()
            throw error
        }
    }

    /**
     * Detaches channel handlers owned by this Activity.
     *
     * This intentionally does not dispose VoiceChannel or stop the
     * VoiceForegroundService: background listening has a separate,
     * explicit service shutdown path.
     */
    private fun unregisterRegisteredChannels() {
        runCatching { voiceEventsChannel?.setStreamHandler(null) }
            .onFailure { Log.w(TAG, "Unable to unregister voice EventChannel", it) }
        voiceEventsChannel = null

        runCatching { voiceChannel?.setEventSink(null) }
            .onFailure { Log.w(TAG, "Unable to detach voice event sink", it) }

        runCatching { alarmChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister AlarmChannel", it) }
        runCatching { registeredEngine?.let { appChannel?.unregister(it) } }
            .onFailure { Log.w(TAG, "Unable to unregister AppChannel", it) }
        runCatching { bluetoothChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister BluetoothChannel", it) }
        runCatching { contactChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister ContactChannel", it) }
        runCatching { customCommandChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister CustomCommandChannel", it) }
        runCatching { deviceChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister DeviceChannel", it) }
        runCatching { notificationChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister NotificationChannel", it) }
        runCatching { reminderChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister ReminderChannel", it) }
        runCatching { voiceChannel?.unregister() }
            .onFailure { Log.w(TAG, "Unable to unregister VoiceChannel", it) }

        alarmChannel = null
        appChannel = null
        bluetoothChannel = null
        contactChannel = null
        customCommandChannel = null
        deviceChannel = null
        notificationChannel = null
        reminderChannel = null
        voiceChannel = null

        runCatching { voiceServiceNotification?.release() }
            .onFailure { Log.w(TAG, "Unable to release voice notification helper", it) }
        voiceServiceNotification = null
        registeredEngine = null
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        if (intent.action == VoiceServiceNotification.ACTION_OPEN_ASSISTANT) {
            val voiceState = intent.getStringExtra(
                VoiceServiceNotification.EXTRA_VOICE_STATE
            ) ?: VoiceServiceNotification.STATE_STANDBY

            Log.d(TAG, "Assistant opened from voice notification; state=$voiceState")
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        // Allow Flutter and registered plugins to receive the permission result
        // before forwarding the same result to Kutty's native voice bridge.
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        val handledByVoice = voiceChannel?.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults
        ) == true

        if (handledByVoice) {
            Log.d(TAG, "Microphone permission result delivered to VoiceChannel")
        }
    }

    override fun onDestroy() {
        Log.d(TAG, "Cleaning up Kutty native channels")

        // Detach Flutter handlers only. The foreground voice service owns
        // continuous microphone capture and is stopped through VoiceChannel's
        // explicit service shutdown method, not Activity destruction.
        try {
            unregisterRegisteredChannels()
        } finally {
            Log.d(TAG, "Kutty native channel cleanup completed")
            super.onDestroy()
        }
    }
}


