
package com.example.personalassistant.kutty.apps

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Log

class AppCommandExecutor(
    context: Context,
    private val accessPolicy: AppAccessPolicy
) {

    companion object {
        private const val TAG = "KuttyAppCommandExecutor"

        const val ACTION_LAUNCH = "launch"
        const val ACTION_OPEN_LINK = "open_link"
        const val ACTION_OPEN_URL = "open_url"
        const val ACTION_DIAL = "dial"
        const val ACTION_SEND_MESSAGE = "send_message"

        const val CAPABILITY_LAUNCH = "launch"
        const val CAPABILITY_OPEN_CONTENT = "open_content"
        const val CAPABILITY_INTENTS = "supported_intents"
    }

    private val appContext = context.applicationContext

    /**
     * Implement this interface using your trusted local app-access
     * repository. Do not implement approval using values supplied
     * directly by Flutter or a voice command.
     */
    interface AppAccessPolicy {

        fun isAppApproved(packageName: String): Boolean

        fun isCapabilityApproved(
            packageName: String,
            capability: String
        ): Boolean
    }

    // ---------------------------------------------------------
    // COMMAND MODEL
    // ---------------------------------------------------------

    data class AppCommand(
        val packageName: String,
        val action: String,
        val commandName: String = "",
        val uri: String? = null,
        val phoneNumber: String? = null,
        val message: String? = null,
        val mimeType: String? = null
    )

    data class ExecutionResult(
        val success: Boolean,
        val packageName: String,
        val action: String,
        val message: String,
        val requiresApproval: Boolean = false,
        val requiresCapability: Boolean = false
    ) {

        fun toMap(): Map<String, Any?> {
            return mapOf(
                "success" to success,
                "packageName" to packageName,
                "action" to action,
                "message" to message,
                "requiresApproval" to requiresApproval,
                "requiresCapability" to requiresCapability
            )
        }
    }

    // ---------------------------------------------------------
    // MAIN COMMAND EXECUTOR
    // ---------------------------------------------------------

    fun execute(command: AppCommand): ExecutionResult {

        val packageName = command.packageName.trim()
        val action = command.action.trim().lowercase()

        if (packageName.isBlank()) {
            return failure(
                packageName,
                action,
                "Application package name is required."
            )
        }

        if (!isValidPackageName(packageName)) {
            return failure(
                packageName,
                action,
                "Invalid application package name."
            )
        }

        if (!isAppInstalled(packageName)) {
            return failure(
                packageName,
                action,
                "The requested application is not installed."
            )
        }

        // Never trust an approval flag supplied by Flutter.
        if (!isAppApprovedSafely(packageName)) {
            return ExecutionResult(
                success = false,
                packageName = packageName,
                action = action,
                message = "This application has not been approved in Kutty.",
                requiresApproval = true
            )
        }

        return when (action) {

            ACTION_LAUNCH -> {
                executeLaunch(packageName)
            }

            ACTION_OPEN_LINK -> {
                executeOpenLink(command)
            }

            ACTION_OPEN_URL -> {
                executeOpenUrl(command)
            }

            ACTION_DIAL -> {
                executeDial(command)
            }

            ACTION_SEND_MESSAGE -> {
                executeSendMessage(command)
            }

            else -> {
                failure(
                    packageName,
                    action,
                    "Unsupported command action."
                )
            }
        }
    }

    // ---------------------------------------------------------
    // LAUNCH APPROVED APPLICATION
    // ---------------------------------------------------------

    fun launchApprovedApp(
        packageName: String
    ): ExecutionResult {

        return execute(
            AppCommand(
                packageName = packageName,
                action = ACTION_LAUNCH
            )
        )
    }

    private fun executeLaunch(
        packageName: String
    ): ExecutionResult {

        if (!hasCapability(packageName, CAPABILITY_LAUNCH)) {
            return capabilityDenied(
                packageName,
                ACTION_LAUNCH,
                CAPABILITY_LAUNCH
            )
        }

        return try {

            val launchIntent =
                appContext.packageManager.getLaunchIntentForPackage(
                    packageName
                ) ?: return failure(
                    packageName,
                    ACTION_LAUNCH,
                    "This application does not provide a launch activity."
                )

            launchIntent.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            appContext.startActivity(launchIntent)

            success(
                packageName,
                ACTION_LAUNCH,
                "Application launched successfully."
            )

        } catch (exception: SecurityException) {

            Log.e(TAG, "Launch permission denied", exception)

            failure(
                packageName,
                ACTION_LAUNCH,
                "Android denied permission to launch this application."
            )

        } catch (exception: ActivityNotFoundException) {

            failure(
                packageName,
                ACTION_LAUNCH,
                "Application launch activity was not found."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Application launch failed", exception)

            failure(
                packageName,
                ACTION_LAUNCH,
                "Unable to launch application."
            )
        }
    }

    // ---------------------------------------------------------
    // OPEN APP DEEP LINK
    // ---------------------------------------------------------

    private fun executeOpenLink(
        command: AppCommand
    ): ExecutionResult {

        val packageName = command.packageName

        if (!hasCapability(packageName, CAPABILITY_OPEN_CONTENT)) {
            return capabilityDenied(
                packageName,
                ACTION_OPEN_LINK,
                CAPABILITY_OPEN_CONTENT
            )
        }

        val rawUri = command.uri?.trim().orEmpty()

        if (rawUri.isBlank()) {
            return failure(
                packageName,
                ACTION_OPEN_LINK,
                "A deep link is required."
            )
        }

        val uri = parseSafeUri(rawUri)
            ?: return failure(
                packageName,
                ACTION_OPEN_LINK,
                "Invalid or unsupported deep link."
            )

        return try {

            val intent = Intent(Intent.ACTION_VIEW, uri).apply {

                setPackage(packageName)

                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (!canHandleIntent(intent)) {
                return failure(
                    packageName,
                    ACTION_OPEN_LINK,
                    "The application does not support this deep link."
                )
            }

            appContext.startActivity(intent)

            success(
                packageName,
                ACTION_OPEN_LINK,
                "Deep link opened successfully."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open deep link", exception)

            failure(
                packageName,
                ACTION_OPEN_LINK,
                "Unable to open the requested content."
            )
        }
    }

    // ---------------------------------------------------------
    // OPEN URL IN APPROVED APPLICATION
    // ---------------------------------------------------------

    private fun executeOpenUrl(
        command: AppCommand
    ): ExecutionResult {

        val packageName = command.packageName

        if (!hasCapability(packageName, CAPABILITY_OPEN_CONTENT)) {
            return capabilityDenied(
                packageName,
                ACTION_OPEN_URL,
                CAPABILITY_OPEN_CONTENT
            )
        }

        val rawUrl = command.uri?.trim().orEmpty()

        if (rawUrl.isBlank()) {
            return failure(
                packageName,
                ACTION_OPEN_URL,
                "URL is required."
            )
        }

        val uri = parseSafeUri(rawUrl)
            ?: return failure(
                packageName,
                ACTION_OPEN_URL,
                "Only valid HTTP and HTTPS URLs are supported."
            )

        if (uri.scheme != "http" && uri.scheme != "https") {
            return failure(
                packageName,
                ACTION_OPEN_URL,
                "Only HTTP and HTTPS URLs are allowed."
            )
        }

        return try {

            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                setPackage(packageName)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            if (!canHandleIntent(intent)) {
                return failure(
                    packageName,
                    ACTION_OPEN_URL,
                    "This application cannot open the requested URL."
                )
            }

            appContext.startActivity(intent)

            success(
                packageName,
                ACTION_OPEN_URL,
                "URL opened successfully."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open URL", exception)

            failure(
                packageName,
                ACTION_OPEN_URL,
                "Unable to open the URL."
            )
        }
    }

    // ---------------------------------------------------------
    // OPEN PHONE DIALER
    // ---------------------------------------------------------

    private fun executeDial(
        command: AppCommand
    ): ExecutionResult {

        val packageName = command.packageName

        if (!hasCapability(packageName, CAPABILITY_INTENTS)) {
            return capabilityDenied(
                packageName,
                ACTION_DIAL,
                CAPABILITY_INTENTS
            )
        }

        val phoneNumber = command.phoneNumber?.trim().orEmpty()

        if (!isValidPhoneNumber(phoneNumber)) {
            return failure(
                packageName,
                ACTION_DIAL,
                "A valid phone number is required."
            )
        }

        return try {

            val intent = Intent(
                Intent.ACTION_DIAL,
                Uri.fromParts("tel", phoneNumber, null)
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // Dialing is handled by the system dialer.
            // Do not force it into an unrelated target application.
            appContext.startActivity(intent)

            success(
                packageName,
                ACTION_DIAL,
                "Phone dialer opened. Confirm the call on your device."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open dialer", exception)

            failure(
                packageName,
                ACTION_DIAL,
                "Unable to open the phone dialer."
            )
        }
    }

    // ---------------------------------------------------------
    // OPEN MESSAGE COMPOSER
    // ---------------------------------------------------------

    private fun executeSendMessage(
        command: AppCommand
    ): ExecutionResult {

        val packageName = command.packageName

        if (!hasCapability(packageName, CAPABILITY_INTENTS)) {
            return capabilityDenied(
                packageName,
                ACTION_SEND_MESSAGE,
                CAPABILITY_INTENTS
            )
        }

        val phoneNumber = command.phoneNumber?.trim().orEmpty()
        val message = command.message?.trim().orEmpty()

        if (!isValidPhoneNumber(phoneNumber)) {
            return failure(
                packageName,
                ACTION_SEND_MESSAGE,
                "A valid phone number is required."
            )
        }

        if (message.isBlank()) {
            return failure(
                packageName,
                ACTION_SEND_MESSAGE,
                "Message text cannot be empty."
            )
        }

        return try {

            val uri = Uri.fromParts(
                "smsto",
                phoneNumber,
                null
            )

            val intent = Intent(
                Intent.ACTION_SENDTO,
                uri
            ).apply {

                putExtra("sms_body", message)

                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // Open the system messaging composer.
            // The user reviews and sends the message.
            appContext.startActivity(intent)

            success(
                packageName,
                ACTION_SEND_MESSAGE,
                "Message composer opened. Review and send the message."
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to open message composer", exception)

            failure(
                packageName,
                ACTION_SEND_MESSAGE,
                "Unable to open the messaging application."
            )
        }
    }

    // ---------------------------------------------------------
    // CHECK APPLICATION APPROVAL
    // ---------------------------------------------------------

    private fun isAppApprovedSafely(
        packageName: String
    ): Boolean {

        return try {
            accessPolicy.isAppApproved(packageName)
        } catch (exception: Exception) {
            Log.e(TAG, "App approval check failed", exception)
            false
        }
    }

    private fun hasCapability(
        packageName: String,
        capability: String
    ): Boolean {

        return try {

            accessPolicy.isCapabilityApproved(
                packageName,
                capability
            )

        } catch (exception: Exception) {

            Log.e(TAG, "Capability check failed", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // INSTALLED APPLICATION CHECK
    // ---------------------------------------------------------

    fun isAppInstalled(packageName: String): Boolean {

        if (!isValidPackageName(packageName)) {
            return false
        }

        return try {

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {

                appContext.packageManager.getApplicationInfo(
                    packageName,
                    PackageManager.ApplicationInfoFlags.of(0)
                )

            } else {

                @Suppress("DEPRECATION")
                appContext.packageManager.getApplicationInfo(
                    packageName,
                    0
                )
            }

            true

        } catch (exception: PackageManager.NameNotFoundException) {

            false

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to check application installation", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // INTENT VALIDATION
    // ---------------------------------------------------------

    private fun canHandleIntent(intent: Intent): Boolean {

        return try {

            val resolveInfo =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {

                    appContext.packageManager.resolveActivity(
                        intent,
                        PackageManager.ResolveInfoFlags.of(0)
                    )

                } else {

                    @Suppress("DEPRECATION")
                    appContext.packageManager.resolveActivity(
                        intent,
                        0
                    )
                }

            resolveInfo != null

        } catch (exception: Exception) {

            Log.e(TAG, "Unable to resolve intent", exception)
            false
        }
    }

    // ---------------------------------------------------------
    // URI VALIDATION
    // ---------------------------------------------------------

    private fun parseSafeUri(rawValue: String): Uri? {

        return try {

            val uri = Uri.parse(rawValue)

            val scheme = uri.scheme?.lowercase()

            if (scheme !in setOf("http", "https", "content")) {
                return null
            }

            if (scheme == "http" || scheme == "https") {
                if (uri.host.isNullOrBlank()) {
                    return null
                }
            }

            uri

        } catch (exception: Exception) {

            null
        }
    }

    // ---------------------------------------------------------
    // PHONE NUMBER VALIDATION
    // ---------------------------------------------------------

    private fun isValidPhoneNumber(number: String): Boolean {

        if (number.isBlank() || number.length > 25) {
            return false
        }

        return number.matches(
            Regex("""^\+?[0-9][0-9\s().-]{3,24}$""")
        )
    }

    // ---------------------------------------------------------
    // PACKAGE NAME VALIDATION
    // ---------------------------------------------------------

    private fun isValidPackageName(
        packageName: String
    ): Boolean {

        return packageName.matches(
            Regex("""^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$""")
        )
    }

    // ---------------------------------------------------------
    // RESULT HELPERS
    // ---------------------------------------------------------

    private fun success(
        packageName: String,
        action: String,
        message: String
    ): ExecutionResult {

        return ExecutionResult(
            success = true,
            packageName = packageName,
            action = action,
            message = message
        )
    }

    private fun failure(
        packageName: String,
        action: String,
        message: String
    ): ExecutionResult {

        return ExecutionResult(
            success = false,
            packageName = packageName,
            action = action,
            message = message
        )
    }

    private fun capabilityDenied(
        packageName: String,
        action: String,
        capability: String
    ): ExecutionResult {

        return ExecutionResult(
            success = false,
            packageName = packageName,
            action = action,
            message = "The '$capability' capability has not been approved for this application.",
            requiresCapability = true
        )
    }
}
