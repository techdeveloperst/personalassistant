
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connectivity_service.dart';

/// Supported categories of locally understood commands.
enum LocalIntentCategory {
  organizer,
  scheduling,
  application,
  communication,
  deviceControl,
  notification,
  information,
  internet,
  routine,
  general,
  unknown,
}

/// Supported command actions.
///
/// These IDs must eventually match the trusted action IDs registered
/// in the command_actions table and implemented by the execution layer.
abstract final class LocalActionIds {
  static const String createNote = 'create_note';
  static const String searchNotes = 'search_notes';
  static const String readNotes = 'read_notes';

  static const String createTodo = 'create_todo';
  static const String listTodos = 'list_todos';
  static const String completeTodo = 'complete_todo';

  static const String createReminder = 'create_reminder';
  static const String createAlarm = 'create_alarm';
  static const String createTimer = 'create_timer';
  static const String cancelTimer = 'cancel_timer';

  static const String openApp = 'open_app';

  static const String makeCall = 'make_call';
  static const String openWhatsApp = 'open_whatsapp';
  static const String sendWhatsAppMessage = 'send_whatsapp_message';

  static const String enableBluetooth = 'enable_bluetooth';
  static const String disableBluetooth = 'disable_bluetooth';
  static const String connectBluetoothDevice = 'connect_bluetooth_device';

  static const String enableFlashlight = 'enable_flashlight';
  static const String disableFlashlight = 'disable_flashlight';
  static const String enableDnd = 'enable_dnd';
  static const String disableDnd = 'disable_dnd';
  static const String enableSilentMode = 'enable_silent_mode';

  static const String readNotifications = 'read_notifications';

  static const String searchInternet = 'search_internet';
  static const String checkWeather = 'check_weather';

  static const String startRoutine = 'start_routine';

  static const String unknown = 'unknown';
}

/// Status of the local command interpretation.
enum LocalAIStatus {
  success,
  needsMoreInformation,
  internetRequired,
  unknownIntent,
  emptyInput,
  unsupportedLanguage,
  error,
}

/// Origin of the command.
enum CommandInputSource {
  voice,
  text,
  customCommand,
  routine,
  system,
}

/// Structured result produced by the local intent engine.
@immutable
class LocalAIResult {
  const LocalAIResult({
    required this.status,
    required this.originalCommand,
    required this.normalizedCommand,
    required this.actionId,
    required this.category,
    required this.confidence,
    required this.arguments,
    required this.requiresInternet,
    required this.requiresConfirmation,
    required this.requiresUnlockedDevice,
    required this.message,
    this.internetAvailable,
    this.missingInformation = const [],
    this.inputSource = CommandInputSource.text,
  });

  final LocalAIStatus status;

  final String originalCommand;
  final String normalizedCommand;

  /// Must match a registered trusted action.
  final String actionId;

  final LocalIntentCategory category;

  /// Confidence is a rule-based estimate, not an ML probability.
  final double confidence;

  /// Structured arguments extracted from the user's command.
  final Map<String, dynamic> arguments;

  final bool requiresInternet;
  final bool requiresConfirmation;
  final bool requiresUnlockedDevice;

  /// Null means connectivity has not been checked.
  final bool? internetAvailable;

  final List<String> missingInformation;

  final String message;

  final CommandInputSource inputSource;

  bool get isSuccess => status == LocalAIStatus.success;

  bool get isUnknown => status == LocalAIStatus.unknownIntent;

  bool get needsMoreInformation =>
      status == LocalAIStatus.needsMoreInformation;

  bool get canProceedWithoutInternet =>
      !requiresInternet || internetAvailable == true;

  /// This does not mean the action is automatically safe to execute.
  ///
  /// The command execution layer must independently validate:
  /// - action registration
  /// - argument schema
  /// - user authentication
  /// - app access permissions
  /// - Android runtime/special permissions
  /// - mandatory confirmations
  bool get isReadyForExecution =>
      isSuccess && canProceedWithoutInternet;

  Map<String, dynamic> toMap() {
    return {
      'status': status.name,
      'originalCommand': originalCommand,
      'normalizedCommand': normalizedCommand,
      'actionId': actionId,
      'category': category.name,
      'confidence': confidence,
      'arguments': arguments,
      'requiresInternet': requiresInternet,
      'requiresConfirmation': requiresConfirmation,
      'requiresUnlockedDevice': requiresUnlockedDevice,
      'internetAvailable': internetAvailable,
      'missingInformation': missingInformation,
      'message': message,
      'inputSource': inputSource.name,
    };
  }
}

/// Local command-understanding service for Kutty.
///
/// This is a deterministic, rule-based intent engine.
///
/// It does not:
/// - Call cloud AI APIs.
/// - Execute device actions.
/// - Access contacts or installed applications directly.
/// - Start microphone listening.
/// - Bypass Android permissions.
/// - Generate executable code.
///
/// It only converts text into a structured command result.
class LocalAIService {
  LocalAIService({
    ConnectivityService? connectivityService,
    this.minimumConfidence = 0.55,
  }) : _connectivityService = connectivityService;

  final ConnectivityService? _connectivityService;

  /// Minimum confidence required for a supported intent.
  ///
  /// This is a heuristic score, not a calibrated probability.
  final double minimumConfidence;

  bool _isDisposed = false;

  bool get isDisposed => _isDisposed;

  static const List<String> supportedLanguageCodes = [
    'en',
    'ta',
    'hi',
    'ml',
    'te',
  ];

  /// Processes a command locally.
  ///
  /// Internet connectivity is checked only when the detected action
  /// actually requires internet access.
  Future<LocalAIResult> processCommand(
      String command, {
        String languageCode = 'en',
        CommandInputSource inputSource = CommandInputSource.text,
      }) async {
    if (_isDisposed) {
      return _errorResult(
        command,
        'Local AI service has been disposed.',
        inputSource,
      );
    }

    final original = command.trim();

    if (original.isEmpty) {
      return _baseResult(
        status: LocalAIStatus.emptyInput,
        original: original,
        normalized: '',
        message: 'Please tell me what you would like Kutty to do.',
        inputSource: inputSource,
      );
    }

    final normalized = normalizeCommand(original);

    final language = languageCode.toLowerCase().split('-').first;

    if (!supportedLanguageCodes.contains(language)) {
      return _baseResult(
        status: LocalAIStatus.unsupportedLanguage,
        original: original,
        normalized: normalized,
        message:
        'This language is not configured in Kutty yet.',
        inputSource: inputSource,
      );
    }

    // The current rule engine has English patterns implemented.
    // Other languages are accepted by the API but must not be
    // falsely treated as understood.
    if (language != 'en') {
      return _baseResult(
        status: LocalAIStatus.unsupportedLanguage,
        original: original,
        normalized: normalized,
        message:
        'Local command understanding for ${language.toUpperCase()} '
            'has not been implemented yet.',
        inputSource: inputSource,
      );
    }

    try {
      final parsed = _understandEnglishCommand(
        original,
        normalized,
      );

      if (parsed == null) {
        return _baseResult(
          status: LocalAIStatus.unknownIntent,
          original: original,
          normalized: normalized,
          message:
          'Sorry, I could not understand that command. '
              'Please try saying it another way.',
          inputSource: inputSource,
        );
      }

      if (parsed.confidence < minimumConfidence) {
        return _baseResult(
          status: LocalAIStatus.unknownIntent,
          original: original,
          normalized: normalized,
          message:
          'I am not confident enough to understand that command.',
          inputSource: inputSource,
        );
      }

      bool? internetAvailable;

      var resultStatus = parsed.status;

      if (parsed.requiresInternet) {
        internetAvailable = await _checkInternetAvailability();

        if (internetAvailable == false) {
          resultStatus = LocalAIStatus.internetRequired;
        }
      }

      return LocalAIResult(
        status: resultStatus,
        originalCommand: original,
        normalizedCommand: normalized,
        actionId: parsed.actionId,
        category: parsed.category,
        confidence: parsed.confidence,
        arguments: Map<String, dynamic>.unmodifiable(
          parsed.arguments,
        ),
        requiresInternet: parsed.requiresInternet,
        requiresConfirmation: parsed.requiresConfirmation,
        requiresUnlockedDevice: parsed.requiresUnlockedDevice,
        internetAvailable: internetAvailable,
        missingInformation: parsed.missingInformation,
        message: resultStatus == LocalAIStatus.internetRequired
            ? 'This command requires an internet connection. '
            'Please connect to the internet and try again.'
            : parsed.message,
        inputSource: inputSource,
      );
    } catch (error) {
      debugPrint('LocalAIService error: $error');

      return _errorResult(
        original,
        'Something went wrong while understanding your command.',
        inputSource,
        normalized: normalized,
      );
    }
  }

  /// Normalizes a command for rule matching.
  ///
  /// Preserves punctuation needed in phone numbers and time expressions.
  String normalizeCommand(String command) {
    var value = command.toLowerCase().trim();

    value = value.replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    value = value.replaceAll(
      RegExp(r'[!?.,]+$'),
      '',
    );

    // Remove common activation phrases.
    value = value.replaceFirst(
      RegExp(
        r'^(hey\s+kutty|ok\s+kutty|okay\s+kutty|kutty)[,\s]*',
        caseSensitive: false,
      ),
      '',
    );

    return value.trim();
  }

  /// Determines the intent using local English command patterns.
  _ParsedIntent? _understandEnglishCommand(
      String original,
      String normalized,
      ) {
    return _parseAlarm(normalized) ??
        _parseReminder(normalized) ??
        _parseTimer(normalized) ??
        _parseCancelTimer(normalized) ??
        _parseWhatsApp(normalized) ??
        _parseCall(normalized) ??
        _parseNotes(normalized) ??
        _parseTodo(normalized) ??
        _parseReadNotes(normalized) ??
        _parseOpenApp(normalized) ??
        _parseBluetooth(normalized) ??
        _parseFlashlight(normalized) ??
        _parseDnd(normalized) ??
        _parseSilentMode(normalized) ??
        _parseNotifications(normalized) ??
        _parseWeather(normalized) ??
        _parseInternetSearch(normalized) ??
        _parseRoutine(normalized);
  }

  // ---------------------------------------------------------------------------
  // ALARMS
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseAlarm(String text) {
    final pattern = RegExp(
      r'^(?:please\s+)?(?:set|create|add)\s+'
      r'(?:(?:an?|my)\s+)?alarm\s+'
      r'(?:for|at)\s+(.+)$',
    );

    final match = pattern.firstMatch(text);

    if (match == null) {
      return null;
    }

    final timeText = match.group(1)?.trim();

    if (timeText == null || timeText.isEmpty) {
      return _needsInformation(
        LocalActionIds.createAlarm,
        LocalIntentCategory.scheduling,
        ['time'],
        'What time should I set the alarm for?',
      );
    }

    return _success(
      LocalActionIds.createAlarm,
      LocalIntentCategory.scheduling,
      arguments: {
        'timeText': timeText,
        'label': 'Kutty alarm',
        'recurrence': _extractRecurrence(text),
      },
      confidence: 0.94,
      message: 'I understood that you want to set an alarm.',
    );
  }

  // ---------------------------------------------------------------------------
  // REMINDERS
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseReminder(String text) {
    final patterns = [
      RegExp(r'^remind me to (.+)$'),
      RegExp(r'^set (?:a )?reminder to (.+)$'),
      RegExp(r'^create (?:a )?reminder to (.+)$'),
      RegExp(r'^remind me about (.+)$'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);

      if (match == null) {
        continue;
      }

      final reminderText = match.group(1)?.trim() ?? '';

      if (reminderText.isEmpty) {
        return _needsInformation(
          LocalActionIds.createReminder,
          LocalIntentCategory.scheduling,
          ['title'],
          'What should I remind you about?',
        );
      }

      final extracted = _extractScheduleInformation(reminderText);

      final title = extracted.remainingText.trim();

      if (title.isEmpty) {
        return _needsInformation(
          LocalActionIds.createReminder,
          LocalIntentCategory.scheduling,
          ['title'],
          'What should I remind you about?',
        );
      }

      return _success(
        LocalActionIds.createReminder,
        LocalIntentCategory.scheduling,
        arguments: {
          'title': title,
          'dateTimeText': extracted.dateTimeText,
          'recurrence': _extractRecurrence(reminderText),
        },
        confidence: 0.95,
        message: 'I understood your reminder.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // TIMERS
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseTimer(String text) {
    final pattern = RegExp(
      r'^(?:please\s+)?(?:set|start|create)\s+'
      r'(?:(?:a|the)\s+)?timer\s+'
      r'(?:for\s+)?(.+)$',
    );

    final match = pattern.firstMatch(text);

    if (match == null) {
      return null;
    }

    final durationText = match.group(1)?.trim() ?? '';

    if (durationText.isEmpty) {
      return _needsInformation(
        LocalActionIds.createTimer,
        LocalIntentCategory.scheduling,
        ['duration'],
        'How long should I set the timer for?',
      );
    }

    final seconds = _parseDurationSeconds(durationText);

    if (seconds == null || seconds <= 0) {
      return _needsInformation(
        LocalActionIds.createTimer,
        LocalIntentCategory.scheduling,
        ['validDuration'],
        'Please tell me a valid timer duration, such as 5 minutes.',
      );
    }

    return _success(
      LocalActionIds.createTimer,
      LocalIntentCategory.scheduling,
      arguments: {
        'durationSeconds': seconds,
        'durationText': durationText,
      },
      confidence: 0.96,
      message: 'I understood your timer request.',
    );
  }

  _ParsedIntent? _parseCancelTimer(String text) {
    final pattern = RegExp(
      r'^(?:cancel|stop|turn off)\s+(?:the\s+)?timer$',
    );

    if (!pattern.hasMatch(text)) {
      return null;
    }

    return _success(
      LocalActionIds.cancelTimer,
      LocalIntentCategory.scheduling,
      confidence: 0.96,
      message: 'I understood that you want to stop the timer.',
    );
  }

  // ---------------------------------------------------------------------------
  // WHATSAPP
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseWhatsApp(String text) {
    if (RegExp(
      r'^(?:open|launch)\s+whatsapp$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.openWhatsApp,
        LocalIntentCategory.communication,
        arguments: {
          'application': 'WhatsApp',
        },
        confidence: 0.97,
        message: 'I understood that you want to open WhatsApp.',
      );
    }

    final pattern = RegExp(
      r'^(?:send\s+)?(?:a\s+)?whatsapp\s+'
      r'message\s+to\s+(.+?)\s+'
      r'(?:saying|that|with message)\s+(.+)$',
    );

    final match = pattern.firstMatch(text);

    if (match == null) {
      return null;
    }

    final recipient = match.group(1)?.trim() ?? '';
    final message = match.group(2)?.trim() ?? '';

    if (recipient.isEmpty || message.isEmpty) {
      return _needsInformation(
        LocalActionIds.sendWhatsAppMessage,
        LocalIntentCategory.communication,
        [
          if (recipient.isEmpty) 'recipient',
          if (message.isEmpty) 'message',
        ],
        'Please tell me the recipient and the message.',
        requiresConfirmation: true,
      );
    }

    return _success(
      LocalActionIds.sendWhatsAppMessage,
      LocalIntentCategory.communication,
      arguments: {
        'recipientName': recipient,
        'message': message,
      },
      confidence: 0.91,
      requiresConfirmation: true,
      requiresUnlockedDevice: true,
      message:
      'I understood your WhatsApp message. '
          'I will ask you to confirm before sending.',
    );
  }

  // ---------------------------------------------------------------------------
  // CALLS
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseCall(String text) {
    final pattern = RegExp(
      r'^(?:please\s+)?(?:call|phone|dial)\s+(.+)$',
    );

    final match = pattern.firstMatch(text);

    if (match == null) {
      return null;
    }

    final contact = match.group(1)?.trim() ?? '';

    if (contact.isEmpty) {
      return _needsInformation(
        LocalActionIds.makeCall,
        LocalIntentCategory.communication,
        ['contact'],
        'Who would you like me to call?',
        requiresConfirmation: true,
      );
    }

    return _success(
      LocalActionIds.makeCall,
      LocalIntentCategory.communication,
      arguments: {
        'contactName': contact,
      },
      confidence: 0.95,
      requiresConfirmation: true,
      requiresUnlockedDevice: true,
      message: 'I understood that you want to call $contact.',
    );
  }

  // ---------------------------------------------------------------------------
  // NOTES
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseNotes(String text) {
    final patterns = [
      RegExp(r'^(?:create|add|write)\s+(?:a\s+)?note\s*[:\-]?\s*(.*)$'),
      RegExp(r'^(?:save|remember)\s+(?:this|that)\s+(?:as\s+)?note\s*[:\-]?\s*(.*)$'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);

      if (match == null) {
        continue;
      }

      final content = match.group(1)?.trim() ?? '';

      if (content.isEmpty) {
        return _needsInformation(
          LocalActionIds.createNote,
          LocalIntentCategory.organizer,
          ['content'],
          'What would you like me to write in the note?',
        );
      }

      return _success(
        LocalActionIds.createNote,
        LocalIntentCategory.organizer,
        arguments: {
          'content': content,
          'title': _generateNoteTitle(content),
          'source': 'voice_or_text',
        },
        confidence: 0.95,
        message: 'I understood your note.',
      );
    }

    return null;
  }

  _ParsedIntent? _parseReadNotes(String text) {
    if (!RegExp(
      r'^(?:read|show|list)\s+(?:my\s+)?notes$',
    ).hasMatch(text)) {
      return null;
    }

    return _success(
      LocalActionIds.readNotes,
      LocalIntentCategory.organizer,
      confidence: 0.96,
      message: 'I understood that you want to read your notes.',
    );
  }

  // ---------------------------------------------------------------------------
  // TO-DO
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseTodo(String text) {
    final createPatterns = [
      RegExp(r'^(?:add|create)\s+(?:a\s+)?todo\s*[:\-]?\s*(.*)$'),
      RegExp(r'^(?:add|create)\s+(?:a\s+)?task\s*[:\-]?\s*(.*)$'),
      RegExp(r'^add\s+to\s+(?:my\s+)?todo\s*[:\-]?\s*(.*)$'),
    ];

    for (final pattern in createPatterns) {
      final match = pattern.firstMatch(text);

      if (match == null) {
        continue;
      }

      final title = match.group(1)?.trim() ?? '';

      if (title.isEmpty) {
        return _needsInformation(
          LocalActionIds.createTodo,
          LocalIntentCategory.organizer,
          ['title'],
          'What task should I add?',
        );
      }

      return _success(
        LocalActionIds.createTodo,
        LocalIntentCategory.organizer,
        arguments: {
          'title': title,
        },
        confidence: 0.94,
        message: 'I understood your task.',
      );
    }

    if (RegExp(
      r'^(?:show|list|read)\s+(?:my\s+)?(?:todos|to-do list|tasks)$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.listTodos,
        LocalIntentCategory.organizer,
        confidence: 0.94,
        message: 'I understood that you want to see your tasks.',
      );
    }

    final completePattern = RegExp(
      r'^(?:complete|finish|mark as done)\s+(.+)$',
    );

    final completeMatch = completePattern.firstMatch(text);

    if (completeMatch != null) {
      final title = completeMatch.group(1)?.trim() ?? '';

      if (title.isEmpty) {
        return _needsInformation(
          LocalActionIds.completeTodo,
          LocalIntentCategory.organizer,
          ['task'],
          'Which task should I mark as completed?',
        );
      }

      return _success(
        LocalActionIds.completeTodo,
        LocalIntentCategory.organizer,
        arguments: {
          'title': title,
        },
        confidence: 0.90,
        message: 'I understood that you want to complete a task.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // OPEN INSTALLED APPLICATION
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseOpenApp(String text) {
    final pattern = RegExp(
      r'^(?:please\s+)?(?:open|launch|start)\s+(.+)$',
    );

    final match = pattern.firstMatch(text);

    if (match == null) {
      return null;
    }

    var appName = match.group(1)?.trim() ?? '';

    appName = appName.replaceFirst(
      RegExp(r'^(?:my|the)\s+'),
      '',
    );

    if (appName.isEmpty) {
      return _needsInformation(
        LocalActionIds.openApp,
        LocalIntentCategory.application,
        ['application'],
        'Which application should I open?',
      );
    }

    return _success(
      LocalActionIds.openApp,
      LocalIntentCategory.application,
      arguments: {
        'appName': appName,
      },
      confidence: 0.90,
      message: 'I understood that you want to open $appName.',
    );
  }

  // ---------------------------------------------------------------------------
  // BLUETOOTH
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseBluetooth(String text) {
    if (RegExp(
      r'^(?:turn on|enable|switch on)\s+bluetooth$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.enableBluetooth,
        LocalIntentCategory.deviceControl,
        confidence: 0.97,
        message: 'I understood that you want to enable Bluetooth.',
      );
    }

    if (RegExp(
      r'^(?:turn off|disable|switch off)\s+bluetooth$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.disableBluetooth,
        LocalIntentCategory.deviceControl,
        confidence: 0.97,
        message: 'I understood that you want to disable Bluetooth.',
      );
    }

    final connectPattern = RegExp(
      r'^(?:connect|pair)\s+(?:to\s+)?(.+)$',
    );

    final match = connectPattern.firstMatch(text);

    if (match != null) {
      final device = match.group(1)?.trim() ?? '';

      if (device.isEmpty) {
        return _needsInformation(
          LocalActionIds.connectBluetoothDevice,
          LocalIntentCategory.deviceControl,
          ['device'],
          'Which Bluetooth device should I connect to?',
        );
      }

      return _success(
        LocalActionIds.connectBluetoothDevice,
        LocalIntentCategory.deviceControl,
        arguments: {
          'deviceName': device,
        },
        confidence: 0.88,
        message: 'I understood your Bluetooth connection request.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // FLASHLIGHT
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseFlashlight(String text) {
    if (RegExp(
      r'^(?:turn on|switch on|enable)\s+'
      r'(?:the\s+)?(?:flashlight|torch)$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.enableFlashlight,
        LocalIntentCategory.deviceControl,
        confidence: 0.97,
        message: 'I understood that you want to turn on the flashlight.',
      );
    }

    if (RegExp(
      r'^(?:turn off|switch off|disable)\s+'
      r'(?:the\s+)?(?:flashlight|torch)$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.disableFlashlight,
        LocalIntentCategory.deviceControl,
        confidence: 0.97,
        message: 'I understood that you want to turn off the flashlight.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // DO NOT DISTURB
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseDnd(String text) {
    if (RegExp(
      r'^(?:turn on|enable|activate)\s+'
      r'(?:do not disturb|dnd)$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.enableDnd,
        LocalIntentCategory.deviceControl,
        confidence: 0.96,
        requiresConfirmation: true,
        message: 'I understood that you want to enable Do Not Disturb.',
      );
    }

    if (RegExp(
      r'^(?:turn off|disable|deactivate)\s+'
      r'(?:do not disturb|dnd)$',
    ).hasMatch(text)) {
      return _success(
        LocalActionIds.disableDnd,
        LocalIntentCategory.deviceControl,
        confidence: 0.96,
        requiresConfirmation: true,
        message: 'I understood that you want to disable Do Not Disturb.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // SILENT MODE
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseSilentMode(String text) {
    if (!RegExp(
      r'^(?:turn on|enable|switch to)\s+'
      r'(?:silent|silent mode)$',
    ).hasMatch(text)) {
      return null;
    }

    return _success(
      LocalActionIds.enableSilentMode,
      LocalIntentCategory.deviceControl,
      confidence: 0.95,
      requiresConfirmation: true,
      message: 'I understood that you want silent mode.',
    );
  }

  // ---------------------------------------------------------------------------
  // NOTIFICATIONS
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseNotifications(String text) {
    if (!RegExp(
      r'^(?:read|show|check|tell me)\s+'
      r'(?:my\s+)?(?:notifications|recent notifications)$',
    ).hasMatch(text)) {
      return null;
    }

    return _success(
      LocalActionIds.readNotifications,
      LocalIntentCategory.notification,
      confidence: 0.95,
      message: 'I understood that you want to read your notifications.',
    );
  }

  // ---------------------------------------------------------------------------
  // WEATHER
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseWeather(String text) {
    if (!RegExp(
      r'^(?:(?:what is|tell me|check)\s+)?'
      r'(?:the\s+)?weather(?:\s+today)?$',
    ).hasMatch(text)) {
      return null;
    }

    return _success(
      LocalActionIds.checkWeather,
      LocalIntentCategory.internet,
      arguments: {
        'location': null,
      },
      confidence: 0.94,
      requiresInternet: true,
      message: 'I understood that you want to check the weather.',
    );
  }

  // ---------------------------------------------------------------------------
  // INTERNET SEARCH
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseInternetSearch(String text) {
    final patterns = [
      RegExp(r'^(?:search|google)\s+(?:for\s+)?(.+)$'),
      RegExp(r'^look up\s+(.+)$'),
      RegExp(r'^find information about\s+(.+)$'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);

      if (match == null) {
        continue;
      }

      final query = match.group(1)?.trim() ?? '';

      if (query.isEmpty) {
        return _needsInformation(
          LocalActionIds.searchInternet,
          LocalIntentCategory.internet,
          ['query'],
          'What would you like me to search for?',
          requiresInternet: true,
        );
      }

      return _success(
        LocalActionIds.searchInternet,
        LocalIntentCategory.internet,
        arguments: {
          'query': query,
        },
        confidence: 0.92,
        requiresInternet: true,
        message: 'I understood your internet search request.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // ROUTINES
  // ---------------------------------------------------------------------------

  _ParsedIntent? _parseRoutine(String text) {
    final patterns = [
      RegExp(r'^(?:start|run|activate)\s+(?:my\s+)?routine\s+(.+)$'),
      RegExp(r'^(?:start|run)\s+(?:my\s+)?(.+)\s+routine$'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);

      if (match == null) {
        continue;
      }

      final name = match.group(1)?.trim() ?? '';

      if (name.isEmpty) {
        return _needsInformation(
          LocalActionIds.startRoutine,
          LocalIntentCategory.routine,
          ['routineName'],
          'Which routine should I start?',
        );
      }

      return _success(
        LocalActionIds.startRoutine,
        LocalIntentCategory.routine,
        arguments: {
          'routineName': name,
        },
        confidence: 0.92,
        message: 'I understood that you want to start $name.',
      );
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // EXTRACTION HELPERS
  // ---------------------------------------------------------------------------

  /// Extracts a simple duration in seconds.
  ///
  /// Supported examples:
  /// - 5 minutes
  /// - 2 hours
  /// - 30 seconds
  /// - 1 hour 20 minutes
  /// - 90 sec
  int? _parseDurationSeconds(String text) {
    final pattern = RegExp(
      r'(\d+)\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)',
    );

    final matches = pattern.allMatches(text);

    if (matches.isEmpty) {
      return null;
    }

    var totalSeconds = 0;
    var matchedLength = 0;

    for (final match in matches) {
      final amount = int.tryParse(match.group(1) ?? '');

      if (amount == null) {
        return null;
      }

      final unit = match.group(2)!.toLowerCase();

      if (unit.startsWith('h')) {
        totalSeconds += amount * 3600;
      } else if (unit.startsWith('m')) {
        totalSeconds += amount * 60;
      } else {
        totalSeconds += amount;
      }

      matchedLength += match.group(0)!.length;
    }

    // Reject text that contains unsupported extra content.
    final cleaned = text.replaceAll(pattern, '').trim();

    if (cleaned.isNotEmpty || matchedLength == 0) {
      return null;
    }

    return totalSeconds;
  }

  /// Extracts basic date and recurrence expressions from reminder text.
  ///
  /// This intentionally returns text rather than guessing a DateTime.
  /// A dedicated scheduling service must resolve dates, time zones,
  /// recurrence rules and daylight-saving behaviour.
  _ExtractedSchedule _extractScheduleInformation(String text) {
    final datePattern = RegExp(
      r'\b(?:today|tomorrow|tonight|'
      r'monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
      caseSensitive: false,
    );

    final timePattern = RegExp(
      r'\b(?:at\s+)?\d{1,2}(?::\d{2})?\s*'
      r'(?:am|pm)\b',
      caseSensitive: false,
    );

    final dateMatch = datePattern.firstMatch(text);
    final timeMatch = timePattern.firstMatch(text);

    final pieces = <String>[];

    if (dateMatch != null) {
      pieces.add(dateMatch.group(0)!);
    }

    if (timeMatch != null) {
      pieces.add(timeMatch.group(0)!);
    }

    var remaining = text;

    if (dateMatch != null) {
      remaining = remaining.replaceRange(
        dateMatch.start,
        dateMatch.end,
        '',
      );
    }

    if (timeMatch != null) {
      // Recalculate because removing the date can shift the time range.
      final updatedTimeMatch = timePattern.firstMatch(remaining);

      if (updatedTimeMatch != null) {
        remaining = remaining.replaceRange(
          updatedTimeMatch.start,
          updatedTimeMatch.end,
          '',
        );
      }
    }

    remaining = remaining
        .replaceAll(RegExp(r'\b(on|at|by)\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return _ExtractedSchedule(
      remainingText: remaining,
      dateTimeText: pieces.isEmpty ? null : pieces.join(' '),
    );
  }

  String? _extractRecurrence(String text) {
    final patterns = [
      RegExp(r'\bevery day\b'),
      RegExp(r'\bdaily\b'),
      RegExp(r'\bevery week\b'),
      RegExp(r'\bweekly\b'),
      RegExp(r'\bevery month\b'),
      RegExp(r'\bmonthly\b'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);

      if (match != null) {
        final value = match.group(0)!.toLowerCase();

        if (value == 'daily' || value == 'every day') {
          return 'daily';
        }

        if (value == 'weekly' || value == 'every week') {
          return 'weekly';
        }

        return 'monthly';
      }
    }

    return 'none';
  }

  String _generateNoteTitle(String content) {
    final cleaned = content
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.length <= 45) {
      return cleaned;
    }

    return '${cleaned.substring(0, 42)}...';
  }

  // ---------------------------------------------------------------------------
  // CONNECTIVITY
  // ---------------------------------------------------------------------------

  Future<bool?> _checkInternetAvailability() async {
    final service = _connectivityService;

    if (service == null) {
      return null;
    }

    if (service.isDisposed) {
      return null;
    }

    try {
      if (service.isUnknown) {
        await service.refresh();
      }

      return service.hasInternet;
    } catch (error) {
      debugPrint(
        'LocalAIService connectivity check failed: $error',
      );

      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // RESULT BUILDERS
  // ---------------------------------------------------------------------------

  _ParsedIntent _success(
      String actionId,
      LocalIntentCategory category, {
        Map<String, dynamic> arguments = const {},
        double confidence = 0.90,
        bool requiresInternet = false,
        bool requiresConfirmation = false,
        bool requiresUnlockedDevice = false,
        String message = 'Command understood.',
      }) {
    return _ParsedIntent(
      status: LocalAIStatus.success,
      actionId: actionId,
      category: category,
      confidence: confidence,
      arguments: arguments,
      requiresInternet: requiresInternet,
      requiresConfirmation: requiresConfirmation,
      requiresUnlockedDevice: requiresUnlockedDevice,
      message: message,
    );
  }

  _ParsedIntent _needsInformation(
      String actionId,
      LocalIntentCategory category,
      List<String> missingInformation,
      String message, {
        bool requiresInternet = false,
        bool requiresConfirmation = false,
      }) {
    return _ParsedIntent(
      status: LocalAIStatus.needsMoreInformation,
      actionId: actionId,
      category: category,
      confidence: 0.85,
      arguments: const {},
      requiresInternet: requiresInternet,
      requiresConfirmation: requiresConfirmation,
      requiresUnlockedDevice: false,
      missingInformation: missingInformation,
      message: message,
    );
  }

  LocalAIResult _baseResult({
    required LocalAIStatus status,
    required String original,
    required String normalized,
    required String message,
    required CommandInputSource inputSource,
  }) {
    return LocalAIResult(
      status: status,
      originalCommand: original,
      normalizedCommand: normalized,
      actionId: LocalActionIds.unknown,
      category: LocalIntentCategory.unknown,
      confidence: 0,
      arguments: const {},
      requiresInternet: false,
      requiresConfirmation: false,
      requiresUnlockedDevice: false,
      message: message,
      inputSource: inputSource,
    );
  }

  LocalAIResult _errorResult(
      String original,
      String message,
      CommandInputSource inputSource, {
        String? normalized,
      }) {
    return _baseResult(
      status: LocalAIStatus.error,
      original: original,
      normalized: normalized ?? normalizeCommand(original),
      message: message,
      inputSource: inputSource,
    );
  }

  /// Releases resources.
  ///
  /// This service currently owns no streams, timers or native resources.
  void dispose() {
    _isDisposed = true;
  }
}

/// Internal parsed intent representation.
class _ParsedIntent {
  const _ParsedIntent({
    required this.status,
    required this.actionId,
    required this.category,
    required this.confidence,
    required this.arguments,
    required this.requiresInternet,
    required this.requiresConfirmation,
    required this.requiresUnlockedDevice,
    required this.message,
    this.missingInformation = const [],
  });

  final LocalAIStatus status;
  final String actionId;
  final LocalIntentCategory category;
  final double confidence;
  final Map<String, dynamic> arguments;
  final bool requiresInternet;
  final bool requiresConfirmation;
  final bool requiresUnlockedDevice;
  final String message;
  final List<String> missingInformation;
}

/// Internal schedule extraction result.
class _ExtractedSchedule {
  const _ExtractedSchedule({
    required this.remainingText,
    required this.dateTimeText,
  });

  final String remainingText;
  final String? dateTimeText;
}
