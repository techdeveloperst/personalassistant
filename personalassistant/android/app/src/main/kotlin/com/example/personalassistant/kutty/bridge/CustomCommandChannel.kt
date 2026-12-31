
package com.example.personalassistant.kutty.bridge

import android.content.Context
import android.util.Log
import com.example.personalassistant.kutty.apps.AppCommandExecutor
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class CustomCommandChannel(
    context: Context,
    private val accessPolicy: AppCommandExecutor.AppAccessPolicy
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "KuttyCustomCommand"

        const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/custom_commands"

        private const val METHOD_EXECUTE = "executeCommand"
        private const val METHOD_LAUNCH = "launchApprovedApp"
        private const val METHOD_CHECK_INSTALLED = "isAppInstalled"
        private const val METHOD_CHECK_APPROVAL = "isAppApproved"
        private const val METHOD_CHECK_CAPABILITY = "isCapabilityApproved"
        private const val METHOD_GET_ACTIONS = "getSupportedActions"
    }

    private val appContext = context.applicationContext

    private val commandExecutor = AppCommandExecutor(
        context = appContext,
        accessPolicy = accessPolicy
    )

    private var methodChannel: MethodChannel? = null

    // ---------------------------------------------------------
    // REGISTER CHANNEL
    // ---------------------------------------------------------

    fun register(flutterEngine: FlutterEngine) {

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).also {
            it.setMethodCallHandler(this)
        }

        Log.d(TAG, "Custom command channel registered")
    }

    // ---------------------------------------------------------
    // HANDLE FLUTTER METHODS
    // ---------------------------------------------------------

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        try {

            when (call.method) {

                METHOD_EXECUTE -> {
                    handleExecuteCommand(call, result)
                }

                METHOD_LAUNCH -> {
                    handleLaunchApprovedApp(call, result)
                }

                METHOD_CHECK_INSTALLED -> {
                    handleCheckInstalled(call, result)
                }

                METHOD_CHECK_APPROVAL -> {
                    handleCheckApproval(call, result)
                }

                METHOD_CHECK_CAPABILITY -> {
                    handleCheckCapability(call, result)
                }

                METHOD_GET_ACTIONS -> {
                    result.success(getSupportedActions())
                }

                else -> result.notImplemented()
            }

        } catch (exception: Exception) {

            Log.e(
                TAG,
                "Custom command failed: ${call.method}",
                exception
            )

            result.error(
                "CUSTOM_COMMAND_ERROR",
                exception.message ?: "Unable to execute custom command.",
                null
            )
        }
    }

    // ---------------------------------------------------------
    // EXECUTE CUSTOM COMMAND
    // ---------------------------------------------------------

    private fun handleExecuteCommand(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val commandMap =
            call.argument<Map<String, Any?>>("command")

        if (commandMap == null) {
            result.error(
                "INVALID_COMMAND",
                "Command details are required.",
                null
            )
            return
        }

        val packageName =
            commandMap["packageName"] as? String

        val action =
            commandMap["action"] as? String

        if (packageName.isNullOrBlank() ||
            action.isNullOrBlank()
        ) {
            result.error(
                "INVALID_COMMAND",
                "packageName and action are required.",
                null
            )
            return
        }

        val command = AppCommandExecutor.AppCommand(
            packageName = packageName,
            action = action,
            commandName = commandMap["commandName"] as? String ?: "",
            uri = commandMap["uri"] as? String,
            phoneNumber = commandMap["phoneNumber"] as? String,
            message = commandMap["message"] as? String,
            mimeType = commandMap["mimeType"] as? String
        )

        val executionResult = commandExecutor.execute(command)

        result.success(executionResult.toMap())
    }

    // ---------------------------------------------------------
    // LAUNCH APPROVED APPLICATION
    // ---------------------------------------------------------

    private fun handleLaunchApprovedApp(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val packageName =
            call.argument<String>("packageName")

        if (packageName.isNullOrBlank()) {
            result.error(
                "INVALID_ARGUMENT",
                "packageName is required.",
                null
            )
            return
        }

        val executionResult =
            commandExecutor.launchApprovedApp(packageName)

        result.success(executionResult.toMap())
    }

    // ---------------------------------------------------------
    // CHECK APPLICATION INSTALLATION
    // ---------------------------------------------------------

    private fun handleCheckInstalled(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val packageName =
            call.argument<String>("packageName")

        if (packageName.isNullOrBlank()) {
            result.error(
                "INVALID_ARGUMENT",
                "packageName is required.",
                null
            )
            return
        }

        result.success(
            commandExecutor.isAppInstalled(packageName)
        )
    }

    // ---------------------------------------------------------
    // CHECK APPLICATION APPROVAL
    // ---------------------------------------------------------

    private fun handleCheckApproval(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val packageName =
            call.argument<String>("packageName")

        if (packageName.isNullOrBlank()) {
            result.error(
                "INVALID_ARGUMENT",
                "packageName is required.",
                null
            )
            return
        }

        val approved = try {
            accessPolicy.isAppApproved(packageName)
        } catch (exception: Exception) {
            Log.e(TAG, "App approval check failed", exception)
            false
        }

        result.success(approved)
    }

    // ---------------------------------------------------------
    // CHECK INDIVIDUAL CAPABILITY
    // ---------------------------------------------------------

    private fun handleCheckCapability(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        val packageName =
            call.argument<String>("packageName")

        val capability =
            call.argument<String>("capability")

        if (packageName.isNullOrBlank() ||
            capability.isNullOrBlank()
        ) {
            result.error(
                "INVALID_ARGUMENT",
                "packageName and capability are required.",
                null
            )
            return
        }

        // Capability approval alone is insufficient.
        // The parent app must also be approved.
        val approved = try {

            accessPolicy.isAppApproved(packageName) &&
                    accessPolicy.isCapabilityApproved(
                        packageName,
                        capability
                    )

        } catch (exception: Exception) {

            Log.e(TAG, "Capability check failed", exception)
            false
        }

        result.success(approved)
    }

    // ---------------------------------------------------------
    // SUPPORTED ACTIONS
    // ---------------------------------------------------------

    private fun getSupportedActions(): List<Map<String, String>> {

        return listOf(

            mapOf(
                "action" to AppCommandExecutor.ACTION_LAUNCH,
                "description" to "Launch an approved application.",
                "requiredCapability" to
                        AppCommandExecutor.CAPABILITY_LAUNCH
            ),

            mapOf(
                "action" to AppCommandExecutor.ACTION_OPEN_LINK,
                "description" to "Open a supported deep link.",
                "requiredCapability" to
                        AppCommandExecutor.CAPABILITY_OPEN_CONTENT
            ),

            mapOf(
                "action" to AppCommandExecutor.ACTION_OPEN_URL,
                "description" to "Open an HTTP or HTTPS URL.",
                "requiredCapability" to
                        AppCommandExecutor.CAPABILITY_OPEN_CONTENT
            ),

            mapOf(
                "action" to AppCommandExecutor.ACTION_DIAL,
                "description" to "Open the system phone dialer.",
                "requiredCapability" to
                        AppCommandExecutor.CAPABILITY_INTENTS
            ),

            mapOf(
                "action" to AppCommandExecutor.ACTION_SEND_MESSAGE,
                "description" to "Open the system message composer.",
                "requiredCapability" to
                        AppCommandExecutor.CAPABILITY_INTENTS
            )
        )
    }

    // ---------------------------------------------------------
    // CLEANUP
    // ---------------------------------------------------------

    fun unregister() {

        methodChannel?.setMethodCallHandler(null)
        methodChannel = null

        Log.d(TAG, "Custom command channel unregistered")
    }
}
