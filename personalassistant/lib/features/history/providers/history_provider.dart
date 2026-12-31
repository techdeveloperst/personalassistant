import 'package:flutter/foundation.dart';
import '../services/history_service.dart' as history_service;

// =============================================================================
// HISTORY ENUMS
// =============================================================================

enum HistoryLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  loadingMore,
  error,
}

enum HistoryActivityType {
  voiceCommand,
  appLaunch,
  call,
  message,
  alarm,
  reminder,
  timer,
  note,
  task,
  routine,
  bluetooth,
  wifi,
  flashlight,
  doNotDisturb,
  volume,
  brightness,
  other,
}

enum HistoryResultStatus {
  all,
  successful,
  failed,
  pending,
  cancelled,
}

enum HistoryDateFilter {
  all,
  today,
  yesterday,
  last7Days,
  last30Days,
  custom,
}

enum HistorySortOrder {
  newestFirst,
  oldestFirst,
}

// =============================================================================
// HISTORY MODEL
// =============================================================================

@immutable
class HistoryItem {
  final int id;
  final String title;
  final String description;
  final HistoryActivityType type;
  final HistoryResultStatus status;
  final DateTime createdAt;
  final DateTime? completedAt;
  final String? commandText;
  final String? resultMessage;
  final String? errorMessage;
  final String? applicationName;
  final String? applicationPackage;
  final int? durationInMilliseconds;
  final Map<String, dynamic> metadata;

  HistoryItem({
    required this.id,
    required this.title,
    this.description = '',
    required this.type,
    required this.status,
    required this.createdAt,
    this.completedAt,
    this.commandText,
    this.resultMessage,
    this.errorMessage,
    this.applicationName,
    this.applicationPackage,
    this.durationInMilliseconds,
    Map<String, dynamic> metadata = const {},
  }) : metadata = Map.unmodifiable(
    Map<String, dynamic>.from(metadata),
  );

  bool get isSuccessful =>
      status == HistoryResultStatus.successful;

  bool get isFailed =>
      status == HistoryResultStatus.failed;

  bool get isPending =>
      status == HistoryResultStatus.pending;

  bool get isCancelled =>
      status == HistoryResultStatus.cancelled;

  bool get hasError =>
      errorMessage != null && errorMessage!.trim().isNotEmpty;

  bool get hasCommandText =>
      commandText != null && commandText!.trim().isNotEmpty;

  bool get hasApplication =>
      applicationName != null &&
          applicationName!.trim().isNotEmpty;

  Duration? get duration {
    if (durationInMilliseconds == null ||
        durationInMilliseconds! < 0) {
      return null;
    }

    return Duration(milliseconds: durationInMilliseconds!);
  }

  HistoryItem copyWith({
    int? id,
    String? title,
    String? description,
    HistoryActivityType? type,
    HistoryResultStatus? status,
    DateTime? createdAt,
    DateTime? completedAt,
    String? commandText,
    String? resultMessage,
    String? errorMessage,
    String? applicationName,
    String? applicationPackage,
    int? durationInMilliseconds,
    Map<String, dynamic>? metadata,
    bool clearCompletedAt = false,
    bool clearCommandText = false,
    bool clearResultMessage = false,
    bool clearErrorMessage = false,
    bool clearApplicationName = false,
    bool clearApplicationPackage = false,
    bool clearDuration = false,
  }) {
    return HistoryItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      completedAt: completedAt ?? this.completedAt,
      commandText: commandText ?? this.commandText,
      resultMessage: resultMessage ?? this.resultMessage,
      errorMessage: errorMessage ?? this.errorMessage,
      applicationName: applicationName ?? this.applicationName,
      applicationPackage:
      applicationPackage ?? this.applicationPackage,
      durationInMilliseconds:
      durationInMilliseconds ?? this.durationInMilliseconds,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'type': type.name,
      'status': status.name,
      'createdAt': createdAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'commandText': commandText,
      'resultMessage': resultMessage,
      'errorMessage': errorMessage,
      'applicationName': applicationName,
      'applicationPackage': applicationPackage,
      'durationInMilliseconds': durationInMilliseconds,
      'metadata': Map<String, dynamic>.from(metadata),
    };
  }

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      id: _readInt(map['id']) ?? 0,
      title: map['title']?.toString() ?? 'Activity',
      description: map['description']?.toString() ?? '',
      type: _parseEnum(
        HistoryActivityType.values,
        map['type'],
        HistoryActivityType.other,
      ),
      status: _parseEnum(
        HistoryResultStatus.values,
        map['status'],
        HistoryResultStatus.pending,
      ),
      createdAt: _readDateTime(map['createdAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      completedAt: _readDateTime(map['completedAt']),
      commandText: map['commandText']?.toString(),
      resultMessage: map['resultMessage']?.toString(),
      errorMessage: map['errorMessage']?.toString(),
      applicationName: map['applicationName']?.toString(),
      applicationPackage: map['applicationPackage']?.toString(),
      durationInMilliseconds:
      _readInt(map['durationInMilliseconds']),
      metadata: _readMetadata(map['metadata']),
    );
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static DateTime? _readDateTime(dynamic value) {
    if (value is DateTime) return value;

    if (value is String) {
      return DateTime.tryParse(value);
    }

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }

    return null;
  }

  static Map<String, dynamic> _readMetadata(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return {};
  }

  static T _parseEnum<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    final name = value?.toString().split('.').last;

    for (final item in values) {
      if (item.name == name) {
        return item;
      }
    }

    return fallback;
  }
}

// =============================================================================
// HISTORY FILTER
// =============================================================================

@immutable
class HistoryFilter {
  final String searchQuery;
  final HistoryActivityType? activityType;
  final HistoryResultStatus resultStatus;
  final HistoryDateFilter dateFilter;
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final HistorySortOrder sortOrder;

  const HistoryFilter({
    this.searchQuery = '',
    this.activityType,
    this.resultStatus = HistoryResultStatus.all,
    this.dateFilter = HistoryDateFilter.all,
    this.customStartDate,
    this.customEndDate,
    this.sortOrder = HistorySortOrder.newestFirst,
  });

  bool get hasSearch =>
      searchQuery.trim().isNotEmpty;

  bool get hasTypeFilter => activityType != null;

  bool get hasStatusFilter =>
      resultStatus != HistoryResultStatus.all;

  bool get hasDateFilter =>
      dateFilter != HistoryDateFilter.all;

  bool get hasActiveFilters =>
      hasSearch ||
          hasTypeFilter ||
          hasStatusFilter ||
          hasDateFilter ||
          customStartDate != null ||
          customEndDate != null;

  HistoryFilter copyWith({
    String? searchQuery,
    HistoryActivityType? activityType,
    bool clearActivityType = false,
    HistoryResultStatus? resultStatus,
    HistoryDateFilter? dateFilter,
    DateTime? customStartDate,
    DateTime? customEndDate,
    bool clearCustomDates = false,
    HistorySortOrder? sortOrder,
  }) {
    return HistoryFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      activityType:
      clearActivityType ? null : activityType ?? this.activityType,
      resultStatus: resultStatus ?? this.resultStatus,
      dateFilter: dateFilter ?? this.dateFilter,
      customStartDate: clearCustomDates
          ? null
          : customStartDate ?? this.customStartDate,
      customEndDate: clearCustomDates
          ? null
          : customEndDate ?? this.customEndDate,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  HistoryFilter clear() {
    return const HistoryFilter();
  }
}

// =============================================================================
// HISTORY SUMMARY
// =============================================================================

@immutable
class HistorySummary {
  final int totalActivities;
  final int successfulActivities;
  final int failedActivities;
  final int pendingActivities;
  final int cancelledActivities;
  final int todayActivities;

  const HistorySummary({
    this.totalActivities = 0,
    this.successfulActivities = 0,
    this.failedActivities = 0,
    this.pendingActivities = 0,
    this.cancelledActivities = 0,
    this.todayActivities = 0,
  });

  factory HistorySummary.fromItems(List<HistoryItem> items) {
    final now = DateTime.now();

    final today = items.where((item) {
      final createdAt = item.createdAt;
      return createdAt.year == now.year &&
          createdAt.month == now.month &&
          createdAt.day == now.day;
    }).length;

    return HistorySummary(
      totalActivities: items.length,
      successfulActivities: items
          .where((item) => item.isSuccessful)
          .length,
      failedActivities: items
          .where((item) => item.isFailed)
          .length,
      pendingActivities: items
          .where((item) => item.isPending)
          .length,
      cancelledActivities: items
          .where((item) => item.isCancelled)
          .length,
      todayActivities: today,
    );
  }
}

// =============================================================================
// HISTORY PAGE RESULT
// =============================================================================

@immutable
class HistoryPage {
  final List<HistoryItem> items;
  final int totalCount;
  final bool hasMore;

  HistoryPage({
    required List<HistoryItem> items,
    required this.totalCount,
    required this.hasMore,
  }) : items = List.unmodifiable(items);
}


// =============================================================================
// HISTORY OPERATION RESULT
// =============================================================================

enum HistoryOperationStatus {
  success,
  notFound,
  invalidInput,
  unavailable,
  error,
}

@immutable
class HistoryOperationResult {
  final HistoryOperationStatus status;
  final String message;
  final int affectedCount;
  final Object? error;

  const HistoryOperationResult({
    required this.status,
    required this.message,
    this.affectedCount = 0,
    this.error,
  });

  bool get isSuccess => status == HistoryOperationStatus.success;
  bool get isFailure => !isSuccess;

  factory HistoryOperationResult.success({
    required String message,
    int affectedCount = 0,
  }) =>
      HistoryOperationResult(
        status: HistoryOperationStatus.success,
        message: message,
        affectedCount: affectedCount,
      );

  factory HistoryOperationResult.failure({
    required HistoryOperationStatus status,
    required String message,
    Object? error,
  }) =>
      HistoryOperationResult(
        status: status,
        message: message,
        error: error,
      );
}

// =============================================================================
// HISTORY PROVIDER
// =============================================================================

/// UI state manager for the real Drift-backed HistoryService.
///
/// The service currently exposes whole-list retrieval and clear-all operations.
/// Filtering and paging are therefore performed in memory here. Single-item
/// deletion and delete-before-date remain unavailable until those operations
/// are added to HistoryService and its DriftHistoryDataSource.
class HistoryProvider extends ChangeNotifier {
  static const int defaultPageSize = 20;

  final history_service.HistoryService service;
  final int pageSize;

  List<HistoryItem> _allItems = <HistoryItem>[];
  List<HistoryItem> _items = <HistoryItem>[];

  HistorySummary _summary = const HistorySummary();
  HistoryFilter _filter = const HistoryFilter();
  HistoryLoadStatus _loadStatus = HistoryLoadStatus.initial;

  String? _errorMessage;
  String? _lastOperationMessage;

  bool _hasMore = true;
  bool _isDisposed = false;
  bool _isInitialized = false;
  bool _isLoadingMore = false;

  int _currentOffset = 0;
  int _requestId = 0;
  int _operationRequestId = 0;
  int _selectionRequestId = 0;

  HistoryItem? _selectedItem;

  HistoryProvider({
    required this.service,
    this.pageSize = defaultPageSize,
  }) {
    if (pageSize <= 0) {
      throw ArgumentError.value(
        pageSize,
        'pageSize',
        'Page size must be greater than zero.',
      );
    }
  }

  // Getters
  List<HistoryItem> get items => List.unmodifiable(_items);
  HistorySummary get summary => _summary;
  HistoryFilter get filter => _filter;
  HistoryLoadStatus get loadStatus => _loadStatus;
  String? get errorMessage => _errorMessage;
  String? get lastOperationMessage => _lastOperationMessage;
  bool get isInitialized => _isInitialized;
  bool get isLoading => _loadStatus == HistoryLoadStatus.loading;
  bool get isRefreshing => _loadStatus == HistoryLoadStatus.refreshing;
  bool get isLoadingMore =>
      _loadStatus == HistoryLoadStatus.loadingMore || _isLoadingMore;
  bool get isLoaded => _loadStatus == HistoryLoadStatus.loaded;
  bool get hasError => _loadStatus == HistoryLoadStatus.error;
  bool get hasMore => _hasMore;
  bool get hasItems => _items.isNotEmpty;
  bool get isEmpty => _items.isEmpty && isLoaded;
  bool get hasActiveFilters => _filter.hasActiveFilters;
  int get currentOffset => _currentOffset;
  int get totalActivities => _summary.totalActivities;
  int get successfulActivities => _summary.successfulActivities;
  int get failedActivities => _summary.failedActivities;
  int get pendingActivities => _summary.pendingActivities;
  int get cancelledActivities => _summary.cancelledActivities;
  int get todayActivities => _summary.todayActivities;
  HistoryItem? get selectedItem => _selectedItem;
  int get visibleCount => _items.length;

  List<HistoryItem> get filteredItems => List.unmodifiable(_items);

  List<HistoryItem> get successfulItems => List.unmodifiable(
    _items.where((item) => item.isSuccessful),
  );

  List<HistoryItem> get failedItems => List.unmodifiable(
    _items.where((item) => item.isFailed),
  );

  List<HistoryItem> get todayItems {
    final now = DateTime.now();
    return List.unmodifiable(
      _items.where((item) => _isSameDay(item.createdAt, now)),
    );
  }

  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;
    await loadHistory();
  }

  Future<void> loadHistory() => _load(refresh: false);

  Future<void> refreshHistory() => _load(refresh: true);

  Future<void> refresh() => refreshHistory();

  Future<void> _load({required bool refresh}) async {
    if (_isDisposed) return;

    final requestId = ++_requestId;
    _loadStatus = refresh
        ? HistoryLoadStatus.refreshing
        : HistoryLoadStatus.loading;
    _errorMessage = null;
    _isLoadingMore = false;
    _currentOffset = 0;
    _hasMore = true;
    _notify();

    try {
      final records = await service.getHistory();
      if (!_isCurrentRequest(requestId)) return;

      _allItems = List<HistoryItem>.unmodifiable(records);
      _summary = HistorySummary.fromItems(_allItems);
      _applyFilterAndPage(reset: true);
      _syncSelectedItem();

      _loadStatus = HistoryLoadStatus.loaded;
      _isInitialized = true;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentRequest(requestId)) return;
      _loadStatus = HistoryLoadStatus.error;
      _errorMessage = 'Unable to load activity history: $error';
    }

    _notify();
  }

  Future<void> loadMore() async {
    if (_isDisposed ||
        !_hasMore ||
        _isLoadingMore ||
        isLoading ||
        isRefreshing ||
        hasError) {
      return;
    }

    final requestId = _requestId;
    _isLoadingMore = true;
    _loadStatus = HistoryLoadStatus.loadingMore;
    _notify();

    // All rows are already fetched from the service. This method exposes the
    // next in-memory page while preserving the existing screen's pagination API.
    await Future<void>.delayed(Duration.zero);
    if (!_isCurrentRequest(requestId)) return;

    final filtered = _filteredAndSortedItems();
    final nextEnd = (_currentOffset + pageSize).clamp(0, filtered.length);
    _items = List.unmodifiable(filtered.take(nextEnd));
    _currentOffset = _items.length;
    _hasMore = _currentOffset < filtered.length;
    _isLoadingMore = false;
    _loadStatus = HistoryLoadStatus.loaded;
    _notify();
  }

  Future<void> searchHistory(String query) async {
    if (_isDisposed) return;
    final normalized = query.trim();
    if (_filter.searchQuery == normalized) return;
    _filter = _filter.copyWith(searchQuery: normalized);
    await loadHistory();
  }

  Future<void> filterByType(HistoryActivityType? type) async {
    if (_isDisposed) return;
    _filter = _filter.copyWith(
      activityType: type,
      clearActivityType: type == null,
    );
    await loadHistory();
  }

  Future<void> filterByStatus(HistoryResultStatus status) async {
    if (_isDisposed) return;
    _filter = _filter.copyWith(resultStatus: status);
    await loadHistory();
  }

  Future<void> filterByDate(
      HistoryDateFilter dateFilter, {
        DateTime? startDate,
        DateTime? endDate,
      }) async {
    if (_isDisposed) return;

    if (dateFilter == HistoryDateFilter.custom) {
      if (startDate == null || endDate == null) {
        _errorMessage = 'Please select both start and end dates.';
        _notify();
        return;
      }

      final start = _startOfDay(startDate);
      final end = _endOfDay(endDate);
      if (start.isAfter(end)) {
        _errorMessage = 'Start date cannot be after end date.';
        _notify();
        return;
      }

      _filter = _filter.copyWith(
        dateFilter: dateFilter,
        customStartDate: start,
        customEndDate: end,
        clearCustomDates: false,
      );
    } else {
      _filter = _filter.copyWith(
        dateFilter: dateFilter,
        clearCustomDates: true,
      );
    }

    await loadHistory();
  }

  Future<void> setSortOrder(HistorySortOrder sortOrder) async {
    if (_isDisposed || _filter.sortOrder == sortOrder) return;
    _filter = _filter.copyWith(sortOrder: sortOrder);
    await loadHistory();
  }

  Future<void> clearFilters() async {
    if (_isDisposed) return;
    _filter = const HistoryFilter();
    await loadHistory();
  }

  Future<void> updateFilter(HistoryFilter filter) async {
    if (_isDisposed) return;
    _filter = filter;
    await loadHistory();
  }

  Future<HistoryItem?> selectHistoryItem(int id) async {
    if (_isDisposed) return null;
    final requestId = ++_selectionRequestId;

    for (final item in _allItems) {
      if (item.id == id) {
        _selectedItem = item;
        _notify();
        return item;
      }
    }

    if (_isDisposed || requestId != _selectionRequestId) return null;
    _selectedItem = null;
    _notify();
    return null;
  }

  void clearSelectedItem() {
    if (_isDisposed) return;
    _selectionRequestId++;
    _selectedItem = null;
    _notify();
  }

  HistoryItem? getHistoryById(int id) {
    for (final item in _allItems) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<HistoryOperationResult> deleteHistory(int id) async {
    return HistoryOperationResult.failure(
      status: HistoryOperationStatus.unavailable,
      message:
      'Single-item deletion is not yet implemented in HistoryService. '
          'The history record was not deleted.',
    );
  }

  Future<HistoryOperationResult> clearHistory() async {
    if (_isDisposed) {
      return HistoryOperationResult.failure(
        status: HistoryOperationStatus.unavailable,
        message: 'History provider is unavailable.',
      );
    }

    final operationId = ++_operationRequestId;
    try {
      final result = await service.clearHistory();
      if (_isDisposed || operationId != _operationRequestId) {
        return HistoryOperationResult.failure(
          status: HistoryOperationStatus.unavailable,
          message: 'History operation was interrupted.',
        );
      }

      if (!result.isSuccess) {
        return HistoryOperationResult.failure(
          status: HistoryOperationStatus.error,
          message: result.message,
          error: result.error,
        );
      }

      _requestId++;
      _selectionRequestId++;
      _allItems = <HistoryItem>[];
      _items = <HistoryItem>[];
      _summary = const HistorySummary();
      _selectedItem = null;
      _currentOffset = 0;
      _hasMore = false;
      _isLoadingMore = false;
      _loadStatus = HistoryLoadStatus.loaded;
      _errorMessage = null;
      _lastOperationMessage = result.message;
      _notify();

      return HistoryOperationResult.success(
        message: result.message,
        affectedCount: 0,
      );
    } catch (error) {
      return HistoryOperationResult.failure(
        status: HistoryOperationStatus.error,
        message: 'Unable to clear activity history.',
        error: error,
      );
    }
  }

  Future<HistoryOperationResult> deleteHistoryBefore(DateTime date) async {
    return HistoryOperationResult.failure(
      status: HistoryOperationStatus.unavailable,
      message:
      'Delete-before-date is not yet implemented in HistoryService. '
          'No records were deleted.',
    );
  }

  Future<void> _reloadSummary() async {
    _summary = HistorySummary.fromItems(_allItems);
  }

  List<HistoryItem> getItemsByType(HistoryActivityType type) =>
      List.unmodifiable(_items.where((item) => item.type == type));

  List<HistoryItem> getItemsByStatus(HistoryResultStatus status) =>
      List.unmodifiable(_items.where((item) => item.status == status));

  Map<DateTime, List<HistoryItem>> get groupedItems {
    final groups = <DateTime, List<HistoryItem>>{};
    for (final item in _items) {
      final date = _startOfDay(item.createdAt);
      groups.putIfAbsent(date, () => <HistoryItem>[]).add(item);
    }

    final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return Map.unmodifiable({
      for (final key in keys)
        key: List<HistoryItem>.unmodifiable(groups[key]!),
    });
  }

  void clearError() {
    if (_isDisposed) return;
    _errorMessage = null;
    if (_loadStatus == HistoryLoadStatus.error) {
      _loadStatus = _items.isEmpty
          ? HistoryLoadStatus.initial
          : HistoryLoadStatus.loaded;
    }
    _notify();
  }

  void clearLastOperationMessage() {
    if (_isDisposed) return;
    _lastOperationMessage = null;
    _notify();
  }

  void reset() {
    if (_isDisposed) return;
    _requestId++;
    _operationRequestId++;
    _selectionRequestId++;
    _allItems = <HistoryItem>[];
    _items = <HistoryItem>[];
    _summary = const HistorySummary();
    _filter = const HistoryFilter();
    _loadStatus = HistoryLoadStatus.initial;
    _errorMessage = null;
    _lastOperationMessage = null;
    _hasMore = true;
    _currentOffset = 0;
    _isInitialized = false;
    _isLoadingMore = false;
    _selectedItem = null;
    _notify();
  }

  void _applyFilterAndPage({required bool reset}) {
    final filtered = _filteredAndSortedItems();
    final end = filtered.length < pageSize ? filtered.length : pageSize;
    _items = List.unmodifiable(filtered.take(end));
    _currentOffset = _items.length;
    _hasMore = _currentOffset < filtered.length;
  }

  List<HistoryItem> _filteredAndSortedItems() {
    final query = _filter.searchQuery.trim().toLowerCase();
    var results = _allItems.where((item) {
      if (_filter.activityType != null &&
          item.type != _filter.activityType) {
        return false;
      }

      if (_filter.resultStatus != HistoryResultStatus.all &&
          item.status != _filter.resultStatus) {
        return false;
      }

      if (query.isNotEmpty) {
        final matches = item.title.toLowerCase().contains(query) ||
            item.description.toLowerCase().contains(query) ||
            (item.commandText?.toLowerCase().contains(query) ?? false) ||
            (item.resultMessage?.toLowerCase().contains(query) ?? false);
        if (!matches) return false;
      }

      final created = item.createdAt;
      final now = DateTime.now();
      switch (_filter.dateFilter) {
        case HistoryDateFilter.all:
          break;
        case HistoryDateFilter.today:
          if (!_isSameDay(created, now)) return false;
          break;
        case HistoryDateFilter.yesterday:
          if (!_isSameDay(
            created,
            DateTime(now.year, now.month, now.day)
                .subtract(const Duration(days: 1)),
          )) {
            return false;
          }
          break;
        case HistoryDateFilter.last7Days:
          if (created.isBefore(now.subtract(const Duration(days: 7)))) {
            return false;
          }
          break;
        case HistoryDateFilter.last30Days:
          if (created.isBefore(now.subtract(const Duration(days: 30)))) {
            return false;
          }
          break;
        case HistoryDateFilter.custom:
          final start = _filter.customStartDate;
          final end = _filter.customEndDate;
          if (start != null && created.isBefore(start)) return false;
          if (end != null && created.isAfter(end)) return false;
          break;
      }
      return true;
    }).toList();

    results.sort((a, b) => _filter.sortOrder == HistorySortOrder.newestFirst
        ? b.createdAt.compareTo(a.createdAt)
        : a.createdAt.compareTo(b.createdAt));
    return results;
  }

  void _syncSelectedItem() {
    final selected = _selectedItem;
    if (selected == null) return;
    _selectedItem = getHistoryById(selected.id);
  }

  bool _isCurrentRequest(int requestId) =>
      !_isDisposed && _requestId == requestId;

  DateTime _startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime _endOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day, 23, 59, 59, 999);

  bool _isSameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
          first.month == second.month &&
          first.day == second.day;

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _requestId++;
    _operationRequestId++;
    _selectionRequestId++;
    super.dispose();
  }
}
