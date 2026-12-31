import 'package:flutter/foundation.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../data/database/app_database.dart';
import '../../../services/native_bridge_service.dart';

// ============================================================================
// LANGUAGE MODEL
// ============================================================================

@immutable
class SpeechLanguage {
  const SpeechLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.localeTag,
    required this.isSupportedByApp,
    this.isDefault = false,
  });

  /// Internal application language code.
  /// Example: en, ta, hi, ml, te
  final String code;

  /// English display name.
  final String name;

  /// Name displayed in its native language.
  final String nativeName;

  /// Locale identifier used by Android speech services.
  /// Example: en-IN, ta-IN
  final String localeTag;

  final bool isSupportedByApp;
  final bool isDefault;
}

// ============================================================================
// LANGUAGE AVAILABILITY
// ============================================================================

enum SpeechLanguageAvailability {
  available,
  appSupported,
  offlineUnavailable,
  unsupported,
  unknown,
}

// ============================================================================
// LANGUAGE CHECK RESULT
// ============================================================================

@immutable
class SpeechLanguageCheckResult {
  const SpeechLanguageCheckResult({
    required this.language,
    required this.availability,
    required this.message,
    this.supportsOfflineRecognition = false,
    this.supportsOnlineRecognition = false,
  });

  final SpeechLanguage language;
  final SpeechLanguageAvailability availability;
  final String message;

  final bool supportsOfflineRecognition;
  final bool supportsOnlineRecognition;

  bool get isAvailable =>
      availability == SpeechLanguageAvailability.available;

  bool get isOfflineAvailable =>
      supportsOfflineRecognition;

  bool get isSupportedByApp =>
      language.isSupportedByApp;
}

// ============================================================================
// SPEECH LANGUAGE SETTINGS RESULT
// ============================================================================

@immutable
class SpeechLanguageSettingsResult {
  const SpeechLanguageSettingsResult({
    required this.isSuccess,
    required this.message,
    this.settings,
  });

  final bool isSuccess;
  final String message;
  final AssistantSettings? settings;
}

// ============================================================================
// SPEECH LANGUAGE SERVICE
// ============================================================================

class SpeechLanguageService {
  SpeechLanguageService({
    required this._settingsRepository,
    required this._nativeBridge,
  });

  final SettingsRepository _settingsRepository;
  final NativeBridgeService _nativeBridge;

  // ==========================================================================
  // SUPPORTED LANGUAGES
  // ==========================================================================

  static const List<SpeechLanguage> supportedLanguages = [
    SpeechLanguage(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      localeTag: 'en-IN',
      isSupportedByApp: true,
      isDefault: true,
    ),
    SpeechLanguage(
      code: 'ta',
      name: 'Tamil',
      nativeName: 'தமிழ்',
      localeTag: 'ta-IN',
      isSupportedByApp: true,
    ),
    SpeechLanguage(
      code: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      localeTag: 'hi-IN',
      isSupportedByApp: true,
    ),
    SpeechLanguage(
      code: 'ml',
      name: 'Malayalam',
      nativeName: 'മലയാളം',
      localeTag: 'ml-IN',
      isSupportedByApp: true,
    ),
    SpeechLanguage(
      code: 'te',
      name: 'Telugu',
      nativeName: 'తెలుగు',
      localeTag: 'te-IN',
      isSupportedByApp: true,
    ),
  ];

  static const String defaultLanguageCode = 'en';

  // ==========================================================================
  // GETTERS
  // ==========================================================================

  List<SpeechLanguage> get languages =>
      List.unmodifiable(supportedLanguages);

  List<String> get supportedLanguageCodes =>
      supportedLanguages.map((language) => language.code).toList();

  SpeechLanguage? getLanguage(String languageCode) {
    final code = _normalizeLanguageCode(languageCode);

    for (final language in supportedLanguages) {
      if (language.code == code) {
        return language;
      }
    }

    return null;
  }

  bool isLanguageSupported(String languageCode) {
    return getLanguage(languageCode) != null;
  }

  // ==========================================================================
  // LANGUAGE CODE NORMALIZATION
  // ==========================================================================

  String _normalizeLanguageCode(String languageCode) {
    final value = languageCode
        .trim()
        .replaceAll('_', '-')
        .toLowerCase();

    if (value.isEmpty) return '';

    // Accept both "ta" and "ta-IN".
    final parts = value.split('-');

    return parts.first;
  }

  // ==========================================================================
  // CURRENT SETTINGS
  // ==========================================================================

  Future<AssistantSettings?> getCurrentSettings() async {
    return _settingsRepository.getSettings();
  }

  Future<String> getCurrentRecognitionLanguage() async {
    final settings = await getCurrentSettings();

    if (settings == null) {
      return defaultLanguageCode;
    }

    final language = getLanguage(
      settings.speechRecognitionLanguage,
    );

    return language?.code ?? defaultLanguageCode;
  }

  Future<String> getCurrentTextToSpeechLanguage() async {
    final settings = await getCurrentSettings();

    if (settings == null) {
      return defaultLanguageCode;
    }

    final language = getLanguage(
      settings.textToSpeechLanguage,
    );

    return language?.code ?? defaultLanguageCode;
  }

  Future<SpeechLanguage?> getCurrentRecognitionLanguageInfo() async {
    final code = await getCurrentRecognitionLanguage();

    return getLanguage(code);
  }

  Future<SpeechLanguage?> getCurrentTextToSpeechLanguageInfo() async {
    final code = await getCurrentTextToSpeechLanguage();

    return getLanguage(code);
  }

  // ==========================================================================
  // UPDATE BOTH LANGUAGES
  // ==========================================================================

  Future<SpeechLanguageSettingsResult> updateLanguage(
      String languageCode,
      ) async {
    final language = getLanguage(languageCode);

    if (language == null) {
      return const SpeechLanguageSettingsResult(
        isSuccess: false,
        message: 'This language is not supported by Kutty.',
      );
    }

    final result = await _settingsRepository.updateLanguage(
      languageCode: language.code,
    );

    if (!result.isSuccess) {
      return SpeechLanguageSettingsResult(
        isSuccess: false,
        message: result.message ?? 'Unable to update language.',
      );
    }

    return SpeechLanguageSettingsResult(
      isSuccess: true,
      message: '${language.name} selected successfully.',
      settings: result.data,
    );
  }

  // ==========================================================================
  // UPDATE SPEECH RECOGNITION AND TTS SEPARATELY
  // ==========================================================================

  Future<SpeechLanguageSettingsResult> updateSpeechLanguages({
    required String recognitionLanguage,
    required String textToSpeechLanguage,
  }) async {
    final recognition = getLanguage(recognitionLanguage);
    final speech = getLanguage(textToSpeechLanguage);

    if (recognition == null || speech == null) {
      return const SpeechLanguageSettingsResult(
        isSuccess: false,
        message: 'Please select supported recognition and speech languages.',
      );
    }

    final result = await _settingsRepository.updateSpeechLanguages(
      recognitionLanguage: recognition.code,
      textToSpeechLanguage: speech.code,
    );

    if (!result.isSuccess) {
      return SpeechLanguageSettingsResult(
        isSuccess: false,
        message: result.message ??
            'Unable to update speech language settings.',
      );
    }

    return SpeechLanguageSettingsResult(
      isSuccess: true,
      message:
      'Recognition: ${recognition.name}. Speech: ${speech.name}.',
      settings: result.data,
    );
  }

  // ==========================================================================
  // OFFLINE RECOGNITION AVAILABILITY
  // ==========================================================================

  /// Starts a real recognition session using the configured language.
  ///
  /// Android must verify that an offline recognition engine and model
  /// are available. This method does not assume that app support means
  /// offline availability.
  ///
  /// A successful result means Android accepted the session request.
  /// It does not guarantee that the recognizer will return a transcript.
  Future<NativeBridgeResult<void>> startRecognition({
    String? languageCode,
    bool requireOffline = true,
  }) async {
    final code = languageCode == null
        ? await getCurrentRecognitionLanguage()
        : _normalizeLanguageCode(languageCode);

    final language = getLanguage(code);

    if (language == null) {
      return NativeBridgeResult.failure(
        status: NativeBridgeStatus.invalidArguments,
        message: 'The selected speech language is not supported.',
        errorCode: 'UNSUPPORTED_SPEECH_LANGUAGE',
      );
    }

    if (!_nativeBridge.isSupportedPlatform) {
      return NativeBridgeResult.failure(
        status: NativeBridgeStatus.unsupportedPlatform,
        message: 'Speech recognition is not supported on this platform.',
        errorCode: 'UNSUPPORTED_PLATFORM',
      );
    }

    return _nativeBridge.startSpeechRecognition(
      languageCode: language.localeTag,
      requireOffline: requireOffline,
    );
  }

  // ==========================================================================
  // STOP RECOGNITION
  // ==========================================================================

  Future<NativeBridgeResult<void>> stopRecognition() {
    return _nativeBridge.stopSpeechRecognition();
  }

  // ==========================================================================
  // LANGUAGE CHECK BEFORE STARTING RECOGNITION
  // ==========================================================================

  /// This performs an application-level check only.
  ///
  /// Android does not expose an offline language inventory through the
  /// current NativeBridgeService contract. Actual offline availability
  /// is therefore verified when startRecognition(requireOffline: true)
  /// is called.
  Future<SpeechLanguageCheckResult> checkLanguage({
    required String languageCode,
    bool requireOffline = true,
  }) async {
    final language = getLanguage(languageCode);

    if (language == null) {
      return SpeechLanguageCheckResult(
        language: SpeechLanguage(
          code: languageCode,
          name: languageCode,
          nativeName: languageCode,
          localeTag: languageCode,
          isSupportedByApp: false,
        ),
        availability: SpeechLanguageAvailability.unsupported,
        message: 'This language is not supported by Kutty.',
      );
    }

    if (!_nativeBridge.isSupportedPlatform) {
      return SpeechLanguageCheckResult(
        language: language,
        availability: SpeechLanguageAvailability.unknown,
        message: 'Speech recognition is unavailable on this platform.',
      );
    }

    return SpeechLanguageCheckResult(
      language: language,
      availability: SpeechLanguageAvailability.appSupported,
      message: requireOffline
          ? 'Kutty supports this language. Android will verify offline speech model availability when recognition starts.'
          : 'Kutty supports this language. Android will use the configured recognition service.',
    );
  }

  // ==========================================================================
  // VOICE PREFERENCES
  // ==========================================================================

  Future<String> getVoiceGender() async {
    final settings = await getCurrentSettings();

    final gender = settings?.voiceGender.toLowerCase();

    if (gender == 'female') return 'female';

    return 'male';
  }

  Future<String?> getVoiceId() async {
    final settings = await getCurrentSettings();

    return settings?.voiceId;
  }

  Future<double> getSpeechSpeed() async {
    final settings = await getCurrentSettings();

    final speed = settings?.speechSpeed ?? 1.0;

    return speed.clamp(0.5, 2.0).toDouble();
  }

  Future<double> getSpeechVolume() async {
    final settings = await getCurrentSettings();

    final volume = settings?.speechVolume ?? 1.0;

    return volume.clamp(0.0, 1.0).toDouble();
  }

  Future<bool> isVoiceEnabled() async {
    final settings = await getCurrentSettings();

    return settings?.voiceEnabled ?? true;
  }

  Future<bool> isSpeechInterruptible() async {
    final settings = await getCurrentSettings();

    return settings?.interruptibleSpeechEnabled ?? true;
  }

  // ==========================================================================
  // COMPLETE VOICE PREFERENCES
  // ==========================================================================

  Future<SpeechVoicePreferences> getVoicePreferences() async {
    final settings = await getCurrentSettings();

    return SpeechVoicePreferences(
      recognitionLanguage:
      settings?.speechRecognitionLanguage ?? defaultLanguageCode,
      textToSpeechLanguage:
      settings?.textToSpeechLanguage ?? defaultLanguageCode,
      voiceGender: settings?.voiceGender ?? 'male',
      voiceId: settings?.voiceId,
      speechSpeed: settings?.speechSpeed ?? 1.0,
      speechVolume: settings?.speechVolume ?? 1.0,
      voiceEnabled: settings?.voiceEnabled ?? true,
      interruptible: settings?.interruptibleSpeechEnabled ?? true,
    );
  }

// ==========================================================================
// VOICE PREFERENCES MODEL
// ==========================================================================

// This service reads voice preferences from SettingsRepository.
// Updating them remains the responsibility of SettingsRepository.
}

// ============================================================================
// VOICE PREFERENCES MODEL
// ============================================================================

@immutable
class SpeechVoicePreferences {
  const SpeechVoicePreferences({
    required this.recognitionLanguage,
    required this.textToSpeechLanguage,
    required this.voiceGender,
    required this.speechSpeed,
    required this.speechVolume,
    required this.voiceEnabled,
    required this.interruptible,
    this.voiceId,
  });

  final String recognitionLanguage;
  final String textToSpeechLanguage;
  final String voiceGender;
  final String? voiceId;
  final double speechSpeed;
  final double speechVolume;
  final bool voiceEnabled;
  final bool interruptible;

  bool get isMaleVoice => voiceGender == 'male';

  bool get isFemaleVoice => voiceGender == 'female';

  SpeechVoicePreferences copyWith({
    String? recognitionLanguage,
    String? textToSpeechLanguage,
    String? voiceGender,
    String? voiceId,
    double? speechSpeed,
    double? speechVolume,
    bool? voiceEnabled,
    bool? interruptible,
  }) {
    return SpeechVoicePreferences(
      recognitionLanguage:
      recognitionLanguage ?? this.recognitionLanguage,
      textToSpeechLanguage:
      textToSpeechLanguage ?? this.textToSpeechLanguage,
      voiceGender: voiceGender ?? this.voiceGender,
      voiceId: voiceId ?? this.voiceId,
      speechSpeed: speechSpeed ?? this.speechSpeed,
      speechVolume: speechVolume ?? this.speechVolume,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      interruptible: interruptible ?? this.interruptible,
    );
  }
}
