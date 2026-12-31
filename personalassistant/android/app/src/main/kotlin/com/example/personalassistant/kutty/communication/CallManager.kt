
package com.example.personalassistant.kutty.communication

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat

class CallManager(
    private val context: Context
) {

    companion object {
        private const val MIN_PHONE_LENGTH = 3
        private const val MAX_PHONE_LENGTH = 20
    }

    /**
     * Check whether the phone supports calling.
     */
    fun isCallingSupported(): Boolean {
        return context.packageManager.hasSystemFeature(
            PackageManager.FEATURE_TELEPHONY
        )
    }

    /**
     * Check CALL_PHONE permission.
     */
    fun hasCallPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.CALL_PHONE
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Check whether the device is currently in a call.
     */
    fun isInCall(): Boolean {
        return try {
            val telephonyManager =
                context.getSystemService(Context.TELEPHONY_SERVICE)
                        as? TelephonyManager

            telephonyManager?.callState ==
                    TelephonyManager.CALL_STATE_OFFHOOK
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Validate a phone number.
     */
    private fun validatePhoneNumber(
        phoneNumber: String
    ): String? {

        val number = phoneNumber.trim()

        if (number.isBlank()) {
            return "Phone number cannot be empty."
        }

        val normalized = number.replace(
            Regex("[\\s().-]"),
            ""
        )

        if (!normalized.matches(Regex("^\\+?[0-9]+$"))) {
            return "Please enter a valid phone number."
        }

        val digits = normalized.count { it.isDigit() }

        if (
            digits < MIN_PHONE_LENGTH ||
            digits > MAX_PHONE_LENGTH
        ) {
            return "Phone number length is invalid."
        }

        return null
    }

    /**
     * Open the Android dialer with a phone number.
     *
     * Does not require CALL_PHONE permission.
     * The user must press the call button.
     */
    fun openDialer(
        phoneNumber: String
    ): Map<String, Any?> {

        val validationError = validatePhoneNumber(phoneNumber)

        if (validationError != null) {
            return errorResult(validationError)
        }

        if (!isCallingSupported()) {
            return errorResult(
                "Calling is not supported on this device."
            )
        }

        return try {
            val intent = Intent(
                Intent.ACTION_DIAL,
                Uri.fromParts("tel", phoneNumber.trim(), null)
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)

            mapOf(
                "success" to true,
                "action" to "dial",
                "phoneNumber" to phoneNumber,
                "message" to "Phone dialer opened. Confirm the call on your phone."
            )

        } catch (exception: Exception) {
            errorResult(
                exception.message ?: "Unable to open phone dialer."
            )
        }
    }

    /**
     * Make a direct phone call.
     *
     * Requires CALL_PHONE permission.
     * Call this only after the user has explicitly confirmed
     * the recipient and enabled direct calling in Kutty.
     */
    fun makeDirectCall(
        phoneNumber: String,
        userConfirmed: Boolean
    ): Map<String, Any?> {

        val validationError = validatePhoneNumber(phoneNumber)

        if (validationError != null) {
            return errorResult(validationError)
        }

        if (!userConfirmed) {
            return errorResult(
                "Please confirm the phone number before calling."
            )
        }

        if (!isCallingSupported()) {
            return errorResult(
                "Calling is not supported on this device."
            )
        }

        if (!hasCallPermission()) {
            return mapOf(
                "success" to false,
                "permissionRequired" to true,
                "permission" to Manifest.permission.CALL_PHONE,
                "message" to "Kutty needs phone permission to make direct calls."
            )
        }

        return try {
            val intent = Intent(
                Intent.ACTION_CALL,
                Uri.fromParts("tel", phoneNumber.trim(), null)
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)

            mapOf(
                "success" to true,
                "action" to "call",
                "phoneNumber" to phoneNumber,
                "message" to "Call request initiated."
            )

        } catch (exception: SecurityException) {
            errorResult(
                "Phone permission was denied."
            )

        } catch (exception: Exception) {
            errorResult(
                exception.message ?: "Unable to make the call."
            )
        }
    }

    /**
     * Call a contact after its number has been retrieved.
     */
    fun callContact(
        contactName: String,
        phoneNumber: String,
        userConfirmed: Boolean,
        directCallEnabled: Boolean
    ): Map<String, Any?> {

        if (contactName.isBlank()) {
            return errorResult("Contact name is required.")
        }

        if (!userConfirmed) {
            return mapOf(
                "success" to false,
                "confirmationRequired" to true,
                "contactName" to contactName,
                "phoneNumber" to phoneNumber,
                "message" to "Please confirm this contact and number before calling."
            )
        }

        return if (directCallEnabled) {
            makeDirectCall(
                phoneNumber = phoneNumber,
                userConfirmed = true
            )
        } else {
            openDialer(phoneNumber)
        }
    }

    /**
     * Return a standard error response.
     */
    private fun errorResult(
        message: String
    ): Map<String, Any?> {

        return mapOf(
            "success" to false,
            "message" to message
        )
    }
}
