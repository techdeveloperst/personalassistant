import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';
import '../providers/history_provider.dart'
    show HistoryItem, HistoryActivityType, HistoryResultStatus;

/// Persistence contract for the current local Kutty user.
///
/// `users.id` and `command_history.user_id` are INTEGER columns, therefore
/// this contract deliberately uses an int user ID.
abstract class HistoryDataSource {
  Future<List<HistoryItem>> getAllHistory({required int userId});

  Future<void> insertHistory({
    required int userId,
    required HistoryItem item,
  });

  Future<void> deleteAllHistory({required int userId});

  Future<bool> deleteHistory({
    required int userId,
    required int historyId,
  });

  Future<int> deleteHistoryBefore({
    required int userId,
    required DateTime date,
  });
}

/// Drift implementation backed by the existing `command_history` table.
///
/// Pass the app's shared AppDatabase instance. Do not create a second database.
class DriftHistoryDataSource implements HistoryDataSource {
  final AppDatabase database;

  DriftHistoryDataSource({required this.database});

  int _validateUserId(int value) {
    if (value <= 0) {
      throw ArgumentError.value(
        value,
        'userId',
        'A valid local user ID is required.',
      );
    }
    return value;
  }

  @override
  Future<List<HistoryItem>> getAllHistory({required int userId}) async {
    final ownerId = _validateUserId(userId);
    final rows = await database.customSelect(
      '''
      SELECT
        id, event_type, command_text, assistant_response, action_id,
        status, input_source, was_offline, error_message,
        execution_duration_ms, category, is_favourite, is_sensitive,
        created_at, updated_at
      FROM command_history
      WHERE user_id = ?
        AND deleted_at IS NULL
        AND is_hidden = 0
      ORDER BY created_at DESC, id DESC
      ''',
      variables: [Variable<int>(ownerId)],
      readsFrom: {database.historyTable},
    ).get();

    return List<HistoryItem>.unmodifiable(rows.map(_rowToItem));
  }

  @override
  Future<void> insertHistory({
    required int userId,
    required HistoryItem item,
  }) async {
    final ownerId = _validateUserId(userId);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final createdAt = item.createdAt.toUtc().millisecondsSinceEpoch;

    await database.customStatement(
      '''
      INSERT INTO command_history (
        user_id,
        event_type,
        command_text,
        normalized_command_text,
        assistant_response,
        action_id,
        status,
        input_source,
        confirmation_required,
        confirmation_granted,
        was_offline,
        error_message,
        execution_duration_ms,
        category,
        is_favourite,
        is_sensitive,
        is_hidden,
        created_at,
        updated_at,
        deleted_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 0, ?, ?, ?, 0, 0, 0, ?, ?, NULL)
      ''',
      [
        ownerId,
        item.type.name,
        item.commandText ?? item.title,
        item.commandText?.trim().toLowerCase(),
        item.resultMessage ??
            (item.description.trim().isEmpty ? null : item.description),
        item.applicationPackage,
        _statusToDatabase(item.status),
        _inputSourceFor(item.type),
        item.errorMessage,
        item.durationInMilliseconds,
        _categoryFor(item.type),
        createdAt,
        now,
      ],
    );
  }

  @override
  Future<void> deleteAllHistory({required int userId}) async {
    final ownerId = _validateUserId(userId);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    // Soft-delete to preserve the existing HistoryTable retention model.
    await database.customStatement(
      '''
      UPDATE command_history
      SET deleted_at = ?, updated_at = ?
      WHERE user_id = ? AND deleted_at IS NULL
      ''',
      [now, now, ownerId],
    );
  }

  @override
  Future<bool> deleteHistory({
    required int userId,
    required int historyId,
  }) async {
    final ownerId = _validateUserId(userId);
    if (historyId <= 0) return false;

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await database.customStatement(
      '''
      UPDATE command_history
      SET deleted_at = ?, updated_at = ?
      WHERE id = ? AND user_id = ? AND deleted_at IS NULL
      ''',
      [now, now, historyId, ownerId],
    );

    final row = await database
        .customSelect('SELECT changes() AS affected')
        .getSingle();
    return row.read<int>('affected') > 0;
  }

  @override
  Future<int> deleteHistoryBefore({
    required int userId,
    required DateTime date,
  }) async {
    final ownerId = _validateUserId(userId);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final cutoff = date.toUtc().millisecondsSinceEpoch;

    await database.customStatement(
      '''
      UPDATE command_history
      SET deleted_at = ?, updated_at = ?
      WHERE user_id = ?
        AND deleted_at IS NULL
        AND created_at < ?
      ''',
      [now, now, ownerId, cutoff],
    );

    final row = await database
        .customSelect('SELECT changes() AS affected')
        .getSingle();
    return row.read<int>('affected');
  }

  HistoryItem _rowToItem(QueryRow row) {
    final eventType = row.read<String>('event_type');
    final commandText = row.readNullable<String>('command_text');
    final actionId = row.readNullable<String>('action_id');
    final response = row.readNullable<String>('assistant_response');
    final errorMessage = row.readNullable<String>('error_message');
    final status = _statusFromDatabase(row.read<String>('status'));

    final completed = status == HistoryResultStatus.successful ||
        status == HistoryResultStatus.failed ||
        status == HistoryResultStatus.cancelled;

    return HistoryItem(
      id: row.read<int>('id'),
      title: commandText?.trim().isNotEmpty == true
          ? commandText!
          : (actionId ?? 'Assistant activity'),
      description: response ?? '',
      type: _typeFromDatabase(eventType),
      status: status,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('created_at'),
        isUtc: true,
      ).toLocal(),
      completedAt: completed
          ? DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('updated_at'),
        isUtc: true,
      ).toLocal()
          : null,
      commandText: commandText,
      resultMessage: response,
      errorMessage: errorMessage,
      applicationPackage: actionId,
      durationInMilliseconds:
      row.readNullable<int>('execution_duration_ms'),
      metadata: {
        'inputSource': row.read<String>('input_source'),
        'wasOffline': row.read<int>('was_offline') != 0,
        'category': row.read<String>('category'),
        'isFavourite': row.read<int>('is_favourite') != 0,
        'isSensitive': row.read<int>('is_sensitive') != 0,
      },
    );
  }

  static String _statusToDatabase(HistoryResultStatus status) {
    switch (status) {
      case HistoryResultStatus.successful:
        return 'success';
      case HistoryResultStatus.failed:
        return 'failed';
      case HistoryResultStatus.pending:
        return 'processing';
      case HistoryResultStatus.cancelled:
        return 'cancelled';
      case HistoryResultStatus.all:
        return 'received';
    }
  }

  static HistoryResultStatus _statusFromDatabase(String status) {
    switch (status.toLowerCase()) {
      case 'success':
      case 'successful':
        return HistoryResultStatus.successful;
      case 'failed':
      case 'error':
        return HistoryResultStatus.failed;
      case 'cancelled':
      case 'canceled':
        return HistoryResultStatus.cancelled;
      default:
        return HistoryResultStatus.pending;
    }
  }

  static HistoryActivityType _typeFromDatabase(String value) {
    for (final type in HistoryActivityType.values) {
      if (type.name.toLowerCase() == value.toLowerCase()) {
        return type;
      }
    }

    switch (value.toLowerCase()) {
      case 'routine_execution':
        return HistoryActivityType.routine;
      default:
        return HistoryActivityType.other;
    }
  }

  static String _inputSourceFor(HistoryActivityType type) =>
      type == HistoryActivityType.voiceCommand ? 'voice' : 'text';

  static String _categoryFor(HistoryActivityType type) {
    switch (type) {
      case HistoryActivityType.appLaunch:
        return 'apps';
      case HistoryActivityType.call:
      case HistoryActivityType.message:
        return 'communication';
      case HistoryActivityType.alarm:
      case HistoryActivityType.reminder:
      case HistoryActivityType.timer:
      case HistoryActivityType.note:
      case HistoryActivityType.task:
        return 'organizer';
      case HistoryActivityType.routine:
        return 'routines';
      case HistoryActivityType.bluetooth:
      case HistoryActivityType.wifi:
      case HistoryActivityType.flashlight:
      case HistoryActivityType.doNotDisturb:
      case HistoryActivityType.volume:
      case HistoryActivityType.brightness:
        return 'device';
      default:
        return 'general';
    }
  }
}

/// Result returned by HistoryService operations.
class HistoryServiceResult {
  final bool isSuccess;
  final String message;
  final Object? error;

  const HistoryServiceResult({
    required this.isSuccess,
    required this.message,
    this.error,
  });

  bool get isFailure => !isSuccess;

  factory HistoryServiceResult.success([String message = 'Success']) =>
      HistoryServiceResult(isSuccess: true, message: message);

  factory HistoryServiceResult.failure(
      String message, {
        Object? error,
      }) =>
      HistoryServiceResult(
        isSuccess: false,
        message: message,
        error: error,
      );
}

/// Business operations for the current local user's activity history.
class HistoryService {
  final HistoryDataSource dataSource;
  final int userId;

  HistoryService({
    required this.dataSource,
    required this.userId,
  }) {
    if (userId <= 0) {
      throw ArgumentError.value(
        userId,
        'userId',
        'A valid local user ID is required.',
      );
    }
  }

  Future<HistoryServiceResult> saveHistory(HistoryItem item) async {
    try {
      await dataSource.insertHistory(userId: userId, item: item);
      return HistoryServiceResult.success('Activity saved successfully.');
    } catch (error) {
      return HistoryServiceResult.failure(
        'Unable to save activity history.',
        error: error,
      );
    }
  }

  Future<HistoryServiceResult> addHistory(HistoryItem item) =>
      saveHistory(item);

  Future<List<HistoryItem>> getHistory() async {
    try {
      final records = await dataSource.getAllHistory(userId: userId);
      final sorted = List<HistoryItem>.of(records)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return List<HistoryItem>.unmodifiable(sorted);
    } catch (error) {
      throw HistoryServiceException(
        'Unable to load activity history.',
        error,
      );
    }
  }

  Future<List<HistoryItem>> getAllHistory() => getHistory();

  Future<List<HistoryItem>> getRecentHistory({int limit = 10}) async {
    if (limit <= 0) return const <HistoryItem>[];
    return List<HistoryItem>.unmodifiable(
      (await getHistory()).take(limit),
    );
  }

  Future<List<HistoryItem>> getHistoryByType(
      HistoryActivityType type,
      ) async {
    final records = await getHistory();
    return List<HistoryItem>.unmodifiable(
      records.where((item) => item.type == type),
    );
  }

  Future<List<HistoryItem>> getHistoryByStatus(
      HistoryResultStatus status,
      ) async {
    final records = await getHistory();
    if (status == HistoryResultStatus.all) return records;
    return List<HistoryItem>.unmodifiable(
      records.where((item) => item.status == status),
    );
  }

  Future<List<HistoryItem>> searchHistory(String query) async {
    final text = query.trim().toLowerCase();
    final records = await getHistory();
    if (text.isEmpty) return records;

    return List<HistoryItem>.unmodifiable(records.where((item) {
      return item.title.toLowerCase().contains(text) ||
          item.description.toLowerCase().contains(text) ||
          (item.commandText?.toLowerCase().contains(text) ?? false) ||
          (item.resultMessage?.toLowerCase().contains(text) ?? false);
    }));
  }

  Future<HistoryServiceResult> clearHistory() async {
    try {
      await dataSource.deleteAllHistory(userId: userId);
      return HistoryServiceResult.success('History cleared successfully.');
    } catch (error) {
      return HistoryServiceResult.failure(
        'Unable to clear activity history.',
        error: error,
      );
    }
  }

  Future<HistoryServiceResult> deleteHistory(int historyId) async {
    try {
      final deleted = await dataSource.deleteHistory(
        userId: userId,
        historyId: historyId,
      );
      return deleted
          ? HistoryServiceResult.success('Activity deleted successfully.')
          : HistoryServiceResult.failure('Activity was not found.');
    } catch (error) {
      return HistoryServiceResult.failure(
        'Unable to delete activity.',
        error: error,
      );
    }
  }

  Future<int> deleteHistoryBefore(DateTime date) async {
    return dataSource.deleteHistoryBefore(
      userId: userId,
      date: date,
    );
  }

  Future<List<HistoryItem>> getHistoryForDate(DateTime date) async {
    final records = await getHistory();
    return List<HistoryItem>.unmodifiable(records.where((item) {
      return item.createdAt.year == date.year &&
          item.createdAt.month == date.month &&
          item.createdAt.day == date.day;
    }));
  }

  Future<List<HistoryItem>> getHistoryBetween({
    required DateTime start,
    required DateTime end,
  }) async {
    if (end.isBefore(start)) {
      throw ArgumentError(
        'The end date must not be earlier than the start date.',
      );
    }
    final records = await getHistory();
    return List<HistoryItem>.unmodifiable(records.where((item) {
      return !item.createdAt.isBefore(start) &&
          !item.createdAt.isAfter(end);
    }));
  }
}

class HistoryServiceException implements Exception {
  final String message;
  final Object? cause;

  const HistoryServiceException(this.message, [this.cause]);

  @override
  String toString() => cause == null
      ? 'HistoryServiceException: $message'
      : 'HistoryServiceException: $message Cause: $cause';
}
