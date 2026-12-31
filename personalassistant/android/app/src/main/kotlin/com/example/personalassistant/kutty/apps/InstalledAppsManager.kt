
package com.example.personalassistant.kutty.apps

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build

object InstalledAppsManager {

    /**
     * Get all visible, installed applications.
     *
     * System applications are included by default.
     */
    fun getInstalledApps(
        context: Context,
        includeSystemApps: Boolean = true
    ): List<Map<String, Any?>> {

        val packageManager = context.packageManager

        return try {
            val applications = getInstalledApplications(packageManager)

            applications
                .filter { applicationInfo ->
                    applicationInfo.enabled &&
                            (includeSystemApps || !isSystemApp(applicationInfo))
                }
                .mapNotNull { applicationInfo ->
                    try {
                        AppInfoMapper.mapApplication(
                            context,
                            applicationInfo
                        )
                    } catch (exception: Exception) {
                        null
                    }
                }
                .sortedBy {
                    it["appName"]?.toString()?.lowercase() ?: ""
                }

        } catch (exception: Exception) {
            emptyList()
        }
    }

    /**
     * Get only applications that have a launch activity.
     */
    fun getLaunchableApps(
        context: Context,
        includeSystemApps: Boolean = true
    ): List<Map<String, Any?>> {

        return getInstalledApps(
            context,
            includeSystemApps
        ).filter { application ->
            application["isLaunchable"] == true
        }
    }

    /**
     * Search installed applications by name or package.
     */
    fun searchApps(
        context: Context,
        query: String,
        includeSystemApps: Boolean = true
    ): List<Map<String, Any?>> {

        if (query.isBlank()) return emptyList()

        val searchQuery = query.trim().lowercase()

        return getInstalledApps(
            context,
            includeSystemApps
        ).filter { application ->

            val appName =
                application["appName"]?.toString()?.lowercase() ?: ""

            val packageName =
                application["packageName"]?.toString()?.lowercase() ?: ""

            appName.contains(searchQuery) ||
                    packageName.contains(searchQuery)
        }
    }

    /**
     * Get information about one installed application.
     */
    fun getAppInfo(
        context: Context,
        packageName: String
    ): Map<String, Any?>? {

        if (packageName.isBlank()) return null

        return AppInfoMapper.mapPackage(
            context,
            packageName
        )
    }

    /**
     * Check whether an application is installed.
     */
    fun isInstalled(
        context: Context,
        packageName: String
    ): Boolean {

        if (packageName.isBlank()) return false

        return AppLauncher.isAppInstalled(
            context,
            packageName
        )
    }

    /**
     * Check whether an application can be launched.
     */
    fun isLaunchable(
        context: Context,
        packageName: String
    ): Boolean {

        if (packageName.isBlank()) return false

        return AppLauncher.canLaunchApp(
            context,
            packageName
        )
    }

    /**
     * Get all visible installed applications from Android.
     */
    private fun getInstalledApplications(
        packageManager: PackageManager
    ): List<ApplicationInfo> {

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {

            packageManager.getInstalledApplications(
                PackageManager.ApplicationInfoFlags.of(0)
            )

        } else {

            @Suppress("DEPRECATION")
            packageManager.getInstalledApplications(0)
        }
    }

    /**
     * Identify system applications.
     */
    private fun isSystemApp(
        applicationInfo: ApplicationInfo
    ): Boolean {

        return (applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0 ||
                (applicationInfo.flags and
                        ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
    }

    /**
     * Get applications grouped by category.
     */
    fun getAppsByCategory(
        context: Context,
        category: String,
        includeSystemApps: Boolean = true
    ): List<Map<String, Any?>> {

        if (category.isBlank()) return emptyList()

        return getInstalledApps(
            context,
            includeSystemApps
        ).filter { application ->

            application["category"]?.toString()
                ?.equals(category, ignoreCase = true) == true
        }
    }
}
