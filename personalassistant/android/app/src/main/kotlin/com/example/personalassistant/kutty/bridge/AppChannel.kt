
package com.example.personalassistant.kutty.bridge

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.example.personalassistant.kutty.apps.AppLauncher
import com.example.personalassistant.kutty.apps.InstalledAppsManager

class AppChannel(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/apps"

        private const val METHOD_GET_INSTALLED_APPS =
            "getInstalledApps"

        private const val METHOD_GET_LAUNCHABLE_APPS =
            "getLaunchableApps"

        private const val METHOD_SEARCH_APPS =
            "searchApps"

        private const val METHOD_GET_APP_INFO =
            "getAppInfo"

        private const val METHOD_IS_INSTALLED =
            "isInstalled"

        private const val METHOD_IS_LAUNCHABLE =
            "isLaunchable"

        private const val METHOD_LAUNCH_APP =
            "launchApp"
    }

    /**
     * Register this channel with the Flutter engine.
     */
    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).setMethodCallHandler(this)
    }

    /**
     * Handle Flutter method calls.
     */
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        try {
            when (call.method) {

                METHOD_GET_INSTALLED_APPS -> {
                    val includeSystemApps =
                        call.argument<Boolean>("includeSystemApps") ?: true

                    val apps = InstalledAppsManager.getInstalledApps(
                        context,
                        includeSystemApps
                    )

                    result.success(apps)
                }

                METHOD_GET_LAUNCHABLE_APPS -> {
                    val includeSystemApps =
                        call.argument<Boolean>("includeSystemApps") ?: true

                    val apps = InstalledAppsManager.getLaunchableApps(
                        context,
                        includeSystemApps
                    )

                    result.success(apps)
                }

                METHOD_SEARCH_APPS -> {
                    val query =
                        call.argument<String>("query").orEmpty()

                    val includeSystemApps =
                        call.argument<Boolean>("includeSystemApps") ?: true

                    val apps = InstalledAppsManager.searchApps(
                        context,
                        query,
                        includeSystemApps
                    )

                    result.success(apps)
                }

                METHOD_GET_APP_INFO -> {
                    val packageName =
                        call.argument<String>("packageName")

                    if (packageName.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Package name is required.",
                            null
                        )
                        return
                    }

                    val app = InstalledAppsManager.getAppInfo(
                        context,
                        packageName
                    )

                    result.success(app)
                }

                METHOD_IS_INSTALLED -> {
                    val packageName =
                        call.argument<String>("packageName")

                    if (packageName.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Package name is required.",
                            null
                        )
                        return
                    }

                    result.success(
                        InstalledAppsManager.isInstalled(
                            context,
                            packageName
                        )
                    )
                }

                METHOD_IS_LAUNCHABLE -> {
                    val packageName =
                        call.argument<String>("packageName")

                    if (packageName.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Package name is required.",
                            null
                        )
                        return
                    }

                    result.success(
                        InstalledAppsManager.isLaunchable(
                            context,
                            packageName
                        )
                    )
                }

                METHOD_LAUNCH_APP -> {
                    val packageName =
                        call.argument<String>("packageName")

                    if (packageName.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Package name is required.",
                            null
                        )
                        return
                    }

                    /*
                     * This channel deliberately does not accept an
                     * approval boolean from Flutter.
                     *
                     * Approval must be checked against Kutty's local
                     * app-access database before launching.
                     *
                     * Until that repository is connected, launching
                     * is denied by default.
                     */
                    result.success(
                        mapOf(
                            "status" to "error",
                            "message" to
                                    "App approval repository is not connected. " +
                                    "Approve this application in Kutty first."
                        )
                    )
                }

                else -> result.notImplemented()
            }

        } catch (exception: SecurityException) {
            result.error(
                "PERMISSION_DENIED",
                exception.message ?: "Android permission denied.",
                null
            )

        } catch (exception: Exception) {
            result.error(
                "APP_CHANNEL_ERROR",
                exception.message ?: "Unable to process app request.",
                null
            )
        }
    }

    /**
     * Remove the handler when the channel is no longer required.
     */
    fun unregister(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).setMethodCallHandler(null)
    }
}
