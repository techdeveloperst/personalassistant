
package com.example.personalassistant.kutty.bridge

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class ContactChannel(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL_NAME =
            "com.example.personalassistant.kutty/contacts"

        private const val METHOD_GET_CONTACTS = "getContacts"
        private const val METHOD_SEARCH_CONTACTS = "searchContacts"
        private const val METHOD_GET_CONTACT = "getContact"
        private const val METHOD_FIND_BY_NUMBER = "findContactByNumber"
        private const val METHOD_CHECK_PERMISSION = "checkContactPermission"

        private const val MAX_CONTACTS = 1000
    }

    private var methodChannel: MethodChannel? = null

    /**
     * Register Flutter method channel.
     */
    fun register(flutterEngine: FlutterEngine) {
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).also {
            it.setMethodCallHandler(this)
        }
    }

    /**
     * Handle Flutter requests.
     */
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result
    ) {

        try {
            when (call.method) {

                METHOD_CHECK_PERMISSION -> {
                    result.success(hasContactPermission())
                }

                METHOD_GET_CONTACTS -> {
                    if (!requireContactPermission(result)) return

                    val limit = call.argument<Int>("limit")
                        ?.coerceIn(1, MAX_CONTACTS)
                        ?: MAX_CONTACTS

                    result.success(getContacts(limit))
                }

                METHOD_SEARCH_CONTACTS -> {
                    if (!requireContactPermission(result)) return

                    val query =
                        call.argument<String>("query").orEmpty().trim()

                    if (query.isBlank()) {
                        result.success(emptyList<Map<String, Any?>>())
                        return
                    }

                    result.success(searchContacts(query))
                }

                METHOD_GET_CONTACT -> {
                    if (!requireContactPermission(result)) return

                    val contactId =
                        call.argument<String>("contactId")

                    if (contactId.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Contact ID is required.",
                            null
                        )
                        return
                    }

                    result.success(getContact(contactId))
                }

                METHOD_FIND_BY_NUMBER -> {
                    if (!requireContactPermission(result)) return

                    val number =
                        call.argument<String>("phoneNumber")

                    if (number.isNullOrBlank()) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Phone number is required.",
                            null
                        )
                        return
                    }

                    result.success(findContactByNumber(number))
                }

                else -> result.notImplemented()
            }

        } catch (exception: SecurityException) {
            result.error(
                "CONTACT_PERMISSION_DENIED",
                "Kutty needs contact permission to access contacts.",
                null
            )

        } catch (exception: Exception) {
            result.error(
                "CONTACT_ERROR",
                exception.message ?: "Unable to access contacts.",
                null
            )
        }
    }

    /**
     * Check READ_CONTACTS permission.
     */
    private fun hasContactPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Check permission before accessing contacts.
     */
    private fun requireContactPermission(
        result: MethodChannel.Result
    ): Boolean {

        if (!hasContactPermission()) {
            result.error(
                "CONTACT_PERMISSION_REQUIRED",
                "Please grant contact permission to Kutty.",
                null
            )
            return false
        }

        return true
    }

    /**
     * Retrieve contacts.
     */
    private fun getContacts(
        limit: Int
    ): List<Map<String, Any?>> {

        val contacts = mutableListOf<Map<String, Any?>>()

        val projection = arrayOf(
            ContactsContract.Contacts._ID,
            ContactsContract.Contacts.DISPLAY_NAME,
            ContactsContract.Contacts.HAS_PHONE_NUMBER
        )

        context.contentResolver.query(
            ContactsContract.Contacts.CONTENT_URI,
            projection,
            null,
            null,
            "${ContactsContract.Contacts.DISPLAY_NAME} ASC"
        )?.use { cursor ->

            while (cursor.moveToNext() && contacts.size < limit) {

                val contactId = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.Contacts._ID
                    )
                )

                val name = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.Contacts.DISPLAY_NAME
                    )
                ) ?: ""

                val hasPhone = cursor.getInt(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.Contacts.HAS_PHONE_NUMBER
                    )
                ) > 0

                val phoneNumbers = if (hasPhone) {
                    getPhoneNumbers(contactId)
                } else {
                    emptyList()
                }

                contacts.add(
                    mapOf(
                        "contactId" to contactId,
                        "name" to name,
                        "phoneNumbers" to phoneNumbers,
                        "hasPhoneNumber" to phoneNumbers.isNotEmpty()
                    )
                )
            }
        }

        return contacts
    }

    /**
     * Search contacts by name or phone number.
     */
    private fun searchContacts(
        query: String
    ): List<Map<String, Any?>> {

        val normalizedQuery = query.lowercase()

        return getContacts(MAX_CONTACTS).filter { contact ->

            val name = contact["name"]
                ?.toString()
                ?.lowercase()
                ?: ""

            val numbers = contact["phoneNumbers"] as? List<*>
                ?: emptyList<Any>()

            name.contains(normalizedQuery) ||
                    numbers.any {
                        it.toString().contains(query)
                    }
        }
    }

    /**
     * Retrieve one contact using its ID.
     */
    private fun getContact(
        contactId: String
    ): Map<String, Any?>? {

        val projection = arrayOf(
            ContactsContract.Contacts._ID,
            ContactsContract.Contacts.DISPLAY_NAME
        )

        context.contentResolver.query(
            ContactsContract.Contacts.CONTENT_URI,
            projection,
            "${ContactsContract.Contacts._ID} = ?",
            arrayOf(contactId),
            null
        )?.use { cursor ->

            if (cursor.moveToFirst()) {

                val name = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.Contacts.DISPLAY_NAME
                    )
                ) ?: ""

                val phoneNumbers = getPhoneNumbers(contactId)

                return mapOf(
                    "contactId" to contactId,
                    "name" to name,
                    "phoneNumbers" to phoneNumbers,
                    "hasPhoneNumber" to phoneNumbers.isNotEmpty()
                )
            }
        }

        return null
    }

    /**
     * Get all phone numbers belonging to a contact.
     */
    private fun getPhoneNumbers(
        contactId: String
    ): List<String> {

        val numbers = mutableListOf<String>()

        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )

        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            "${ContactsContract.CommonDataKinds.Phone.CONTACT_ID} = ?",
            arrayOf(contactId),
            null
        )?.use { cursor ->

            while (cursor.moveToNext()) {
                val number = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.CommonDataKinds.Phone.NUMBER
                    )
                )

                if (!number.isNullOrBlank() && number !in numbers) {
                    numbers.add(number)
                }
            }
        }

        return numbers
    }

    /**
     * Find a contact by phone number.
     */
    private fun findContactByNumber(
        phoneNumber: String
    ): Map<String, Any?>? {

        val normalizedNumber = phoneNumber.filter { it.isDigit() }

        if (normalizedNumber.isBlank()) return null

        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )

        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            null
        )?.use { cursor ->

            while (cursor.moveToNext()) {

                val number = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.CommonDataKinds.Phone.NUMBER
                    )
                ) ?: ""

                val contactId = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.CommonDataKinds.Phone.CONTACT_ID
                    )
                ) ?: continue

                val name = cursor.getString(
                    cursor.getColumnIndexOrThrow(
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                    )
                ) ?: ""

                val storedNumber = number.filter { it.isDigit() }

                if (
                    storedNumber == normalizedNumber ||
                    (
                            normalizedNumber.length >= 7 &&
                                    storedNumber.endsWith(normalizedNumber)
                            )
                ) {
                    return mapOf(
                        "contactId" to contactId,
                        "name" to name,
                        "phoneNumber" to number
                    )
                }
            }
        }

        return null
    }

    /**
     * Unregister Flutter handler.
     */
    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }
}
