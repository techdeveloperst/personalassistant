
package com.example.personalassistant.kutty.apps

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

object AppLauncher {

    private const val STATUS_SUCCESS = "success"
    private const val STATUS_ERROR = "error"

    /**
     * Launch an application only after checking user approval.
     *
     * Approval must come from Kutty's local app-access database.
     */
    fun launchApp(
        context: Context,
        packageName: String,
        isApproved: Boolean
    ): Map<String, Any?> {

        if (packageName.isBlank()) {
            return errorResult("Package name cannot be empty.")
        }

        if (!isApproved) {
            return errorResult(
                "This application has not been approved in Kutty."
            )
        }

        return try {
            val packageManager = context.packageManager

            val launchIntent =
                packageManager.getLaunchIntentForPackage(packageName)

            if (launchIntent == null) {
                return errorResult(
                    "This application cannot be launched."
                )
            }

            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

            context.startActivity(launchIntent)

            mapOf(
                "status" to STATUS_SUCCESS,
                "packageName" to packageName,
                "message" to "Application opened successfully."
            )

        } catch (exception: ActivityNotFoundException) {
            errorResult("Application activity was not found.")

        } catch (exception: SecurityException) {
            errorResult("Kutty does not have permission to open this application.")

        } catch (exception: Exception) {
            errorResult(
                exception.message ?: "Unable to open application."
            )
        }
    }

    /**
     * Check whether an application is installed.
     */
    fun isAppInstalled(
        context: Context,
        packageName: String
    ): Boolean {

        if (packageName.isBlank()) return false

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getApplicationInfo(
                    packageName,
                    PackageManager.ApplicationInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getApplicationInfo(
                    packageName,
                    0
                )
            }

            true

        } catch (exception: PackageManager.NameNotFoundException) {
            false

        } catch (exception: Exception) {
            false
        }
    }

    /**
     * Check whether an application has a launch activity.
     */
    fun canLaunchApp(
        context: Context,
        packageName: String
    ): Boolean {

        if (packageName.isBlank()) return false

        return try {
            context.packageManager
                .getLaunchIntentForPackage(packageName) != null

        } catch (exception: Exception) {
            false
        }
    }

    /**
     * Create a standard error response.
     */
    private fun errorResult(
        message: String
    ): Map<String, Any?> {

        return mapOf(
            "status" to STATUS_ERROR,
            "message" to message
        )
    }
}
