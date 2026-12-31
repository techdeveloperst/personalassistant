
package com.example.personalassistant.kutty.apps

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

class AppCapabilityManager(context: Context) {

    companion object {
        private const val TAG = "KuttyAppCapability"

        private const val PREFS_NAME =
            "kutty_app_capabilities"

        private const val KEY_CAPABILITIES =
            "capability_records"

        const val CAPABILITY_LAUNCH = "launch"
        const val CAPABILITY_OPEN_CONTENT = "open_content"
        const val CAPABILITY_INTENTS = "supported_intents"
        const val CAPABILITY_NOTIFICATION_READ = "notification_read"

        val SUPPORTED_CAPABILITIES = setOf(
            CAPABILITY_LAUNCH,
            CAPABILITY_OPEN_CONTENT,
            CAPABILITY_INTENTS,
            CAPABILITY_NOTIFICATION_READ
        )
    }

    private val preferences: SharedPreferences =
        context.applicationContext.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE
        )

    private val lock = Any()

    data class CapabilityRecord(
        val packageName: String,
        val capability: String,
        val enabled: Boolean,
        val updatedAt: Long
    ) {
        fun toMap(): Map<String, Any> {
            return mapOf(
                "packageName" to packageName,
                "capability" to capability,
                "enabled" to enabled,
                "updatedAt" to updatedAt
            )
        }
    }

    data class CapabilityResult(
        val success: Boolean,
        val packageName: String,
        val capability: String,
        val enabled: Boolean,
        val message: String
    ) {
        fun toMap(): Map<String, Any> {
            return mapOf(
                "success" to success,
                "packageName" to packageName,
                "capability" to capability,
                "enabled" to enabled,
                "message" to message
            )
        }
    }

    // ---------------------------------------------------------
    // PACKAGE VALIDATION
    // ---------------------------------------------------------

    private fun isValidPackageName(packageName: String): Boolean {
        return packageName.matches(
            Regex(
                """^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$"""
            )
        )
    }

    private fun isValidCapability(capability: String): Boolean {
        return capability in SUPPORTED_CAPABILITIES
    }

    // ---------------------------------------------------------
    // STORAGE
    // ---------------------------------------------------------

    private fun readRecords(): MutableMap<String, CapabilityRecord> {
        val result = mutableMapOf<String, CapabilityRecord>()

        return try {
            val raw = preferences.getString(KEY_CAPABILITIES, null)
                ?: return result

            val array = JSONArray(raw)

            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue

                val packageName =
                    item.optString("packageName").trim()

                val capability =
                    item.optString("capability").trim()

                if (!isValidPackageName(packageName) ||
                    !isValidCapability(capability)
                ) {
                    continue
                }

                val record = CapabilityRecord(
                    packageName = packageName,
                    capability = capability,
                    enabled = item.optBoolean("enabled", false),
                    updatedAt = item.optLong("updatedAt", 0L)
                )

                result[getRecordKey(packageName, capability)] = record
            }

            result

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to read capability records", exception)
            result
        }
    }

    private fun saveRecords(
        records: Map<String, CapabilityRecord>
    ): Boolean {

        return try {
            val array = JSONArray()

            records.values.forEach { record ->
                array.put(
                    JSONObject().apply {
                        put("packageName", record.packageName)
                        put("capability", record.capability)
                        put("enabled", record.enabled)
                        put("updatedAt", record.updatedAt)
                    }
                )
            }

            preferences.edit()
                .putString(KEY_CAPABILITIES, array.toString())
                .commit()

        } catch (exception: Exception) {
            Log.e(TAG, "Unable to save capability records", exception)
            false
        }
    }

    private fun getRecordKey(
        packageName: String,
        capability: String
    ): String {
        return "$packageName::$capability"
    }

    // ---------------------------------------------------------
    // SET CAPABILITY
    // ---------------------------------------------------------

    /**
     * Stores the user's decision for one capability.
     *
     * Call this only after verifying that the app itself is approved.
     * Notification reading also requires Android notification access.
     */
    fun setCapability(
        packageName: String,
        capability: String,
        enabled: Boolean
    ): CapabilityResult {

        val normalizedPackage = packageName.trim()
        val normalizedCapability = capability.trim()

        if (!isValidPackageName(normalizedPackage)) {
            return result(
                false,
                normalizedPackage,
                normalizedCapability,
                false,
                "Invalid package name."
            )
        }

        if (!isValidCapability(normalizedCapability)) {
            return result(
                false,
                normalizedPackage,
                normalizedCapability,
                false,
                "Unsupported capability."
            )
        }

        synchronized(lock) {

            val records = readRecords()
            val key = getRecordKey(
                normalizedPackage,
                normalizedCapability
            )

            val record = CapabilityRecord(
                packageName = normalizedPackage,
                capability = normalizedCapability,
                enabled = enabled,
                updatedAt = System.currentTimeMillis()
            )

            records[key] = record

            val saved = saveRecords(records)

            return result(
                success = saved,
                packageName = normalizedPackage,
                capability = normalizedCapability,
                enabled = if (saved) enabled else false,
                message = if (saved) {
                    if (enabled) {
                        "Capability enabled."
                    } else {
                        "Capability disabled."
                    }
                } else {
                    "Unable to save capability."
                }
            )
        }
    }

    // ---------------------------------------------------------
    // CHECK CAPABILITY
    // ---------------------------------------------------------

    fun isCapabilityEnabled(
        packageName: String,
        capability: String
    ): Boolean {

        if (!isValidPackageName(packageName) ||
            !isValidCapability(capability)
        ) {
            return false
        }

        synchronized(lock) {
            return readRecords()[
                getRecordKey(packageName, capability)
            ]?.enabled == true
        }
    }

    // ---------------------------------------------------------
    // GET CAPABILITY RECORD
    // ---------------------------------------------------------

    fun getCapability(
        packageName: String,
        capability: String
    ): CapabilityRecord? {

        if (!isValidPackageName(packageName) ||
            !isValidCapability(capability)
        ) {
            return null
        }

        synchronized(lock) {
            return readRecords()[
                getRecordKey(packageName, capability)
            ]
        }
    }

    // ---------------------------------------------------------
    // GET ALL CAPABILITIES FOR AN APP
    // ---------------------------------------------------------

    fun getAppCapabilities(
        packageName: String
    ): List<CapabilityRecord> {

        if (!isValidPackageName(packageName)) {
            return emptyList()
        }

        synchronized(lock) {
            return readRecords()
                .values
                .filter { it.packageName == packageName }
                .sortedBy { it.capability }
        }
    }

    // ---------------------------------------------------------
    // GET ENABLED CAPABILITIES
    // ---------------------------------------------------------

    fun getEnabledCapabilities(
        packageName: String
    ): List<String> {

        return getAppCapabilities(packageName)
            .filter { it.enabled }
            .map { it.capability }
    }

    // ---------------------------------------------------------
    // DISABLE ONE CAPABILITY
    // ---------------------------------------------------------

    fun revokeCapability(
        packageName: String,
        capability: String
    ): CapabilityResult {

        return setCapability(
            packageName,
            capability,
            false
        )
    }

    // ---------------------------------------------------------
    // REVOKE ALL CAPABILITIES FOR AN APP
    // ---------------------------------------------------------

    fun revokeAllCapabilities(packageName: String): Boolean {

        if (!isValidPackageName(packageName)) {
            return false
        }

        synchronized(lock) {

            val records = readRecords()

            val updatedRecords = records.filterValues {
                it.packageName != packageName
            }

            return saveRecords(updatedRecords)
        }
    }

    // ---------------------------------------------------------
    // CLEAR ALL CAPABILITY RECORDS
    // ---------------------------------------------------------

    fun clearAllCapabilities(): Boolean {

        synchronized(lock) {
            return try {
                preferences.edit()
                    .remove(KEY_CAPABILITIES)
                    .commit()
            } catch (exception: Exception) {
                Log.e(TAG, "Unable to clear capabilities", exception)
                false
            }
        }
    }

    // ---------------------------------------------------------
    // GET ALL RECORDS
    // ---------------------------------------------------------

    fun getAllCapabilities(): List<CapabilityRecord> {

        synchronized(lock) {
            return readRecords()
                .values
                .sortedWith(
                    compareBy(
                        { it.packageName },
                        { it.capability }
                    )
                )
        }
    }

    // ---------------------------------------------------------
    // CAPABILITY DESCRIPTIONS
    // ---------------------------------------------------------

    fun getCapabilityDescription(
        capability: String
    ): String {

        return when (capability) {

            CAPABILITY_LAUNCH ->
                "Allows Kutty to launch this application."

            CAPABILITY_OPEN_CONTENT ->
                "Allows Kutty to open supported links and content in this application."

            CAPABILITY_INTENTS ->
                "Allows Kutty to use supported Android intents for this application."

            CAPABILITY_NOTIFICATION_READ ->
                "Allows Kutty to process notifications from this application when Android notification access is also enabled."

            else ->
                "Unknown capability."
        }
    }

    // ---------------------------------------------------------
    // CAPABILITY STATUS
    // ---------------------------------------------------------

    fun getCapabilityStatus(
        packageName: String
    ): Map<String, Any?> {

        val capabilities = SUPPORTED_CAPABILITIES.associateWith { capability ->

            mapOf(
                "enabled" to isCapabilityEnabled(
                    packageName,
                    capability
                ),
                "description" to getCapabilityDescription(capability)
            )
        }

        return mapOf(
            "packageName" to packageName,
            "capabilities" to capabilities
        )
    }

    // ---------------------------------------------------------
    // RESULT HELPER
    // ---------------------------------------------------------

    private fun result(
        success: Boolean,
        packageName: String,
        capability: String,
        enabled: Boolean,
        message: String
    ): CapabilityResult {

        return CapabilityResult(
            success = success,
            packageName = packageName,
            capability = capability,
            enabled = enabled,
            message = message
        )
    }
}
