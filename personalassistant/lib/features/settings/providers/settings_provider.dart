import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/settings_repository.dart';
import '../models/assistant_settings_model.dart';

enum SettingsLoadStatus {
  initial,
  loading,
  loaded,
  updating,
  error,
}

class SettingsProvider extends ChangeNotifier {
  SettingsProvider({
    required SettingsRepository repository,
  }) : _repository = repository;

  final SettingsRepository _repository;

  AssistantSettingsModel? _settings;

  SettingsLoadStatus _loadStatus = SettingsLoadStatus.initial;

  String? _errorMessage;
  String? _successMessage;

  bool _isInitialized = false;
  bool _disposed = false;

  Future<bool>? _initializeFuture;
  Future<bool>? _refreshFuture;
  int _operationVersion = 0;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  AssistantSettingsModel? get settings => _settings;

  SettingsLoadStatus get loadStatus => _loadStatus;

  String? get errorMessage => _errorMessage;

  String? get successMessage => _successMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == SettingsLoadStatus.loading;

  bool get isUpdating => _loadStatus == SettingsLoadStatus.updating;

  bool get hasError => _errorMessage != null;

  bool get hasSuccessMessage => _successMessage != null;

  bool get hasSettings => _settings != null;

  bool get isLoaded => _loadStatus == SettingsLoadStatus.loaded;

  bool get isInitial => _loadStatus == SettingsLoadStatus.initial;

  bool get isReady =>
      _isInitialized && _settings != null;

  bool get isBusy => isLoading || isUpdating;

  // ---------------------------------------------------------------------------
  // Assistant identity
  // ---------------------------------------------------------------------------

  String get assistantName =>
      _settings?.assistantName ??
          SettingsRepository.defaultAssistantName;

  String get wakePhrase =>
      _settings?.wakePhrase ??
          SettingsRepository.defaultWakePhrase;

  String get languageCode =>
      _settings?.languageCode ??
          SettingsRepository.defaultLanguageCode;

  String get speechRecognitionLanguage =>
      _settings?.speechRecognitionLanguage ??
          SettingsRepository.defaultSpeechRecognitionLanguage;

  String get textToSpeechLanguage =>
      _settings?.textToSpeechLanguage ??
          SettingsRepository.defaultTextToSpeechLanguage;

  // ---------------------------------------------------------------------------
  // Voice
  // ---------------------------------------------------------------------------

  String get voiceGender =>
      _settings?.voiceGender ??
          SettingsRepository.defaultVoiceGender;

  String? get voiceId => _settings?.voiceId;

  double get speechSpeed =>
      _settings?.speechSpeed ??
          SettingsRepository.defaultSpeechSpeed;

  double get speechVolume =>
      _settings?.speechVolume ??
          SettingsRepository.defaultSpeechVolume;

  bool get voiceEnabled =>
      _settings?.voiceEnabled ?? true;

  bool get interruptibleSpeechEnabled =>
      _settings?.interruptibleSpeechEnabled ?? true;

  // ---------------------------------------------------------------------------
  // Wake word
  // ---------------------------------------------------------------------------

  bool get wakeWordEnabled =>
      _settings?.wakeWordEnabled ?? false;

  bool get backgroundListeningEnabled =>
      _settings?.backgroundListeningEnabled ?? false;

  bool get autoResumeListening =>
      _settings?.autoResumeListening ?? false;

  bool get activationFeedbackEnabled =>
      _settings?.activationFeedbackEnabled ?? true;

  // ---------------------------------------------------------------------------
  // Greeting
  // ---------------------------------------------------------------------------

  bool get greetingEnabled =>
      _settings?.greetingEnabled ?? true;

  bool get spokenGreetingEnabled =>
      _settings?.spokenGreetingEnabled ?? true;

  bool get useCustomGreeting =>
      _settings?.useCustomGreeting ?? false;

  String? get customGreeting => _settings?.customGreeting;

  // ---------------------------------------------------------------------------
  // Appearance
  // ---------------------------------------------------------------------------

  String get themeMode =>
      _settings?.themeMode ??
          SettingsRepository.defaultThemeMode;

  String get accentColor =>
      _settings?.accentColor ??
          SettingsRepository.defaultAccentColor;

  bool get compactLayoutEnabled =>
      _settings?.compactLayoutEnabled ?? false;

  bool get animationsEnabled =>
      _settings?.animationsEnabled ?? true;

  // ---------------------------------------------------------------------------
  // Connectivity
  // ---------------------------------------------------------------------------

  bool get preferOfflineMode =>
      _settings?.preferOfflineMode ?? true;

  bool get allowInternetFeatures =>
      _settings?.allowInternetFeatures ?? true;

  bool get announceConnectivityChanges =>
      _settings?.announceConnectivityChanges ?? false;

  // ---------------------------------------------------------------------------
  // Privacy
  // ---------------------------------------------------------------------------

  bool get saveCommandHistory =>
      _settings?.saveCommandHistory ?? true;

  bool get saveVoiceTranscripts =>
      _settings?.saveVoiceTranscripts ?? false;

  bool get hideSensitiveHistory =>
      _settings?.hideSensitiveHistory ?? true;

  bool get autoClearHistory =>
      _settings?.autoClearHistory ?? false;

  int get historyRetentionDays =>
      _settings?.historyRetentionDays ??
          SettingsRepository.defaultHistoryRetentionDays;

  // ---------------------------------------------------------------------------
  // Action confirmation
  // ---------------------------------------------------------------------------

  bool get confirmCalls =>
      _settings?.confirmCalls ?? true;

  bool get confirmMessages =>
      _settings?.confirmMessages ?? true;

  bool get confirmSensitiveActions =>
      _settings?.confirmSensitiveActions ?? true;

  bool get confirmCustomCommands =>
      _settings?.confirmCustomCommands ?? true;

  bool get rejectUnknownCommands =>
      _settings?.rejectUnknownCommands ?? true;

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  bool get notificationAnnouncementsEnabled =>
      _settings?.notificationAnnouncementsEnabled ?? false;

  bool get readNotificationsAloud =>
      _settings?.readNotificationsAloud ?? false;

  bool get hideSensitiveNotifications =>
      _settings?.hideSensitiveNotifications ?? true;

  // ---------------------------------------------------------------------------
  // Dashboard
  // ---------------------------------------------------------------------------

  String get lastDashboardTab =>
      _settings?.lastDashboardTab ?? 'home';

  bool get showAssistantSuggestions =>
      _settings?.showAssistantSuggestions ?? true;

  // ---------------------------------------------------------------------------
  // Internal state
  // ---------------------------------------------------------------------------

  void _setStatus(SettingsLoadStatus status) {
    if (_disposed) return;

    _loadStatus = status;
    notifyListeners();
  }

  void _setError(String? message) {
    if (_disposed) return;

    _errorMessage = message;
    if (message != null) _successMessage = null;
  }

  void _setSuccess(String? message) {
    if (_disposed) return;

    _successMessage = message;
    if (message != null) _errorMessage = null;
  }

  void _applyDatabaseSettings(AssistantSettings row) {
    if (_disposed) return;

    _settings = AssistantSettingsModel.fromDatabase(row);
    _isInitialized = true;
  }

  bool _canStartOperation() => !_disposed && !isBusy;

  // ---------------------------------------------------------------------------
  // Initialize
  // ---------------------------------------------------------------------------

  /// Loads existing settings or creates default settings for the
  /// currently authenticated local user.
  ///
  /// Existing preferences are never overwritten. Concurrent calls share the
  /// same initialization future instead of issuing duplicate database work.
  Future<bool> initialize() {
    if (_disposed) return Future<bool>.value(false);

    if (_isInitialized && _settings != null) {
      return Future<bool>.value(true);
    }

    final pending = _initializeFuture;
    if (pending != null) return pending;

    if (isBusy) return Future<bool>.value(false);

    final future = _initializeInternal();
    _initializeFuture = future;

    return future.whenComplete(() {
      if (identical(_initializeFuture, future)) {
        _initializeFuture = null;
      }
    });
  }

  Future<bool> _initializeInternal() async {
    final operationVersion = ++_operationVersion;

    _setError(null);
    _setSuccess(null);
    _setStatus(SettingsLoadStatus.loading);

    try {
      final result = await _repository.initializeSettings();

      if (_disposed || operationVersion != _operationVersion) return false;

      if (!result.isSuccess || result.data == null) {
        _setError(result.message ?? 'Unable to initialize settings.');
        _setStatus(SettingsLoadStatus.error);
        return false;
      }

      _applyDatabaseSettings(result.data!);
      _setSuccess(result.message);
      _setStatus(SettingsLoadStatus.loaded);
      return true;
    } catch (error) {
      if (_disposed || operationVersion != _operationVersion) return false;

      _setError('Unable to load settings: $error');
      _setStatus(SettingsLoadStatus.error);
      return false;
    }
  }

  /// Reloads settings from the local database.
  ///
  /// If no row exists, the repository creates the current user's defaults.
  /// Concurrent refresh calls share one operation.
  Future<bool> refreshSettings() {
    if (_disposed) return Future<bool>.value(false);

    final pending = _refreshFuture;
    if (pending != null) return pending;

    if (isBusy) return Future<bool>.value(false);

    final future = _refreshInternal();
    _refreshFuture = future;

    return future.whenComplete(() {
      if (identical(_refreshFuture, future)) {
        _refreshFuture = null;
      }
    });
  }

  Future<bool> _refreshInternal() async {
    final operationVersion = ++_operationVersion;

    _setError(null);
    _setSuccess(null);
    _setStatus(SettingsLoadStatus.loading);

    try {
      final row = await _repository.getSettings();

      if (_disposed || operationVersion != _operationVersion) return false;

      if (row == null) {
        final initialized = await _repository.initializeSettings();

        if (_disposed || operationVersion != _operationVersion) {
          return false;
        }

        if (!initialized.isSuccess || initialized.data == null) {
          _setError(initialized.message ?? 'Settings not found.');
          _setStatus(SettingsLoadStatus.error);
          return false;
        }

        _applyDatabaseSettings(initialized.data!);
        _setStatus(SettingsLoadStatus.loaded);
        return true;
      }

      _applyDatabaseSettings(row);
      _setStatus(SettingsLoadStatus.loaded);
      return true;
    } catch (error) {
      if (_disposed || operationVersion != _operationVersion) return false;

      _setError('Unable to refresh settings: $error');
      _setStatus(SettingsLoadStatus.error);
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Common update handler
  // ---------------------------------------------------------------------------

  /// Saves a settings update and replaces the local model only when the
  /// repository confirms success. The repository remains responsible for
  /// validation and for isolating records by the current local user.
  Future<bool> _performUpdate(
      Future<SettingsRepositoryResult<AssistantSettings>> Function() operation,
      ) async {
    if (!_canStartOperation()) return false;

    final operationVersion = ++_operationVersion;

    _setError(null);
    _setSuccess(null);
    _setStatus(SettingsLoadStatus.updating);

    try {
      final result = await operation();

      if (_disposed || operationVersion != _operationVersion) return false;

      if (!result.isSuccess || result.data == null) {
        _setError(result.message ?? 'Unable to update settings.');
        _setStatus(
          _settings == null
              ? SettingsLoadStatus.error
              : SettingsLoadStatus.loaded,
        );
        return false;
      }

      _applyDatabaseSettings(result.data!);
      _setSuccess(result.message ?? 'Settings updated.');
      _setStatus(SettingsLoadStatus.loaded);
      return true;
    } catch (error) {
      if (_disposed || operationVersion != _operationVersion) return false;

      _setError('Unable to update settings: $error');
      _setStatus(
        _settings == null
            ? SettingsLoadStatus.error
            : SettingsLoadStatus.loaded,
      );
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Assistant identity
  // ---------------------------------------------------------------------------

  Future<bool> updateAssistantIdentity({
    required String assistantName,
    required String wakePhrase,
  }) {
    return _performUpdate(
          () => _repository.updateAssistantIdentity(
        assistantName: assistantName,
        wakePhrase: wakePhrase,
      ),
    );
  }

  Future<bool> updateAssistantName(String name) {
    return _performUpdate(
          () => _repository.updateAssistantName(name),
    );
  }

  Future<bool> updateWakePhrase(String phrase) {
    return _performUpdate(
          () => _repository.updateWakePhrase(phrase),
    );
  }

  // ---------------------------------------------------------------------------
  // Language
  // ---------------------------------------------------------------------------

  Future<bool> updateLanguage({
    required String languageCode,
  }) {
    return _performUpdate(
          () => _repository.updateLanguage(
        languageCode: languageCode,
      ),
    );
  }

  Future<bool> updateSpeechLanguages({
    required String recognitionLanguage,
    required String textToSpeechLanguage,
  }) {
    return _performUpdate(
          () => _repository.updateSpeechLanguages(
        recognitionLanguage: recognitionLanguage,
        textToSpeechLanguage: textToSpeechLanguage,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Voice
  // ---------------------------------------------------------------------------

  Future<bool> updateVoiceSettings({
    required String voiceGender,
    String? voiceId,
    required double speechSpeed,
    required double speechVolume,
  }) {
    return _performUpdate(
          () => _repository.updateVoiceSettings(
        voiceGender: voiceGender,
        voiceId: voiceId,
        speechSpeed: speechSpeed,
        speechVolume: speechVolume,
      ),
    );
  }

  Future<bool> updateVoiceEnabled(bool enabled) {
    return _performUpdate(
          () => _repository.updateVoiceEnabled(enabled),
    );
  }

  Future<bool> updateSpeechInterruptible(bool enabled) {
    return _performUpdate(
          () => _repository.updateSpeechInterruptible(enabled),
    );
  }

  // ---------------------------------------------------------------------------
  // Wake word and background listening
  // ---------------------------------------------------------------------------

  Future<bool> updateWakeWordSettings({
    required bool wakeWordEnabled,
    required bool backgroundListeningEnabled,
    required bool autoResumeListening,
    required bool activationFeedbackEnabled,
  }) {
    return _performUpdate(
          () => _repository.updateWakeWordSettings(
        wakeWordEnabled: wakeWordEnabled,
        backgroundListeningEnabled: backgroundListeningEnabled,
        autoResumeListening: autoResumeListening,
        activationFeedbackEnabled: activationFeedbackEnabled,
      ),
    );
  }

  /// Saves wake-word preferences and reconciles the native voice service.
  ///
  /// SettingsProvider deliberately does not depend directly on
  /// VoiceAssistantProvider. The caller supplies the lifecycle callback,
  /// keeping service ownership in the voice layer and avoiding a circular
  /// provider dependency.
  ///
  /// If the service cannot be synchronized, the previous preferences are
  /// restored in the database and the callback is invoked once more so the
  /// native service is reconciled with the restored values.
  Future<bool> updateWakeWordSettingsAndSync({
    required bool wakeWordEnabled,
    required bool backgroundListeningEnabled,
    required bool autoResumeListening,
    required bool activationFeedbackEnabled,
    required Future<bool> Function() synchronizeVoiceService,
  }) async {
    if (_disposed || isBusy) return false;

    // Keep a complete snapshot so a failed service start cannot leave the
    // persisted preference claiming that background listening is active.
    final previous = _settings;
    if (previous == null) {
      _setError('Settings are not loaded. Please refresh and try again.');
      notifyListeners();
      return false;
    }

    final saved = await updateWakeWordSettings(
      wakeWordEnabled: wakeWordEnabled,
      backgroundListeningEnabled: backgroundListeningEnabled,
      autoResumeListening: autoResumeListening,
      activationFeedbackEnabled: activationFeedbackEnabled,
    );
    if (!saved || _disposed) return false;

    bool synchronized;
    try {
      synchronized = await synchronizeVoiceService();
    } catch (error) {
      synchronized = false;
      _setError('Unable to synchronize background listening: $error');
    }

    if (synchronized || _disposed) return synchronized;

    // Roll back only the wake-word preferences; all unrelated settings remain
    // untouched. The model snapshot is the last successfully loaded version.
    final rollback = await updateWakeWordSettings(
      wakeWordEnabled: previous.wakeWordEnabled,
      backgroundListeningEnabled: previous.backgroundListeningEnabled,
      autoResumeListening: previous.autoResumeListening,
      activationFeedbackEnabled: previous.activationFeedbackEnabled,
    );

    if (rollback && !_disposed) {
      try {
        await synchronizeVoiceService();
      } catch (error) {
        debugPrint('Wake-word service rollback synchronization failed: $error');
      }
    }

    if (!_disposed) {
      _setError(
        rollback
            ? 'Wake-word settings were restored because the voice service could not be started or stopped.'
            : 'Voice service synchronization failed and the previous settings could not be restored. Please refresh settings.',
      );
      notifyListeners();
    }
    return false;
  }

  Future<bool> setWakeWordEnabled(bool enabled) {
    return _performUpdate(
          () => _repository.setWakeWordEnabled(enabled),
    );
  }

  Future<bool> setBackgroundListeningEnabled(bool enabled) {
    return _performUpdate(
          () => _repository.setBackgroundListeningEnabled(enabled),
    );
  }

  /// Saves the background-listening preference and synchronizes the native
  /// wake-word service before reporting success.
  ///
  /// Use this method from settings UI controls that enable or disable
  /// background listening. The callback should start the native standby
  /// listener when the saved preferences require it, or stop it otherwise.
  ///
  /// The saved preference is rolled back if native synchronization fails.
  /// This prevents the UI/database from claiming that background listening
  /// is active when the Android microphone service did not start.
  Future<bool> setBackgroundListeningEnabledAndSync({
    required bool enabled,
    required Future<bool> Function() synchronizeVoiceService,
  }) async {
    final current = _settings;
    if (_disposed || isBusy) return false;

    if (current == null) {
      _setError('Settings are not loaded. Please refresh and try again.');
      notifyListeners();
      return false;
    }

    return updateWakeWordSettingsAndSync(
      wakeWordEnabled: enabled ? true : current.wakeWordEnabled,
      backgroundListeningEnabled: enabled,
      autoResumeListening: enabled ? current.autoResumeListening : false,
      activationFeedbackEnabled: current.activationFeedbackEnabled,
      synchronizeVoiceService: synchronizeVoiceService,
    );
  }

  // ---------------------------------------------------------------------------
  // Greeting
  // ---------------------------------------------------------------------------

  Future<bool> updateGreetingSettings({
    required bool greetingEnabled,
    required bool spokenGreetingEnabled,
    required bool useCustomGreeting,
    String? customGreeting,
  }) {
    return _performUpdate(
          () => _repository.updateGreetingSettings(
        greetingEnabled: greetingEnabled,
        spokenGreetingEnabled: spokenGreetingEnabled,
        useCustomGreeting: useCustomGreeting,
        customGreeting: customGreeting,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Theme and appearance
  // ---------------------------------------------------------------------------

  Future<bool> updateThemeSettings({
    required String themeMode,
    required String accentColor,
    required bool compactLayout,
    required bool animations,
  }) {
    return _performUpdate(
          () => _repository.updateThemeSettings(
        themeMode: themeMode,
        accentColor: accentColor,
        compactLayout: compactLayout,
        animations: animations,
      ),
    );
  }

  Future<bool> updateThemeMode(String themeMode) {
    return _performUpdate(
          () => _repository.updateThemeMode(themeMode),
    );
  }

  Future<bool> updateAccentColor(String accentColor) {
    return _performUpdate(
          () => _repository.updateAccentColor(accentColor),
    );
  }

  // ---------------------------------------------------------------------------
  // Connectivity
  // ---------------------------------------------------------------------------

  Future<bool> updateConnectivitySettings({
    required bool preferOfflineMode,
    required bool allowInternetFeatures,
    required bool announceConnectivityChanges,
  }) {
    return _performUpdate(
          () => _repository.updateConnectivitySettings(
        preferOfflineMode: preferOfflineMode,
        allowInternetFeatures: allowInternetFeatures,
        announceConnectivityChanges: announceConnectivityChanges,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // History and privacy
  // ---------------------------------------------------------------------------

  Future<bool> updateHistorySettings({
    required bool saveCommandHistory,
    required bool saveVoiceTranscripts,
    required bool hideSensitiveHistory,
    required bool autoClearHistory,
    required int historyRetentionDays,
  }) {
    return _performUpdate(
          () => _repository.updateHistorySettings(
        saveCommandHistory: saveCommandHistory,
        saveVoiceTranscripts: saveVoiceTranscripts,
        hideSensitiveHistory: hideSensitiveHistory,
        autoClearHistory: autoClearHistory,
        historyRetentionDays: historyRetentionDays,
      ),
    );
  }

  Future<bool> setSaveCommandHistory(bool enabled) {
    return _performUpdate(
          () => _repository.setSaveCommandHistory(enabled),
    );
  }

  Future<bool> setSaveVoiceTranscripts(bool enabled) {
    return _performUpdate(
          () => _repository.setSaveVoiceTranscripts(enabled),
    );
  }

  // ---------------------------------------------------------------------------
  // Action confirmation
  // ---------------------------------------------------------------------------

  Future<bool> updateConfirmationSettings({
    required bool confirmCalls,
    required bool confirmMessages,
    required bool confirmSensitiveActions,
    required bool confirmCustomCommands,
    required bool rejectUnknownCommands,
  }) {
    return _performUpdate(
          () => _repository.updateConfirmationSettings(
        confirmCalls: confirmCalls,
        confirmMessages: confirmMessages,
        confirmSensitiveActions: confirmSensitiveActions,
        confirmCustomCommands: confirmCustomCommands,
        rejectUnknownCommands: rejectUnknownCommands,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  Future<bool> updateNotificationSettings({
    required bool notificationAnnouncementsEnabled,
    required bool readNotificationsAloud,
    required bool hideSensitiveNotifications,
  }) {
    return _performUpdate(
          () => _repository.updateNotificationSettings(
        notificationAnnouncementsEnabled:
        notificationAnnouncementsEnabled,
        readNotificationsAloud: readNotificationsAloud,
        hideSensitiveNotifications: hideSensitiveNotifications,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Dashboard
  // ---------------------------------------------------------------------------

  Future<bool> updateDashboardSettings({
    required String lastDashboardTab,
    required bool showAssistantSuggestions,
  }) {
    return _performUpdate(
          () => _repository.updateDashboardSettings(
        lastDashboardTab: lastDashboardTab,
        showAssistantSuggestions: showAssistantSuggestions,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reset
  // ---------------------------------------------------------------------------

  /// Resets settings to repository defaults.
  ///
  /// This does not delete the local account or other user data.
  /// The caller must separately stop any active native wake-word
  /// or background microphone service.
  Future<bool> resetSettings() {
    return _performUpdate(
          () => _repository.resetSettings(),
    );
  }

  // ---------------------------------------------------------------------------
  // UI state helpers
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_disposed || _errorMessage == null) return;

    _errorMessage = null;
    notifyListeners();
  }

  void clearSuccessMessage() {
    if (_disposed || _successMessage == null) return;

    _successMessage = null;
    notifyListeners();
  }

  void clearMessages() {
    if (_disposed ||
        (_errorMessage == null && _successMessage == null)) {
      return;
    }

    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    if (_disposed) return;

    _disposed = true;
    _operationVersion++;
    _initializeFuture = null;
    _refreshFuture = null;
    super.dispose();
  }
}
