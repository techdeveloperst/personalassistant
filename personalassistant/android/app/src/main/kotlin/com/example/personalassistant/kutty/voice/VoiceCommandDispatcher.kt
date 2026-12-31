
package com.example.personalassistant.kutty.voice

import android.content.Context
import java.util.Locale

class VoiceCommandDispatcher(
    context: Context,
    private val commandHandler: CommandHandler,
    private val accessPolicy: AccessPolicy
) {

    private val appContext = context.applicationContext

    companion object {
        private const val MAX_COMMAND_LENGTH = 1000
        private const val MAX_PENDING_COMMANDS = 10
    }

    // ---------------------------------------------------------
    // COMMAND TYPES
    // ---------------------------------------------------------

    enum class CommandType {
        OPEN_APP,
        OPEN_SETTINGS,
        CREATE_NOTE,
        CREATE_REMINDER,
        CREATE_ALARM,
        MAKE_CALL,
        SEND_SMS,
        OPEN_MESSAGES,
        OPEN_CONTACT,
        SET_VOLUME,
        INCREASE_VOLUME,
        DECREASE_VOLUME,
        MUTE_VOLUME,
        TURN_ON_FLASHLIGHT,
        TURN_OFF_FLASHLIGHT,
        ENABLE_BLUETOOTH,
        OPEN_BLUETOOTH_SETTINGS,
        ENABLE_DND,
        DISABLE_DND,
        READ_NOTIFICATIONS,
        UNKNOWN
    }

    enum class CommandStatus {
        SUCCESS,
        FAILED,
        NEEDS_CONFIRMATION,
        NEEDS_PERMISSION,
        APP_NOT_APPROVED,
        CAPABILITY_NOT_APPROVED,
        UNSUPPORTED,
        UNKNOWN_COMMAND
    }

    // ---------------------------------------------------------
    // COMMAND MODEL
    // ---------------------------------------------------------

    data class VoiceCommand(
        val originalText: String,
        val normalizedText: String,
        val type: CommandType,
        val arguments: Map<String, String> = emptyMap(),
        val requiresConfirmation: Boolean = false,
        val requiresAppApproval: Boolean = false,
        val requiredCapability: String? = null
    ) {
        fun toMap(): Map<String, Any?> {
            return mapOf(
                "originalText" to originalText,
                "normalizedText" to normalizedText,
                "type" to type.name,
                "arguments" to arguments,
                "requiresConfirmation" to requiresConfirmation,
                "requiresAppApproval" to requiresAppApproval,
                "requiredCapability" to requiredCapability
            )
        }
    }

    data class DispatchResult(
        val success: Boolean,
        val status: CommandStatus,
        val message: String,
        val command: VoiceCommand? = null,
        val data: Map<String, Any?> = emptyMap(),
        val confirmationToken: String? = null
    ) {
        fun toMap(): Map<String, Any?> {
            return mapOf(
                "success" to success,
                "status" to status.name,
                "message" to message,
                "command" to command?.toMap(),
                "data" to data,
                "confirmationToken" to confirmationToken
            )
        }
    }

    // ---------------------------------------------------------
    // HANDLER CONTRACT
    // ---------------------------------------------------------

    /**
     * Implement this interface in your Android integration layer.
     *
     * Connect each action to its corresponding manager:
     * AlarmScheduler, ContactManager, SmsManager,
     * DeviceManager, Notes service, etc.
     */
    interface CommandHandler {

        fun execute(command: VoiceCommand): HandlerResult
    }

    data class HandlerResult(
        val success: Boolean,
        val message: String,
        val data: Map<String, Any?> = emptyMap(),
        val requiresPermission: Boolean = false
    )

    // ---------------------------------------------------------
    // ACCESS POLICY
    // ---------------------------------------------------------

    /**
     * Connect this to your approved-app and capability storage.
     * Do not implement these methods as always true.
     */
    interface AccessPolicy {

        fun isPackageApproved(packageName: String): Boolean

        fun isCapabilityApproved(
            packageName: String,
            capability: String
        ): Boolean
    }

    // ---------------------------------------------------------
    // PENDING CONFIRMATION
    // ---------------------------------------------------------

    private data class PendingCommand(
        val token: String,
        val command: VoiceCommand,
        val createdAt: Long
    )

    private val pendingCommands =
        LinkedHashMap<String, PendingCommand>()

    private val pendingLock = Any()

    // ---------------------------------------------------------
    // NORMALIZE TEXT
    // ---------------------------------------------------------

    fun normalizeCommand(text: String): String {

        return text
            .trim()
            .lowercase(Locale.ROOT)
            .replace(Regex("""[^\p{L}\p{N}\s+@.:/_-]"""), "")
            .replace(Regex("""\s+"""), " ")
            .trim()
    }

    // ---------------------------------------------------------
    // PARSE COMMAND
    // ---------------------------------------------------------

    fun parseCommand(text: String): VoiceCommand {

        val normalized = normalizeCommand(text)

        if (normalized.isBlank() ||
            normalized.length > MAX_COMMAND_LENGTH
        ) {
            return unknownCommand(text, normalized)
        }

        // OPEN APPLICATION
        match(
            normalized,
            listOf("open ", "launch ", "start ")
        )?.let { appName ->

            return createCommand(
                text,
                normalized,
                CommandType.OPEN_APP,
                mapOf("appName" to appName),
                requiresAppApproval = true,
                requiredCapability = "launch"
            )
        }

        // CREATE NOTE
        match(
            normalized,
            listOf(
                "create note ",
                "make a note ",
                "save note ",
                "take a note ",
                "note "
            )
        )?.let { noteContent ->

            return createCommand(
                text,
                normalized,
                CommandType.CREATE_NOTE,
                mapOf("content" to noteContent)
            )
        }

        // CREATE REMINDER
        match(
            normalized,
            listOf(
                "remind me to ",
                "set reminder ",
                "create reminder "
            )
        )?.let { reminderText ->

            return createCommand(
                text,
                normalized,
                CommandType.CREATE_REMINDER,
                mapOf("reminderText" to reminderText)
            )
        }

        // CREATE ALARM
        match(
            normalized,
            listOf(
                "set alarm ",
                "create alarm ",
                "wake me up at "
            )
        )?.let { alarmTime ->

            return createCommand(
                text,
                normalized,
                CommandType.CREATE_ALARM,
                mapOf("timeText" to alarmTime)
            )
        }

        // SEND SMS
        match(
            normalized,
            listOf(
                "send sms to ",
                "send message to ",
                "text "
            )
        )?.let { messageText ->

            return createCommand(
                text,
                normalized,
                CommandType.SEND_SMS,
                mapOf("messageRequest" to messageText),
                requiresConfirmation = true
            )
        }

        // OPEN MESSAGES
        if (matchesAny(
                normalized,
                listOf(
                    "open messages",
                    "open messaging",
                    "show messages"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.OPEN_MESSAGES
            )
        }

        // MAKE CALL
        match(
            normalized,
            listOf(
                "call ",
                "phone ",
                "dial "
            )
        )?.let { contactName ->

            return createCommand(
                text,
                normalized,
                CommandType.MAKE_CALL,
                mapOf("contactName" to contactName),
                requiresConfirmation = true
            )
        }

        // OPEN CONTACT
        match(
            normalized,
            listOf("find contact ", "search contact ")
        )?.let { contactName ->

            return createCommand(
                text,
                normalized,
                CommandType.OPEN_CONTACT,
                mapOf("contactName" to contactName)
            )
        }

        // VOLUME
        if (matchesAny(
                normalized,
                listOf("increase volume", "volume up", "turn volume up")
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.INCREASE_VOLUME
            )
        }

        if (matchesAny(
                normalized,
                listOf("decrease volume", "volume down", "turn volume down")
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.DECREASE_VOLUME
            )
        }

        if (matchesAny(
                normalized,
                listOf("mute volume", "mute sound", "mute phone")
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.MUTE_VOLUME
            )
        }

        // FLASHLIGHT
        if (matchesAny(
                normalized,
                listOf(
                    "turn on flashlight",
                    "flashlight on",
                    "torch on"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.TURN_ON_FLASHLIGHT
            )
        }

        if (matchesAny(
                normalized,
                listOf(
                    "turn off flashlight",
                    "flashlight off",
                    "torch off"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.TURN_OFF_FLASHLIGHT
            )
        }

        // BLUETOOTH
        if (matchesAny(
                normalized,
                listOf(
                    "enable bluetooth",
                    "turn on bluetooth"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.ENABLE_BLUETOOTH
            )
        }

        if (matchesAny(
                normalized,
                listOf(
                    "open bluetooth settings",
                    "bluetooth settings"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.OPEN_BLUETOOTH_SETTINGS
            )
        }

        // DND
        if (matchesAny(
                normalized,
                listOf(
                    "enable do not disturb",
                    "turn on do not disturb",
                    "enable dnd"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.ENABLE_DND
            )
        }

        if (matchesAny(
                normalized,
                listOf(
                    "disable do not disturb",
                    "turn off do not disturb",
                    "disable dnd"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.DISABLE_DND
            )
        }

        // NOTIFICATION READING
        if (matchesAny(
                normalized,
                listOf(
                    "read notifications",
                    "read my notifications",
                    "read recent notifications"
                )
            )
        ) {
            return createCommand(
                text,
                normalized,
                CommandType.READ_NOTIFICATIONS
            )
        }

        // SETTINGS
        match(
            normalized,
            listOf("open settings ")
        )?.let { settingName ->

            return createCommand(
                text,
                normalized,
                CommandType.OPEN_SETTINGS,
                mapOf("settingName" to settingName)
            )
        }

        return unknownCommand(text, normalized)
    }

    // ---------------------------------------------------------
    // DISPATCH COMMAND
    // ---------------------------------------------------------

    fun dispatch(text: String): DispatchResult {

        val command = parseCommand(text)

        if (command.type == CommandType.UNKNOWN) {
            return DispatchResult(
                success = false,
                status = CommandStatus.UNKNOWN_COMMAND,
                message = "Sorry, I could not understand that command."
            )
        }

        if (command.requiresConfirmation) {
            return createPendingConfirmation(command)
        }

        return executeCommand(command)
    }

    // ---------------------------------------------------------
    // EXECUTE COMMAND
    // ---------------------------------------------------------

    private fun executeCommand(
        command: VoiceCommand
    ): DispatchResult {

        // App approval check
        if (command.requiresAppApproval) {

            val packageName =
                command.arguments["packageName"]

            if (packageName.isNullOrBlank()) {

                return DispatchResult(
                    success = false,
                    status = CommandStatus.FAILED,
                    message = "The application package could not be resolved.",
                    command = command
                )
            }

            if (!accessPolicy.isPackageApproved(packageName)) {

                return DispatchResult(
                    success = false,
                    status = CommandStatus.APP_NOT_APPROVED,
                    message = "This application has not been approved in Kutty.",
                    command = command
                )
            }

            val capability = command.requiredCapability

            if (capability != null &&
                !accessPolicy.isCapabilityApproved(
                    packageName,
                    capability
                )
            ) {
                return DispatchResult(
                    success = false,
                    status = CommandStatus.CAPABILITY_NOT_APPROVED,
                    message = "This application does not have permission for this action.",
                    command = command
                )
            }
        }

        return try {

            val result = commandHandler.execute(command)

            when {
                result.requiresPermission -> {
                    DispatchResult(
                        success = false,
                        status = CommandStatus.NEEDS_PERMISSION,
                        message = result.message,
                        command = command,
                        data = result.data
                    )
                }

                result.success -> {
                    DispatchResult(
                        success = true,
                        status = CommandStatus.SUCCESS,
                        message = result.message,
                        command = command,
                        data = result.data
                    )
                }

                else -> {
                    DispatchResult(
                        success = false,
                        status = CommandStatus.FAILED,
                        message = result.message,
                        command = command,
                        data = result.data
                    )
                }
            }

        } catch (exception: Exception) {

            DispatchResult(
                success = false,
                status = CommandStatus.FAILED,
                message = "Unable to execute the command.",
                command = command,
                data = mapOf(
                    "error" to (exception.message ?: "Unknown error")
                )
            )
        }
    }

    // ---------------------------------------------------------
    // CREATE CONFIRMATION REQUEST
    // ---------------------------------------------------------

    private fun createPendingConfirmation(
        command: VoiceCommand
    ): DispatchResult {

        val token = java.util.UUID.randomUUID().toString()

        synchronized(pendingLock) {

            removeExpiredCommands()

            if (pendingCommands.size >= MAX_PENDING_COMMANDS) {
                val oldestToken = pendingCommands.keys.firstOrNull()
                if (oldestToken != null) {
                    pendingCommands.remove(oldestToken)
                }
            }

            pendingCommands[token] = PendingCommand(
                token = token,
                command = command,
                createdAt = System.currentTimeMillis()
            )
        }

        return DispatchResult(
            success = false,
            status = CommandStatus.NEEDS_CONFIRMATION,
            message = confirmationMessage(command),
            command = command,
            confirmationToken = token
        )
    }

    // ---------------------------------------------------------
    // CONFIRM COMMAND
    // ---------------------------------------------------------

    /**
     * Call this only after an explicit user action in the UI.
     *
     * A voice-recognition result saying "yes" must not by itself
     * be treated as confirmation for a sensitive action unless
     * your confirmation flow deliberately verifies that response.
     */
    fun confirmCommand(token: String): DispatchResult {

        val pending = synchronized(pendingLock) {

            removeExpiredCommands()

            pendingCommands.remove(token)
        }

        if (pending == null) {
            return DispatchResult(
                success = false,
                status = CommandStatus.FAILED,
                message = "This confirmation request has expired or is invalid."
            )
        }

        return executeCommand(pending.command)
    }

    // ---------------------------------------------------------
    // CANCEL COMMAND
    // ---------------------------------------------------------

    fun cancelCommand(token: String): DispatchResult {

        val removed = synchronized(pendingLock) {
            pendingCommands.remove(token)
        }

        return if (removed != null) {

            DispatchResult(
                success = true,
                status = CommandStatus.SUCCESS,
                message = "Command cancelled."
            )

        } else {

            DispatchResult(
                success = false,
                status = CommandStatus.FAILED,
                message = "Confirmation request not found."
            )
        }
    }

    // ---------------------------------------------------------
    // CANCEL ALL PENDING COMMANDS
    // ---------------------------------------------------------

    fun clearPendingCommands() {

        synchronized(pendingLock) {
            pendingCommands.clear()
        }
    }

    // ---------------------------------------------------------
    // EXPIRE OLD COMMANDS
    // ---------------------------------------------------------

    private fun removeExpiredCommands() {

        val currentTime = System.currentTimeMillis()

        val expiryTime = 2 * 60 * 1000L

        val expiredTokens = pendingCommands
            .filterValues {
                currentTime - it.createdAt > expiryTime
            }
            .keys
            .toList()

        expiredTokens.forEach {
            pendingCommands.remove(it)
        }
    }

    // ---------------------------------------------------------
    // CONFIRMATION MESSAGE
    // ---------------------------------------------------------

    private fun confirmationMessage(
        command: VoiceCommand
    ): String {

        return when (command.type) {

            CommandType.MAKE_CALL ->
                "Please confirm that you want to place this call."

            CommandType.SEND_SMS ->
                "Please review the recipient and message before sending."

            else ->
                "Please confirm this action."
        }
    }

    // ---------------------------------------------------------
    // COMMAND HELPERS
    // ---------------------------------------------------------

    private fun createCommand(
        originalText: String,
        normalizedText: String,
        type: CommandType,
        arguments: Map<String, String> = emptyMap(),
        requiresConfirmation: Boolean = false,
        requiresAppApproval: Boolean = false,
        requiredCapability: String? = null
    ): VoiceCommand {

        return VoiceCommand(
            originalText = originalText,
            normalizedText = normalizedText,
            type = type,
            arguments = arguments,
            requiresConfirmation = requiresConfirmation,
            requiresAppApproval = requiresAppApproval,
            requiredCapability = requiredCapability
        )
    }

    private fun unknownCommand(
        originalText: String,
        normalizedText: String
    ): VoiceCommand {

        return VoiceCommand(
            originalText = originalText,
            normalizedText = normalizedText,
            type = CommandType.UNKNOWN
        )
    }

    private fun match(
        text: String,
        prefixes: List<String>
    ): String? {

        for (prefix in prefixes) {
            if (text.startsWith(prefix)) {
                val value = text.removePrefix(prefix).trim()

                if (value.isNotBlank()) {
                    return value
                }
            }
        }

        return null
    }

    private fun matchesAny(
        text: String,
        phrases: List<String>
    ): Boolean {

        return phrases.any { phrase ->
            text == phrase
        }
    }

    // ---------------------------------------------------------
    // SUPPORTED COMMANDS
    // ---------------------------------------------------------

    fun getSupportedCommands(): List<String> {

        return listOf(
            "Open an approved application",
            "Open settings",
            "Create a note",
            "Create a reminder",
            "Set an alarm",
            "Make a phone call",
            "Send an SMS",
            "Open messages",
            "Find a contact",
            "Increase volume",
            "Decrease volume",
            "Mute volume",
            "Turn on flashlight",
            "Turn off flashlight",
            "Enable Bluetooth",
            "Open Bluetooth settings",
            "Enable Do Not Disturb",
            "Disable Do Not Disturb",
            "Read notifications"
        )
    }
}
