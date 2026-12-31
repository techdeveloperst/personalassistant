
package com.example.personalassistant.kutty.apps

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build

object AppInfoMapper {

    /**
     * Convert an installed application into a Flutter-friendly Map.
     */
    fun mapApplication(
        context: Context,
        applicationInfo: ApplicationInfo
    ): Map<String, Any?> {

        val packageManager = context.packageManager

        val packageName = applicationInfo.packageName

        val appName = packageManager
            .getApplicationLabel(applicationInfo)
            .toString()

        val packageInfo = getPackageInfo(
            packageManager,
            packageName
        )

        val launchIntent =
            packageManager.getLaunchIntentForPackage(packageName)

        val isSystemApp =
            (applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0

        val isUpdatedSystemApp =
            (applicationInfo.flags and
                    ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0

        val category = getApplicationCategory(applicationInfo)

        return mapOf(
            "appName" to appName,
            "packageName" to packageName,
            "versionName" to packageInfo?.versionName,
            "versionCode" to getVersionCode(packageInfo),
            "isSystemApp" to isSystemApp,
            "isUpdatedSystemApp" to isUpdatedSystemApp,
            "isEnabled" to applicationInfo.enabled,
            "isLaunchable" to (launchIntent != null),
            "category" to category
        )
    }

    /**
     * Map an application using its package name.
     */
    fun mapPackage(
        context: Context,
        packageName: String
    ): Map<String, Any?>? {

        return try {
            val packageManager = context.packageManager

            val applicationInfo =
                getApplicationInfo(packageManager, packageName)

            mapApplication(context, applicationInfo)

        } catch (exception: PackageManager.NameNotFoundException) {
            null
        } catch (exception: Exception) {
            null
        }
    }

    /**
     * Retrieve application information.
     */
    private fun getApplicationInfo(
        packageManager: PackageManager,
        packageName: String
    ): ApplicationInfo {

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getApplicationInfo(
                packageName,
                PackageManager.ApplicationInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getApplicationInfo(packageName, 0)
        }
    }

    /**
     * Retrieve package information.
     */
    private fun getPackageInfo(
        packageManager: PackageManager,
        packageName: String
    ): PackageInfo? {

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
        } catch (exception: Exception) {
            null
        }
    }

    /**
     * Get version code across Android versions.
     */
    private fun getVersionCode(
        packageInfo: PackageInfo?
    ): Long? {

        if (packageInfo == null) return null

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            packageInfo.versionCode.toLong()
        }
    }

    /**
     * Get Android application category.
     */
    private fun getApplicationCategory(
        applicationInfo: ApplicationInfo
    ): String {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return "uncategorized"
        }

        return when (applicationInfo.category) {
            ApplicationInfo.CATEGORY_GAME -> "game"
            ApplicationInfo.CATEGORY_AUDIO -> "audio"
            ApplicationInfo.CATEGORY_VIDEO -> "video"
            ApplicationInfo.CATEGORY_IMAGE -> "image"
            ApplicationInfo.CATEGORY_SOCIAL -> "social"
            ApplicationInfo.CATEGORY_NEWS -> "news"
            ApplicationInfo.CATEGORY_MAPS -> "maps"
            ApplicationInfo.CATEGORY_PRODUCTIVITY -> "productivity"
            else -> "uncategorized"
        }
    }
}
