

import 'dart:async';

import 'package:flutter/foundation.dart';

// =============================================================================
// DASHBOARD MODELS
// =============================================================================

enum DashboardLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

enum DashboardConnectionStatus {
  online,
  offline,
  checking,
  unknown,
}

enum DashboardAssistantStatus {
  ready,
  listening,
  processing,
  speaking,
  paused,
  unavailable,
}

enum DashboardActivityType {
  voiceCommand,
  appLaunch,
  alarm,
  reminder,
  note,
  call,
  message,
  routine,
  deviceControl,
  other,
}

/// Dashboard summary information.
@immutable
class DashboardSummary {
  final int totalTasks;
  final int completedTasks;
  final int pendingTasks;
  final int totalAlarms;
  final int upcomingReminders;
  final int totalNotes;

  const DashboardSummary({
    this.totalTasks = 0,
    this.completedTasks = 0,
    this.pendingTasks = 0,
    this.totalAlarms = 0,
    this.upcomingReminders = 0,
    this.totalNotes = 0,
  });

  factory DashboardSummary.empty() {
    return const DashboardSummary();
  }

  DashboardSummary copyWith({
    int? totalTasks,
    int? completedTasks,
    int? pendingTasks,
    int? totalAlarms,
    int? upcomingReminders,
    int? totalNotes,
  }) {
    return DashboardSummary(
      totalTasks: totalTasks ?? this.totalTasks,
      completedTasks: completedTasks ?? this.completedTasks,
      pendingTasks: pendingTasks ?? this.pendingTasks,
      totalAlarms: totalAlarms ?? this.totalAlarms,
      upcomingReminders:
      upcomingReminders ?? this.upcomingReminders,
      totalNotes: totalNotes ?? this.totalNotes,
    );
  }
}

/// Quick action displayed on the dashboard.
@immutable
class DashboardQuickAction {
  final String id;
  final String title;
  final String subtitle;
  final String iconName;
  final String route;
  final bool isEnabled;

  const DashboardQuickAction({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconName,
    required this.route,
    this.isEnabled = true,
  });
}

/// Recent activity displayed on the dashboard.
@immutable
class DashboardActivity {
  final String id;
  final String title;
  final String description;
  final DashboardActivityType type;
  final DateTime createdAt;
  final bool isSuccessful;

  const DashboardActivity({
    required this.id,
    required this.title,
    this.description = '',
    this.type = DashboardActivityType.other,
    required this.createdAt,
    this.isSuccessful = true,
  });
}

/// Data returned by the dashboard data source.
@immutable
class DashboardData {
  final String assistantName;
  final DashboardAssistantStatus assistantStatus;
  final DashboardConnectionStatus connectionStatus;
  final DashboardSummary summary;
  final List<DashboardQuickAction> quickActions;
  final List<DashboardActivity> recentActivities;
  final DateTime? nextAlarm;
  final DateTime? nextReminder;
  final String? nextAlarmLabel;
  final String? nextReminderLabel;

  const DashboardData({
    this.assistantName = 'Kutty',
    this.assistantStatus = DashboardAssistantStatus.ready,
    this.connectionStatus = DashboardConnectionStatus.unknown,
    this.summary = const DashboardSummary(),
    this.quickActions = const [],
    this.recentActivities = const [],
    this.nextAlarm,
    this.nextReminder,
    this.nextAlarmLabel,
    this.nextReminderLabel,
  });

  factory DashboardData.empty() {
    return const DashboardData();
  }
}

// =============================================================================
// DASHBOARD DATA SOURCE
// =============================================================================

/// Contract implemented by the dashboard service.
///
/// This service should collect information from the existing local feature
/// services and repositories. It should not execute phone actions.
abstract class DashboardDataSource {
  Future<DashboardData> loadDashboardData();

  Future<void> refreshDashboardData();
}

// =============================================================================
// DASHBOARD PROVIDER
// =============================================================================

class DashboardProvider extends ChangeNotifier {
  final DashboardDataSource dataSource;

  DashboardProvider({
    required this.dataSource,
  });

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  DashboardLoadStatus _loadStatus = DashboardLoadStatus.initial;

  DashboardData _dashboardData = DashboardData.empty();

  String? _errorMessage;

  DateTime _currentDateTime = DateTime.now();

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isRefreshing = false;

  int _operationId = 0;
  int _refreshOperationId = 0;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  DashboardLoadStatus get loadStatus => _loadStatus;

  DashboardData get dashboardData => _dashboardData;

  DashboardSummary get summary => _dashboardData.summary;

  String get assistantName {
    final name = _dashboardData.assistantName.trim();
    return name.isEmpty ? 'Kutty' : name;
  }

  DashboardAssistantStatus get assistantStatus =>
      _dashboardData.assistantStatus;

  DashboardConnectionStatus get connectionStatus =>
      _dashboardData.connectionStatus;

  List<DashboardQuickAction> get quickActions =>
      List.unmodifiable(_dashboardData.quickActions);

  List<DashboardActivity> get recentActivities =>
      List.unmodifiable(_dashboardData.recentActivities);

  DateTime? get nextAlarm => _dashboardData.nextAlarm;

  DateTime? get nextReminder => _dashboardData.nextReminder;

  String? get nextAlarmLabel => _dashboardData.nextAlarmLabel;

  String? get nextReminderLabel => _dashboardData.nextReminderLabel;

  String? get errorMessage => _errorMessage;

  DateTime get currentDateTime => _currentDateTime;

  bool get isLoading =>
      _loadStatus == DashboardLoadStatus.loading;

  bool get isRefreshing => _isRefreshing;

  bool get isLoaded =>
      _loadStatus == DashboardLoadStatus.loaded ||
          _loadStatus == DashboardLoadStatus.refreshing;

  bool get hasError =>
      _loadStatus == DashboardLoadStatus.error;

  bool get isInitialized => _isInitialized;

  bool get isOnline =>
      connectionStatus == DashboardConnectionStatus.online;

  bool get isOffline =>
      connectionStatus == DashboardConnectionStatus.offline;

  bool get isAssistantReady =>
      assistantStatus == DashboardAssistantStatus.ready;

  bool get isAssistantListening =>
      assistantStatus == DashboardAssistantStatus.listening;

  bool get isAssistantProcessing =>
      assistantStatus == DashboardAssistantStatus.processing;

  bool get isAssistantSpeaking =>
      assistantStatus == DashboardAssistantStatus.speaking;

  int get totalTasks => summary.totalTasks;

  int get completedTasks => summary.completedTasks;

  int get pendingTasks => summary.pendingTasks;

  int get totalAlarms => summary.totalAlarms;

  int get upcomingReminders => summary.upcomingReminders;

  int get totalNotes => summary.totalNotes;

  // ---------------------------------------------------------------------------
  // GREETING
  // ---------------------------------------------------------------------------

  String get greeting {
    final hour = _currentDateTime.hour;

    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    }

    if (hour >= 12 && hour < 17) {
      return 'Good afternoon';
    }

    if (hour >= 17 && hour < 21) {
      return 'Good evening';
    }

    return 'Good night';
  }

  String get greetingMessage {
    return '$greeting! How can I help you today?';
  }

  String get formattedDate {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final weekday = weekdays[_currentDateTime.weekday - 1];
    final month = months[_currentDateTime.month - 1];

    return '$weekday, ${_currentDateTime.day} $month '
        '${_currentDateTime.year}';
  }

  String get formattedTime {
    final hour = _currentDateTime.hour;
    final minute = _currentDateTime.minute;

    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final displayMinute = minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';

    return '$displayHour:$displayMinute $period';
  }

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  Future<void> initialize({
    bool forceRefresh = false,
  }) async {
    if (_isDisposed) return;

    if (_isInitialized && !forceRefresh) return;

    // Avoid starting multiple first-load requests when the dashboard and
    // another widget initialize at nearly the same time.
    if (isLoading && !forceRefresh) return;

    await loadDashboard();
  }

  // ---------------------------------------------------------------------------
  // LOAD DASHBOARD
  // ---------------------------------------------------------------------------

  Future<void> loadDashboard() async {
    if (_isDisposed) return;

    // A direct load supersedes any refresh currently in progress.
    ++_refreshOperationId;
    _isRefreshing = false;

    final operation = ++_operationId;
    _errorMessage = null;
    _updateCurrentTime();
    _setLoadStatus(DashboardLoadStatus.loading);

    try {
      final data = await dataSource.loadDashboardData();

      if (!_isCurrentOperation(operation)) return;

      _dashboardData = data;
      _isInitialized = true;
      _errorMessage = null;
      _setLoadStatus(DashboardLoadStatus.loaded);
    } catch (error, stackTrace) {
      if (!_isCurrentOperation(operation)) return;

      _errorMessage = 'Unable to load dashboard information. Please retry.';
      _setLoadStatus(
        _isInitialized
            ? DashboardLoadStatus.loaded
            : DashboardLoadStatus.error,
      );

      debugPrint('DashboardProvider.loadDashboard: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  // ---------------------------------------------------------------------------
  // REFRESH
  // ---------------------------------------------------------------------------

  Future<void> refreshDashboard() async {
    if (_isDisposed || _isRefreshing) return;

    _isRefreshing = true;
    final refreshId = ++_refreshOperationId;
    final operation = ++_operationId;

    _errorMessage = null;
    _updateCurrentTime();
    _setLoadStatus(
      _isInitialized
          ? DashboardLoadStatus.refreshing
          : DashboardLoadStatus.loading,
    );

    try {
      await dataSource.refreshDashboardData();

      if (!_isCurrentRefresh(refreshId, operation)) return;

      final data = await dataSource.loadDashboardData();

      if (!_isCurrentRefresh(refreshId, operation)) return;

      _dashboardData = data;
      _isInitialized = true;
      _errorMessage = null;
      _setLoadStatus(DashboardLoadStatus.loaded);
    } catch (error, stackTrace) {
      if (!_isCurrentRefresh(refreshId, operation)) return;

      _errorMessage = 'Unable to refresh dashboard information.';

      // Keep previously loaded dashboard data visible if refresh fails.
      _setLoadStatus(
        _isInitialized
            ? DashboardLoadStatus.loaded
            : DashboardLoadStatus.error,
      );

      debugPrint('DashboardProvider.refreshDashboard: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (!_isDisposed && refreshId == _refreshOperationId) {
        _isRefreshing = false;
        _notifyListeners();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // TIME UPDATE
  // ---------------------------------------------------------------------------

  void updateCurrentTime() {
    if (_isDisposed) return;

    _updateCurrentTime();
    _notifyListeners();
  }

  void _updateCurrentTime() {
    _currentDateTime = DateTime.now();
  }

  // ---------------------------------------------------------------------------
  // ASSISTANT STATUS
  // ---------------------------------------------------------------------------

  /// Updates the assistant status received from the voice-assistant service.
  ///
  /// This only updates dashboard presentation. The actual microphone and
  /// speech operations belong to the voice-assistant service.
  void updateAssistantStatus(
      DashboardAssistantStatus status,
      ) {
    if (_isDisposed) return;

    if (_dashboardData.assistantStatus == status) return;

    _dashboardData = _copyDashboardData(
      assistantStatus: status,
    );

    _notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // CONNECTION STATUS
  // ---------------------------------------------------------------------------

  /// Updates connectivity presentation.
  ///
  /// The connectivity service should determine whether internet is genuinely
  /// reachable; a connected Wi-Fi network alone does not guarantee internet.
  void updateConnectionStatus(
      DashboardConnectionStatus status,
      ) {
    if (_isDisposed) return;

    if (_dashboardData.connectionStatus == status) return;

    _dashboardData = _copyDashboardData(
      connectionStatus: status,
    );

    _notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // ASSISTANT NAME
  // ---------------------------------------------------------------------------

  void updateAssistantName(String name) {
    if (_isDisposed) return;

    final normalizedName = name.trim();

    if (normalizedName.isEmpty) return;

    _dashboardData = _copyDashboardData(
      assistantName: normalizedName,
    );

    _notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // QUICK ACTIONS
  // ---------------------------------------------------------------------------

  DashboardQuickAction? getQuickAction(String id) {
    try {
      return _dashboardData.quickActions.firstWhere(
            (action) => action.id == id,
      );
    } catch (_) {
      return null;
    }
  }

  List<DashboardQuickAction> get enabledQuickActions {
    return List.unmodifiable(
      _dashboardData.quickActions.where(
            (action) => action.isEnabled,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // RECENT ACTIVITIES
  // ---------------------------------------------------------------------------

  List<DashboardActivity> getRecentActivities({
    int limit = 5,
  }) {
    if (limit <= 0) return const [];

    final activities = [..._dashboardData.recentActivities];

    activities.sort(
          (a, b) => b.createdAt.compareTo(a.createdAt),
    );

    return List.unmodifiable(
      activities.take(limit),
    );
  }

  List<DashboardActivity> getActivitiesByType(
      DashboardActivityType type,
      ) {
    return List.unmodifiable(
      _dashboardData.recentActivities.where(
            (activity) => activity.type == type,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // UPCOMING EVENTS
  // ---------------------------------------------------------------------------

  bool get hasUpcomingAlarm {
    final alarm = nextAlarm;

    return alarm != null &&
        alarm.isAfter(_currentDateTime);
  }

  bool get hasUpcomingReminder {
    final reminder = nextReminder;

    return reminder != null &&
        reminder.isAfter(_currentDateTime);
  }

  String? get timeUntilNextAlarm {
    if (!hasUpcomingAlarm) return null;

    return _formatDuration(
      nextAlarm!.difference(_currentDateTime),
    );
  }

  String? get timeUntilNextReminder {
    if (!hasUpcomingReminder) return null;

    return _formatDuration(
      nextReminder!.difference(_currentDateTime),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inDays > 0) {
      return '${duration.inDays}d ${duration.inHours.remainder(24)}h';
    }

    if (duration.inHours > 0) {
      return '${duration.inHours}h '
          '${duration.inMinutes.remainder(60)}m';
    }

    if (duration.inMinutes > 0) {
      return '${duration.inMinutes} minutes';
    }

    return 'Less than a minute';
  }

  // ---------------------------------------------------------------------------
  // TASK PROGRESS
  // ---------------------------------------------------------------------------

  double get taskCompletionPercentage {
    if (summary.totalTasks <= 0) return 0;

    final percentage =
        summary.completedTasks / summary.totalTasks;

    return percentage.clamp(0.0, 1.0).toDouble();
  }

  String get taskCompletionLabel {
    return '${(taskCompletionPercentage * 100).round()}%';
  }

  // ---------------------------------------------------------------------------
  // ERROR MANAGEMENT
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_isDisposed || _errorMessage == null) return;

    _errorMessage = null;

    if (_loadStatus == DashboardLoadStatus.error) {
      _setLoadStatus(
        _isInitialized
            ? DashboardLoadStatus.loaded
            : DashboardLoadStatus.initial,
      );
    } else {
      _notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // RESET
  // ---------------------------------------------------------------------------

  void reset() {
    if (_isDisposed) return;

    ++_operationId;
    ++_refreshOperationId;

    _dashboardData = DashboardData.empty();
    _errorMessage = null;
    _isInitialized = false;
    _isRefreshing = false;
    _updateCurrentTime();

    _setLoadStatus(DashboardLoadStatus.initial);
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  DashboardData _copyDashboardData({
    String? assistantName,
    DashboardAssistantStatus? assistantStatus,
    DashboardConnectionStatus? connectionStatus,
  }) {
    return DashboardData(
      assistantName: assistantName ?? _dashboardData.assistantName,
      assistantStatus:
      assistantStatus ?? _dashboardData.assistantStatus,
      connectionStatus:
      connectionStatus ?? _dashboardData.connectionStatus,
      summary: _dashboardData.summary,
      quickActions: _dashboardData.quickActions,
      recentActivities: _dashboardData.recentActivities,
      nextAlarm: _dashboardData.nextAlarm,
      nextReminder: _dashboardData.nextReminder,
      nextAlarmLabel: _dashboardData.nextAlarmLabel,
      nextReminderLabel: _dashboardData.nextReminderLabel,
    );
  }

  bool _isCurrentOperation(int operation) {
    return !_isDisposed && operation == _operationId;
  }

  bool _isCurrentRefresh(int refreshId, int operation) {
    return !_isDisposed &&
        refreshId == _refreshOperationId &&
        operation == _operationId;
  }

  void _setLoadStatus(DashboardLoadStatus status) {
    if (_isDisposed) return;

    _loadStatus = status;
    _notifyListeners();
  }

  void _notifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    ++_operationId;
    ++_refreshOperationId;
    super.dispose();
  }
}

