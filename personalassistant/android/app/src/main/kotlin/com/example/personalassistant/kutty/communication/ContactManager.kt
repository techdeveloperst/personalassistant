
package com.example.personalassistant.kutty.communication

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.provider.ContactsContract
import androidx.core.content.ContextCompat

class ContactManager(
    private val context: Context
) {

    companion object {
        private const val MAX_CONTACTS = 2000
        private const val MAX_PHONE_NUMBERS_PER_CONTACT = 10
    }

    data class Contact(
        val id: String,
        val name: String,
        val phoneNumbers: List<String>
    ) {
        fun toMap(): Map<String, Any> {
            return mapOf(
                "id" to id,
                "name" to name,
                "phoneNumbers" to phoneNumbers
            )
        }
    }

    /**
     * Checks whether READ_CONTACTS permission is granted.
     */
    fun hasContactPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Returns all contacts with at least one phone number.
     */
    fun getContacts(): List<Contact> {
        if (!hasContactPermission()) {
            throw SecurityException("Contact permission has not been granted.")
        }

        val contacts = mutableListOf<Contact>()

        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )

        val sortOrder =
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC"

        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            sortOrder
        )?.use { cursor ->

            val idIndex = cursor.getColumnIndex(
                ContactsContract.CommonDataKinds.Phone.CONTACT_ID
            )

            val nameIndex = cursor.getColumnIndex(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
            )

            val numberIndex = cursor.getColumnIndex(
                ContactsContract.CommonDataKinds.Phone.NUMBER
            )

            if (idIndex < 0 || nameIndex < 0 || numberIndex < 0) {
                return emptyList()
            }

            val contactMap = linkedMapOf<String, MutableContact>()

            while (cursor.moveToNext() && contactMap.size < MAX_CONTACTS) {
                val id = cursor.getString(idIndex) ?: continue
                val name = cursor.getString(nameIndex)?.trim().orEmpty()
                val number = cursor.getString(numberIndex)?.trim().orEmpty()

                if (name.isBlank() || number.isBlank()) continue

                val contact = contactMap.getOrPut(id) {
                    MutableContact(id, name)
                }

                if (
                    contact.phoneNumbers.size < MAX_PHONE_NUMBERS_PER_CONTACT &&
                    contact.phoneNumbers.none {
                        normalizePhoneNumber(it) == normalizePhoneNumber(number)
                    }
                ) {
                    contact.phoneNumbers.add(number)
                }
            }

            contactMap.values.forEach { item ->
                if (item.phoneNumbers.isNotEmpty()) {
                    contacts.add(
                        Contact(
                            id = item.id,
                            name = item.name,
                            phoneNumbers = item.phoneNumbers.toList()
                        )
                    )
                }
            }
        }

        return contacts
    }

    /**
     * Searches contacts by display name.
     */
    fun searchContacts(query: String): List<Contact> {
        val searchText = query.trim()

        if (searchText.isBlank()) {
            return emptyList()
        }

        return getContacts().filter { contact ->
            contact.name.contains(searchText, ignoreCase = true)
        }
    }

    /**
     * Gets a contact by its contact ID.
     */
    fun getContact(contactId: String): Contact? {
        if (contactId.isBlank()) return null

        return getContacts().firstOrNull {
            it.id == contactId
        }
    }

    /**
     * Finds contacts using a phone number.
     * Matching ignores spaces and common formatting characters.
     */
    fun findContactByNumber(phoneNumber: String): Contact? {
        val target = normalizePhoneNumber(phoneNumber)

        if (target.isBlank()) return null

        return getContacts().firstOrNull { contact ->
            contact.phoneNumbers.any { number ->
                val normalized = normalizePhoneNumber(number)

                normalized == target ||
                        (
                                normalized.length >= 7 &&
                                        target.length >= 7 &&
                                        normalized.takeLast(7) == target.takeLast(7)
                                )
            }
        }
    }

    /**
     * Finds all contacts matching a phone number.
     */
    fun findContactsByNumber(phoneNumber: String): List<Contact> {
        val target = normalizePhoneNumber(phoneNumber)

        if (target.isBlank()) return emptyList()

        return getContacts().filter { contact ->
            contact.phoneNumbers.any { number ->
                val normalized = normalizePhoneNumber(number)

                normalized == target ||
                        (
                                normalized.length >= 7 &&
                                        target.length >= 7 &&
                                        normalized.takeLast(7) == target.takeLast(7)
                                )
            }
        }
    }

    /**
     * Returns whether contacts can currently be read.
     */
    fun checkContactPermission(): Boolean {
        return hasContactPermission()
    }

    /**
     * Converts a phone number into a comparable representation.
     */
    private fun normalizePhoneNumber(number: String): String {
        return number.filter { it.isDigit() }
    }

    private data class MutableContact(
        val id: String,
        val name: String,
        val phoneNumbers: MutableList<String> = mutableListOf()
    )
}
