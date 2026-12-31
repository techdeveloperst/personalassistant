
package com.example.personalassistant.kutty.communication

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.telephony.SmsManager
import android.util.Log
import androidx.core.content.ContextCompat

class MessageManager(
    private val context: Context
) {

    companion object {
        private const val TAG = "MessageManager"
        private const val MAX_PHONE_LENGTH = 20
        private const val MAX_MESSAGE_LENGTH = 5000
    }

    data class MessageResult(
        val success: Boolean,
        val message: String,
        val requiresPermission: Boolean = false,
        val requiresConfirmation: Boolean = false
    ) {
        fun toMap(): Map<String, Any> {
            return mapOf(
                "success" to success,
                "message" to message,
                "requiresPermission" to requiresPermission,
                "requiresConfirmation" to requiresConfirmation
            )
        }
    }

    /**
     * Checks whether the app has permission to send SMS directly.
     */
    fun hasSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Opens the user's messaging app with a recipient and prepared message.
     * The user reviews and sends the message manually.
     *
     * This does not require SEND_SMS permission.
     */
    fun openMessageApp(
        phoneNumber: String,
        message: String
    ): MessageResult {
        val validation = validateMessage(phoneNumber, message)

        if (validation != null) {
            return validation
        }

        return try {
            val intent = Intent(
                Intent.ACTION_SENDTO,
                Uri.fromParts("smsto", phoneNumber.trim(), null)
            ).apply {
                putExtra("sms_body", message.trim())
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (intent.resolveActivity(context.packageManager) == null) {
                return MessageResult(
                    success = false,
                    message = "No messaging application is available."
                )
            }

            context.startActivity(intent)

            MessageResult(
                success = true,
                message = "Messaging app opened. Review and send your message."
            )
        } catch (exception: Exception) {
            Log.e(TAG, "Unable to open messaging app", exception)

            MessageResult(
                success = false,
                message = "Unable to open the messaging app."
            )
        }
    }

    /**
     * Sends an SMS directly.
     *
     * Requires:
     * 1. SEND_SMS runtime permission.
     * 2. Explicit user confirmation.
     *
     * The method reports that the SMS was submitted to Android's SMS service.
     * It does not guarantee delivery to the recipient.
     */
    @Suppress("DEPRECATION")
    fun sendDirectSms(
        phoneNumber: String,
        message: String,
        userConfirmed: Boolean
    ): MessageResult {

        val validation = validateMessage(phoneNumber, message)

        if (validation != null) {
            return validation
        }

        if (!userConfirmed) {
            return MessageResult(
                success = false,
                message = "Please confirm before sending this message.",
                requiresConfirmation = true
            )
        }

        if (!hasSmsPermission()) {
            return MessageResult(
                success = false,
                message = "SMS permission is required.",
                requiresPermission = true
            )
        }

        return try {
            val smsManager = getSmsManager()

            smsManager.sendTextMessage(
                phoneNumber.trim(),
                null,
                message.trim(),
                null,
                null
            )

            MessageResult(
                success = true,
                message = "SMS submitted to the Android messaging service. Delivery is not guaranteed."
            )

        } catch (exception: SecurityException) {
            Log.e(TAG, "SMS permission error", exception)

            MessageResult(
                success = false,
                message = "SMS permission was denied.",
                requiresPermission = true
            )

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to send SMS", exception)

            MessageResult(
                success = false,
                message = "Unable to send the SMS. Check your SIM and network."
            )
        }
    }

    /**
     * Opens the default messaging application with a phone number.
     */
    fun openConversation(phoneNumber: String): MessageResult {

        if (!isValidPhoneNumber(phoneNumber)) {
            return MessageResult(
                success = false,
                message = "Please provide a valid phone number."
            )
        }

        return try {
            val intent = Intent(
                Intent.ACTION_VIEW,
                Uri.fromParts("sms", phoneNumber.trim(), null)
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (intent.resolveActivity(context.packageManager) == null) {
                return MessageResult(
                    success = false,
                    message = "No messaging application is available."
                )
            }

            context.startActivity(intent)

            MessageResult(
                success = true,
                message = "Messaging conversation opened."
            )

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to open conversation", exception)

            MessageResult(
                success = false,
                message = "Unable to open the conversation."
            )
        }
    }

    /**
     * Validates phone number and message.
     */
    private fun validateMessage(
        phoneNumber: String,
        message: String
    ): MessageResult? {

        if (!isValidPhoneNumber(phoneNumber)) {
            return MessageResult(
                success = false,
                message = "Please provide a valid phone number."
            )
        }

        if (message.isBlank()) {
            return MessageResult(
                success = false,
                message = "Message cannot be empty."
            )
        }

        if (message.length > MAX_MESSAGE_LENGTH) {
            return MessageResult(
                success = false,
                message = "Message is too long. Maximum length is $MAX_MESSAGE_LENGTH characters."
            )
        }

        return null
    }

    /**
     * Validates a phone number.
     */
    fun isValidPhoneNumber(phoneNumber: String): Boolean {

        val cleaned = phoneNumber.trim()

        if (cleaned.isBlank()) return false

        val normalized = cleaned.replace(
            Regex("[\\s().-]"),
            ""
        )

        if (normalized.length > MAX_PHONE_LENGTH) return false

        return normalized.matches(
            Regex("^\\+?[0-9]+$")
        ) && normalized.count { it.isDigit() } >= 3
    }

    /**
     * Gets an SmsManager compatible with the Android API level.
     */
    @Suppress("DEPRECATION")
    private fun getSmsManager(): SmsManager {
        return if (android.os.Build.VERSION.SDK_INT >=
            android.os.Build.VERSION_CODES.S
        ) {
            context.getSystemService(SmsManager::class.java)
                ?: throw IllegalStateException("SMS service is unavailable.")
        } else {
            SmsManager.getDefault()
        }
    }
}
