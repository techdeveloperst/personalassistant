
package com.example.personalassistant.kutty.communication

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.telephony.SmsManager as AndroidSmsManager
import android.telephony.SubscriptionManager
import android.util.Log
import androidx.core.content.ContextCompat

class SmsManager(context: Context) {

    companion object {
        private const val TAG = "KuttySmsManager"

        const val RESULT_SUCCESS = "success"
        const val RESULT_PERMISSION_REQUIRED = "permission_required"
        const val RESULT_CONFIRMATION_REQUIRED = "confirmation_required"
        const val RESULT_INVALID_NUMBER = "invalid_number"
        const val RESULT_FAILED = "failed"
    }

    private val appContext = context.applicationContext

    data class SmsResult(
        val success: Boolean,
        val status: String,
        val message: String,
        val phoneNumber: String? = null,
        val requiresPermission: Boolean = false,
        val requiresConfirmation: Boolean = false
    ) {
        fun toMap(): Map<String, Any?> {
            return mapOf(
                "success" to success,
                "status" to status,
                "message" to message,
                "phoneNumber" to phoneNumber,
                "requiresPermission" to requiresPermission,
                "requiresConfirmation" to requiresConfirmation
            )
        }
    }

    // ---------------------------------------------------------
    // SMS PERMISSION
    // ---------------------------------------------------------

    fun hasSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------
    // PHONE NUMBER VALIDATION
    // ---------------------------------------------------------

    fun isValidPhoneNumber(phoneNumber: String): Boolean {

        val number = phoneNumber.trim()

        if (number.isBlank() || number.length > 25) {
            return false
        }

        return number.matches(
            Regex("""^\+?[0-9][0-9\s().-]{3,24}$""")
        )
    }

    private fun normalizePhoneNumber(phoneNumber: String): String {
        return phoneNumber.trim().replace(Regex("""[\s().-]"""), "")
    }

    // ---------------------------------------------------------
    // MESSAGE VALIDATION
    // ---------------------------------------------------------

    private fun isValidMessage(message: String): Boolean {
        return message.isNotBlank() && message.length <= 10000
    }

    // ---------------------------------------------------------
    // OPEN MESSAGE COMPOSER
    // ---------------------------------------------------------

    /**
     * Opens the user's messaging application.
     *
     * The user must review and send the message.
     * SEND_SMS permission is not required for this operation.
     */
    fun openMessageComposer(
        phoneNumber: String,
        message: String
    ): SmsResult {

        if (!isValidPhoneNumber(phoneNumber)) {
            return failure(
                RESULT_INVALID_NUMBER,
                "Please provide a valid phone number.",
                phoneNumber
            )
        }

        if (!isValidMessage(message)) {
            return failure(
                RESULT_FAILED,
                "Message cannot be empty or exceed 10,000 characters.",
                phoneNumber
            )
        }

        return try {

            val normalizedNumber =
                normalizePhoneNumber(phoneNumber)

            val intent = Intent(
                Intent.ACTION_SENDTO,
                Uri.fromParts("smsto", normalizedNumber, null)
            ).apply {
                putExtra("sms_body", message)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            appContext.startActivity(intent)

            SmsResult(
                success = true,
                status = RESULT_SUCCESS,
                message = "Message composer opened. Review and send the message.",
                phoneNumber = normalizedNumber
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open message composer", exception)

            failure(
                RESULT_FAILED,
                "Unable to open the messaging application.",
                phoneNumber
            )
        }
    }

    // ---------------------------------------------------------
    // SEND DIRECT SMS
    // ---------------------------------------------------------

    /**
     * Sends SMS directly.
     *
     * Call this only after displaying a confirmation screen
     * showing the recipient and complete message.
     *
     * userConfirmed must represent an explicit user action.
     */
    fun sendSms(
        phoneNumber: String,
        message: String,
        userConfirmed: Boolean
    ): SmsResult {

        if (!isValidPhoneNumber(phoneNumber)) {
            return failure(
                RESULT_INVALID_NUMBER,
                "Please provide a valid phone number.",
                phoneNumber
            )
        }

        if (!isValidMessage(message)) {
            return failure(
                RESULT_FAILED,
                "Message cannot be empty or exceed 10,000 characters.",
                phoneNumber
            )
        }

        if (!userConfirmed) {
            return SmsResult(
                success = false,
                status = RESULT_CONFIRMATION_REQUIRED,
                message = "Please confirm before sending this SMS.",
                phoneNumber = phoneNumber,
                requiresConfirmation = true
            )
        }

        if (!hasSmsPermission()) {
            return SmsResult(
                success = false,
                status = RESULT_PERMISSION_REQUIRED,
                message = "SMS permission is required to send messages.",
                phoneNumber = phoneNumber,
                requiresPermission = true
            )
        }

        return try {

            val manager = getAndroidSmsManager()
                ?: return failure(
                    RESULT_FAILED,
                    "SMS service is unavailable on this device.",
                    phoneNumber
                )

            val normalizedNumber =
                normalizePhoneNumber(phoneNumber)

            val parts = manager.divideMessage(message)

            if (parts.isNullOrEmpty()) {
                return failure(
                    RESULT_FAILED,
                    "Unable to prepare SMS message.",
                    phoneNumber
                )
            }

            if (parts.size == 1) {

                manager.sendTextMessage(
                    normalizedNumber,
                    null,
                    parts[0],
                    null,
                    null
                )

            } else {

                manager.sendMultipartTextMessage(
                    normalizedNumber,
                    null,
                    parts,
                    null,
                    null
                )
            }

            Log.d(TAG, "SMS submission requested")

            SmsResult(
                success = true,
                status = RESULT_SUCCESS,
                message = "SMS submitted to Android's messaging service. Delivery is not yet confirmed.",
                phoneNumber = normalizedNumber
            )

        } catch (exception: SecurityException) {

            Log.e(TAG, "SMS permission denied", exception)

            SmsResult(
                success = false,
                status = RESULT_PERMISSION_REQUIRED,
                message = "Android denied SMS permission.",
                phoneNumber = phoneNumber,
                requiresPermission = true
            )

        } catch (exception: UnsupportedOperationException) {

            Log.e(TAG, "SMS is not supported", exception)

            failure(
                RESULT_FAILED,
                "Direct SMS sending is not supported on this device.",
                phoneNumber
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to send SMS", exception)

            failure(
                RESULT_FAILED,
                "Unable to submit SMS: ${exception.message ?: "Unknown error"}",
                phoneNumber
            )
        }
    }

    // ---------------------------------------------------------
    // GET ANDROID SMS MANAGER
    // ---------------------------------------------------------

    private fun getAndroidSmsManager(): AndroidSmsManager? {

        return try {

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {

                val subscriptionId =
                    SubscriptionManager.getDefaultSmsSubscriptionId()

                if (subscriptionId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {

                    appContext.getSystemService(
                        AndroidSmsManager::class.java
                    )?.createForSubscriptionId(subscriptionId)

                } else {

                    appContext.getSystemService(
                        AndroidSmsManager::class.java
                    )
                }

            } else {

                @Suppress("DEPRECATION")
                AndroidSmsManager.getDefault()

            }

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to obtain SMS manager", exception)
            null
        }
    }

    // ---------------------------------------------------------
    // OPEN SMS CONVERSATION
    // ---------------------------------------------------------

    fun openConversation(phoneNumber: String): SmsResult {

        if (!isValidPhoneNumber(phoneNumber)) {
            return failure(
                RESULT_INVALID_NUMBER,
                "Please provide a valid phone number.",
                phoneNumber
            )
        }

        return try {

            val intent = Intent(
                Intent.ACTION_VIEW,
                Uri.fromParts(
                    "sms",
                    normalizePhoneNumber(phoneNumber),
                    null
                )
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            appContext.startActivity(intent)

            SmsResult(
                success = true,
                status = RESULT_SUCCESS,
                message = "Message conversation opened.",
                phoneNumber = phoneNumber
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open conversation", exception)

            failure(
                RESULT_FAILED,
                "Unable to open message conversation.",
                phoneNumber
            )
        }
    }

    // ---------------------------------------------------------
    // SMS STATUS
    // ---------------------------------------------------------

    fun getSmsStatus(): Map<String, Any?> {

        val telephonySupported =
            appContext.packageManager.hasSystemFeature(
                PackageManager.FEATURE_TELEPHONY
            )

        return mapOf(
            "smsPermissionGranted" to hasSmsPermission(),
            "telephonySupported" to telephonySupported,
            "directSmsAvailable" to (
                    telephonySupported && hasSmsPermission()
                    )
        )
    }

    // ---------------------------------------------------------
    // RESULT HELPER
    // ---------------------------------------------------------

    private fun failure(
        status: String,
        message: String,
        phoneNumber: String? = null
    ): SmsResult {

        return SmsResult(
            success = false,
            status = status,
            message = message,
            phoneNumber = phoneNumber
        )
    }
}
