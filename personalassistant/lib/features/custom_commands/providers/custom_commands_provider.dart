import 'package:flutter/foundation.dart';

import '../models/custom_command_model.dart';

/// Repository contract for the local custom-command store.
///
/// The legacy methods are retained so existing repository implementations
/// remain usable. For stronger database-level isolation, implement
/// [UserScopedCustomCommandsRepository] as well.
///
/// This repository must use the local Drift/SQLite database only.
abstract class CustomCommandsRepository {
  Future<List<CustomCommandModel>> getAllCommands();

  Future<CustomCommandModel?> getCommandById(String commandId);

  Future<void> insertCommand(CustomCommandModel command);

  Future<void> updateCommand(CustomCommandModel command);

  Future<void> deleteCommand(String commandId);

  /// Legacy global deletion method.
  ///
  /// The provider deliberately does not call this method because commands
  /// belong to individual local users.
  Future<void> deleteAllCommands();
}

/// Optional user-scoped repository contract.
///
/// Implement this in the Drift repository to ensure reads and mutations are
/// constrained by `user_id` in SQL, rather than relying only on provider-side
/// filtering.
abstract class UserScopedCustomCommandsRepository
    implements CustomCommandsRepository {
  Future<List<CustomCommandModel>> getCommandsForUser(String userId);

  Future<CustomCommandModel?> getCommandForUser({
    required String userId,
    required String commandId,
  });

  Future<void> deleteCommandForUser({
    required String userId,
    required String commandId,
  });

  Future<void> deleteAllCommandsForUser(String userId);
}

// -----------------------------------------------------------------------------
// ENUMS
// -----------------------------------------------------------------------------

enum CustomCommandsLoadingStatus {
  initial,
  loading,
  loaded,
  empty,
  error,
}

enum CustomCommandOperationStatus {
  success,
  invalidInput,
  duplicateCommand,
  commandNotFound,
  unauthorized,
  storageError,
  error,
}

// -----------------------------------------------------------------------------
// OPERATION RESULT
// -----------------------------------------------------------------------------

class CustomCommandOperationResult<T> {
  final CustomCommandOperationStatus status;
  final T? data;
  final String message;
  final List<String> errors;
  final Object? error;

  const CustomCommandOperationResult({
    required this.status,
    required this.message,
    this.data,
    this.errors = const [],
    this.error,
  });

  bool get isSuccess =>
      status == CustomCommandOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory CustomCommandOperationResult.success({
    T? data,
    String message = 'Operation completed successfully.',
  }) {
    return CustomCommandOperationResult<T>(
      status: CustomCommandOperationStatus.success,
      data: data,
      message: message,
    );
  }

  factory CustomCommandOperationResult.failure({
    required CustomCommandOperationStatus status,
    required String message,
    List<String> errors = const [],
    Object? error,
  }) {
    return CustomCommandOperationResult<T>(
      status: status,
      message: message,
      errors: List.unmodifiable(errors),
      error: error,
    );
  }
}

// -----------------------------------------------------------------------------
// CUSTOM COMMANDS PROVIDER
// -----------------------------------------------------------------------------

/// State manager for a single local user's custom commands.
///
/// Every provider instance is bound to one `userId`. The provider rejects
/// commands owned by another user and never calls the repository's legacy
/// global `deleteAllCommands()` method.
///
/// The provider stores command definitions only. It never executes actions.
/// At execution time the trusted command executor must re-check:
/// - action registry membership and argument schema;
/// - Approved Apps app-level permission;
/// - individual app capability approval;
/// - Android runtime/special permissions;
/// - action risk and confirmation policy.
class CustomCommandsProvider extends ChangeNotifier {
  CustomCommandsProvider({
    required this.repository,
    required this.userId,
  }) {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty || normalizedUserId.length > 128) {
      throw ArgumentError.value(
        userId,
        'userId',
        'A valid local user ID is required.',
      );
    }
  }

  final CustomCommandsRepository repository;

  /// Local `users.id` value. The database schema stores this as TEXT.
  final String userId;

  List<CustomCommandModel> _commands = [];
  String _searchQuery = '';

  CustomCommandsLoadingStatus _loadingStatus =
      CustomCommandsLoadingStatus.initial;

  String? _errorMessage;

  bool _isCreating = false;
  bool _isUpdating = false;
  bool _isDeleting = false;
  bool _isDisposed = false;

  int _loadGeneration = 0;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  List<CustomCommandModel> get commands => List.unmodifiable(_commands);

  String get searchQuery => _searchQuery;

  CustomCommandsLoadingStatus get loadingStatus => _loadingStatus;

  String? get errorMessage => _errorMessage;

  bool get isLoading =>
      _loadingStatus == CustomCommandsLoadingStatus.loading;

  bool get isLoaded =>
      _loadingStatus == CustomCommandsLoadingStatus.loaded;

  bool get hasError =>
      _loadingStatus == CustomCommandsLoadingStatus.error;

  bool get isEmpty => _commands.isEmpty;

  bool get hasCommands => _commands.isNotEmpty;

  bool get isCreating => _isCreating;

  bool get isUpdating => _isUpdating;

  bool get isDeleting => _isDeleting;

  int get totalCommands => _commands.length;

  int get enabledCommands =>
      _commands.where((command) => command.isEnabled && !command.isArchived).length;

  int get disabledCommands =>
      _commands.where((command) => !command.isEnabled && !command.isArchived).length;

  int get archivedCommands =>
      _commands.where((command) => command.isArchived).length;

  int get voiceEnabledCommands =>
      _commands.where((command) => command.canBeTriggeredByVoice).length;

  int get textEnabledCommands =>
      _commands.where((command) => command.canBeTriggeredByText).length;

  int get commandsRequiringConfirmation =>
      _commands.where((command) => command.needsConfirmation).length;

  int get highRiskCommands =>
      _commands.where((command) => command.isHighRisk).length;

  int get totalSuccessfulUsages =>
      _commands.fold<int>(0, (total, command) => total + command.usageCount);

  // ---------------------------------------------------------------------------
  // FILTERED COMMANDS
  // ---------------------------------------------------------------------------

  List<CustomCommandModel> get filteredCommands {
    final query = CustomCommandModel.normalizePhrase(_searchQuery);
    final visible = _commands.where((command) => !command.isArchived);

    if (query.isEmpty) {
      return List.unmodifiable(visible);
    }

    return List.unmodifiable(visible.where((command) {
      final fields = <String>[
        command.name,
        command.phrase,
        command.actionId,
        command.description,
        ...command.alternativePhrases,
        ...command.tags,
      ];

      return fields.any(
            (field) => CustomCommandModel.normalizePhrase(field).contains(query),
      );
    }));
  }

  List<CustomCommandModel> get enabledCommandsList => List.unmodifiable(
    _commands.where(
          (command) => command.isEnabled && !command.isArchived,
    ),
  );

  List<CustomCommandModel> get disabledCommandsList => List.unmodifiable(
    _commands.where(
          (command) => !command.isEnabled && !command.isArchived,
    ),
  );

  List<CustomCommandModel> get archivedCommandsList => List.unmodifiable(
    _commands.where((command) => command.isArchived),
  );

  List<CustomCommandModel> get voiceCommands =>
      List.unmodifiable(_commands.where((command) => command.canBeTriggeredByVoice));

  List<CustomCommandModel> get textCommands =>
      List.unmodifiable(_commands.where((command) => command.canBeTriggeredByText));

  List<CustomCommandModel> get confirmationRequiredCommands =>
      List.unmodifiable(_commands.where((command) => command.needsConfirmation));

  // ---------------------------------------------------------------------------
  // INITIALIZATION AND LOADING
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<List<CustomCommandModel>>>
  initialize() => loadCommands();

  Future<CustomCommandOperationResult<List<CustomCommandModel>>>
  loadCommands() async {
    final generation = ++_loadGeneration;
    _loadingStatus = CustomCommandsLoadingStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final loaded = repository is UserScopedCustomCommandsRepository
          ? await (repository as UserScopedCustomCommandsRepository)
          .getCommandsForUser(userId)
          : await repository.getAllCommands();

      if (_isDisposed || generation != _loadGeneration) {
        return CustomCommandOperationResult.success(
          data: loaded,
          message: 'Outdated command loading result ignored.',
        );
      }

      // Fail closed: never expose a command owned by another local user.
      final foreign = loaded.where((command) => !_belongsToCurrentUser(command));
      if (foreign.isNotEmpty) {
        _commands = _sortCommands(
          loaded.where(_belongsToCurrentUser).toList(),
        );
        _loadingStatus = _commands.isEmpty
            ? CustomCommandsLoadingStatus.empty
            : CustomCommandsLoadingStatus.loaded;
        _errorMessage =
        'Some commands were hidden because they belong to another user.';
        _notify();

        return CustomCommandOperationResult.failure(
          status: CustomCommandOperationStatus.unauthorized,
          message: _errorMessage!,
        );
      }

      _commands = _sortCommands(loaded);
      _updateLoadingStatus();
      _notify();

      return CustomCommandOperationResult.success(
        data: commands,
        message: _commands.isEmpty
            ? 'No custom commands found.'
            : 'Custom commands loaded successfully.',
      );
    } catch (error) {
      if (!_isDisposed && generation == _loadGeneration) {
        _loadingStatus = CustomCommandsLoadingStatus.error;
        _errorMessage = 'Unable to load custom commands.';
        _notify();
      }

      return CustomCommandOperationResult.failure(
        status: CustomCommandOperationStatus.storageError,
        message: 'Unable to load custom commands.',
        error: error,
      );
    }
  }

  Future<CustomCommandOperationResult<List<CustomCommandModel>>>
  refreshCommands() => loadCommands();

  // ---------------------------------------------------------------------------
  // CREATE
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<CustomCommandModel>>
  createCommand(CustomCommandModel command) async {
    if (_isCreating) {
      return _failure(
        CustomCommandOperationStatus.error,
        'A command creation operation is already in progress.',
      );
    }

    final owned = _attachOrValidateOwner(command);
    if (owned == null) {
      return _failure(
        CustomCommandOperationStatus.unauthorized,
        'This command belongs to a different local user.',
      );
    }

    final validationErrors = owned.validate();
    if (validationErrors.isNotEmpty) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Please correct the command details.',
        errors: validationErrors,
      );
    }

    if (owned.isArchived) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'An archived command cannot be created.',
      );
    }

    if (_findLocalById(owned.commandId) != null) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'A command with this ID already exists.',
      );
    }

    final duplicate = _findDuplicatePhrase(owned);
    if (duplicate != null) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'One or more phrases are already used by another command.',
        errors: ['Conflicting command: ${duplicate.name}'],
      );
    }

    _isCreating = true;
    _notify();

    try {
      await repository.insertCommand(owned);

      if (_isDisposed) {
        return CustomCommandOperationResult.success(
          data: owned,
          message: 'Custom command saved.',
        );
      }

      _commands = _sortCommands([..._commands, owned]);
      _updateLoadingStatus();

      return CustomCommandOperationResult.success(
        data: owned,
        message: 'Custom command created successfully.',
      );
    } catch (error) {
      return CustomCommandOperationResult.failure(
        status: CustomCommandOperationStatus.storageError,
        message: 'Unable to save the custom command.',
        error: error,
      );
    } finally {
      _isCreating = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<CustomCommandModel>>
  updateCommand(CustomCommandModel updatedCommand) async {
    if (_isUpdating) {
      return _failure(
        CustomCommandOperationStatus.error,
        'Another command update is already in progress.',
      );
    }

    final existing = _findLocalById(updatedCommand.commandId);
    if (existing == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }

    if (!_belongsToCurrentUser(updatedCommand) &&
        updatedCommand.userId.trim().isNotEmpty) {
      return _failure(
        CustomCommandOperationStatus.unauthorized,
        'This command belongs to a different local user.',
      );
    }

    if (existing.commandId != updatedCommand.commandId) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'The command ID cannot be changed.',
      );
    }

    final owned = updatedCommand.copyWith(userId: userId);
    final validationErrors = owned.validate();
    if (validationErrors.isNotEmpty) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Please correct the command details.',
        errors: validationErrors,
      );
    }

    final duplicate = _findDuplicatePhrase(
      owned,
      excludedCommandId: owned.commandId,
    );
    if (duplicate != null) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'One or more phrases are already used by another command.',
        errors: ['Conflicting command: ${duplicate.name}'],
      );
    }

    _isUpdating = true;
    _notify();

    try {
      await repository.updateCommand(owned);
      if (!_isDisposed) {
        _replaceLocalCommand(owned);
        _updateLoadingStatus();
      }

      return CustomCommandOperationResult.success(
        data: owned,
        message: 'Custom command updated successfully.',
      );
    } catch (error) {
      return CustomCommandOperationResult.failure(
        status: CustomCommandOperationStatus.storageError,
        message: 'Unable to update the custom command.',
        error: error,
      );
    } finally {
      _isUpdating = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<void>> deleteCommand(
      String commandId,
      ) async {
    final normalizedId = commandId.trim();
    if (normalizedId.isEmpty || normalizedId.length > 128) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'A valid command ID is required.',
      );
    }
    commandId = normalizedId;
    if (_isDeleting) {
      return _failure(
        CustomCommandOperationStatus.error,
        'Another deletion operation is already in progress.',
      );
    }

    final existing = _findLocalById(commandId);
    if (existing == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }

    _isDeleting = true;
    _notify();

    try {
      if (repository is UserScopedCustomCommandsRepository) {
        await (repository as UserScopedCustomCommandsRepository)
            .deleteCommandForUser(
          userId: userId,
          commandId: commandId,
        );
      } else {
        // Fallback is safe only after checking that this ID is in the
        // current user's loaded command set. A scoped SQL repository is
        // still recommended to prevent cross-user race conditions.
        await repository.deleteCommand(commandId);
      }

      _commands.removeWhere((command) => command.commandId == commandId);
      _updateLoadingStatus();

      return CustomCommandOperationResult.success(
        message: 'Custom command deleted successfully.',
      );
    } catch (error) {
      return CustomCommandOperationResult.failure(
        status: CustomCommandOperationStatus.storageError,
        message: 'Unable to delete the custom command.',
        error: error,
      );
    } finally {
      _isDeleting = false;
      _notify();
    }
  }

  /// Deletes only the current user's commands.
  ///
  /// Never calls the repository's unscoped `deleteAllCommands()`.
  Future<CustomCommandOperationResult<void>> deleteAllCommands() async {
    if (_isDeleting) {
      return _failure(
        CustomCommandOperationStatus.error,
        'Another deletion operation is already in progress.',
      );
    }

    _isDeleting = true;
    _notify();

    try {
      if (repository is UserScopedCustomCommandsRepository) {
        await (repository as UserScopedCustomCommandsRepository)
            .deleteAllCommandsForUser(userId);
      } else {
        // Legacy repository fallback: delete the current user's loaded IDs
        // individually rather than deleting every user's records.
        final ownedIds = _commands
            .where(_belongsToCurrentUser)
            .map((command) => command.commandId)
            .toList(growable: false);

        for (final id in ownedIds) {
          await repository.deleteCommand(id);
        }
      }

      _commands.clear();
      _searchQuery = '';
      _updateLoadingStatus();

      return CustomCommandOperationResult.success(
        message: 'Your custom commands were deleted.',
      );
    } catch (error) {
      // Refresh from storage so UI state does not falsely claim every row
      // was deleted if a legacy per-row deletion failed part-way through.
      await _reloadAfterMutationFailure();

      return CustomCommandOperationResult.failure(
        status: CustomCommandOperationStatus.storageError,
        message: 'Unable to delete all your custom commands.',
        error: error,
      );
    } finally {
      _isDeleting = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // ENABLE / DISABLE / ARCHIVE
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<CustomCommandModel>>
  enableCommand(String commandId) =>
      _changeEnabledState(commandId, enabled: true);

  Future<CustomCommandOperationResult<CustomCommandModel>>
  disableCommand(
      String commandId, {
        String? reason,
      }) =>
      _changeEnabledState(
        commandId,
        enabled: false,
        reason: reason,
      );

  Future<CustomCommandOperationResult<CustomCommandModel>>
  toggleCommand(String commandId) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    return _changeEnabledState(commandId, enabled: !command.isEnabled);
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  _changeEnabledState(
      String commandId, {
        required bool enabled,
        String? reason,
      }) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }

    if (command.isArchived && enabled) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Restore this archived command before enabling it.',
      );
    }

    final updated = enabled
        ? command.enable()
        : command.disable(reason: reason);

    // High/critical commands cannot be enabled without confirmation.
    if (enabled && updated.isHighRisk && !updated.needsConfirmation) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'High-risk and critical commands must require confirmation.',
      );
    }

    return updateCommand(updated);
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  archiveCommand(String commandId) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    return updateCommand(command.archive());
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  restoreCommand(String commandId) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    final restored = command.restore();
    final duplicate = _findDuplicatePhrase(
      restored,
      excludedCommandId: restored.commandId,
    );
    if (duplicate != null) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'Cannot restore because another command now uses the same phrase.',
        errors: ['Conflicting command: ${duplicate.name}'],
      );
    }
    return updateCommand(restored);
  }

  // ---------------------------------------------------------------------------
  // PHRASE MANAGEMENT
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<CustomCommandModel>>
  addAlternativePhrase(
      String commandId,
      String newPhrase,
      ) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }

    final normalized = CustomCommandModel.normalizePhrase(newPhrase);
    if (normalized.isEmpty) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Please enter a valid alternative phrase.',
      );
    }

    if (command.normalizedPhrases.contains(normalized)) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'This phrase is already assigned to this command.',
      );
    }

    final candidate = command.copyWith(
      alternativePhrases: [
        ...command.alternativePhrases,
        newPhrase.trim(),
      ],
      updatedAt: DateTime.now(),
    );

    final duplicate = _findDuplicatePhrase(
      candidate,
      excludedCommandId: commandId,
    );
    if (duplicate != null) {
      return _failure(
        CustomCommandOperationStatus.duplicateCommand,
        'This phrase is already assigned to another command.',
        errors: ['Conflicting command: ${duplicate.name}'],
      );
    }

    return updateCommand(candidate);
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  removeAlternativePhrase(
      String commandId,
      String phraseToRemove,
      ) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }

    final normalized = CustomCommandModel.normalizePhrase(phraseToRemove);
    if (normalized.isEmpty) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Alternative phrase not found.',
      );
    }

    final updatedPhrases = command.alternativePhrases
        .where(
          (phrase) => CustomCommandModel.normalizePhrase(phrase) != normalized,
    )
        .toList();

    if (updatedPhrases.length == command.alternativePhrases.length) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'Alternative phrase not found.',
      );
    }

    return updateCommand(
      command.copyWith(
        alternativePhrases: updatedPhrases,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // INPUT CHANNEL SETTINGS
  // ---------------------------------------------------------------------------

  Future<CustomCommandOperationResult<CustomCommandModel>>
  setVoiceEnabled(String commandId, bool enabled) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    if (!enabled && !command.textEnabled) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'At least one input method must remain enabled.',
      );
    }
    return updateCommand(
      command.copyWith(
        voiceEnabled: enabled,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  setTextEnabled(String commandId, bool enabled) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    if (!enabled && !command.voiceEnabled) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'At least one input method must remain enabled.',
      );
    }
    return updateCommand(
      command.copyWith(
        textEnabled: enabled,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  setRoutineAllowed(String commandId, bool allowed) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    return updateCommand(
      command.copyWith(
        allowInRoutines: allowed,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SEARCH
  // ---------------------------------------------------------------------------

  void searchCommands(String query) {
    _searchQuery = query;
    _notify();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;
    _searchQuery = '';
    _notify();
  }

  void clearLocalSearch() => clearSearch();

  // ---------------------------------------------------------------------------
  // LOOKUP / MATCHING
  // ---------------------------------------------------------------------------

  CustomCommandModel? getCommandById(String commandId) =>
      _findLocalById(commandId);

  /// Returns an exact phrase match only. This method never executes it.
  CustomCommandModel? findMatchingCommand(
      String input, {
        required bool voiceInput,
      }) {
    final normalized = CustomCommandModel.normalizePhrase(input);
    if (normalized.isEmpty) return null;

    for (final command in _commands) {
      if (command.isArchived || !command.isEnabled) continue;
      final matches = voiceInput
          ? command.matchesVoicePhrase(input)
          : command.matchesTextPhrase(input);
      if (matches) return command;
    }
    return null;
  }

  List<CustomCommandModel> findAllMatchingCommands(
      String input, {
        required bool voiceInput,
      }) {
    final normalized = CustomCommandModel.normalizePhrase(input);
    if (normalized.isEmpty) return const [];

    return List.unmodifiable(
      _commands.where((command) {
        if (command.isArchived || !command.isEnabled) return false;
        return voiceInput
            ? command.matchesVoicePhrase(input)
            : command.matchesTextPhrase(input);
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // USAGE TRACKING
  // ---------------------------------------------------------------------------

  /// Call only after the trusted action executor reports success.
  Future<CustomCommandOperationResult<CustomCommandModel>>
  recordSuccessfulUsage(String commandId) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    if (!command.isEnabled || command.isArchived) {
      return _failure(
        CustomCommandOperationStatus.invalidInput,
        'A disabled or archived command cannot record a successful execution.',
      );
    }
    return updateCommand(command.recordSuccessfulUsage());
  }

  Future<CustomCommandOperationResult<CustomCommandModel>>
  recordFailedUsage(
      String commandId, {
        String? errorCode,
      }) async {
    final command = _findLocalById(commandId);
    if (command == null) {
      return _failure(
        CustomCommandOperationStatus.commandNotFound,
        'Custom command not found.',
      );
    }
    return updateCommand(
      command.recordFailedUsage(errorCode: errorCode),
    );
  }

  // ---------------------------------------------------------------------------
  // DUPLICATE DETECTION / INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  CustomCommandModel? _findDuplicatePhrase(
      CustomCommandModel candidate, {
        String? excludedCommandId,
      }) {
    final candidatePhrases = candidate.normalizedPhrases.toSet();

    for (final existing in _commands) {
      // Archived commands remain stored and their phrases are still reserved
      // by the current database uniqueness rule. Do not allow a new command
      // to claim a phrase that will fail at persistence time.
      if (existing.commandId == excludedCommandId ||
          !_belongsToCurrentUser(existing)) {
        continue;
      }

      if (candidatePhrases
          .intersection(existing.normalizedPhrases.toSet())
          .isNotEmpty) {
        return existing;
      }
    }
    return null;
  }

  CustomCommandModel? _findLocalById(String commandId) {
    final id = commandId.trim();
    if (id.isEmpty) return null;

    for (final command in _commands) {
      if (command.commandId == id && _belongsToCurrentUser(command)) {
        return command;
      }
    }
    return null;
  }

  bool _belongsToCurrentUser(CustomCommandModel command) {
    final owner = command.userId.trim();
    final currentUser = userId.trim();
    return owner.isNotEmpty && currentUser.isNotEmpty && owner == currentUser;
  }

  CustomCommandModel? _attachOrValidateOwner(
      CustomCommandModel command,
      ) {
    final owner = command.userId.trim();
    if (owner.isNotEmpty && owner != userId.trim()) return null;
    return command.copyWith(userId: userId.trim());
  }

  void _replaceLocalCommand(CustomCommandModel updatedCommand) {
    final index = _commands.indexWhere(
          (command) =>
      command.commandId == updatedCommand.commandId &&
          _belongsToCurrentUser(command),
    );
    if (index == -1) return;

    final updated = List<CustomCommandModel>.from(_commands);
    updated[index] = updatedCommand;
    _commands = _sortCommands(updated);
  }

  List<CustomCommandModel> _sortCommands(
      List<CustomCommandModel> commands,
      ) {
    final result = List<CustomCommandModel>.from(commands);
    result.sort((a, b) {
      if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
      if (a.isEnabled != b.isEnabled) return a.isEnabled ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return result;
  }

  void _updateLoadingStatus() {
    _loadingStatus = _commands.isEmpty
        ? CustomCommandsLoadingStatus.empty
        : CustomCommandsLoadingStatus.loaded;
    _errorMessage = null;
  }

  Future<void> _reloadAfterMutationFailure() async {
    try {
      final rows = repository is UserScopedCustomCommandsRepository
          ? await (repository as UserScopedCustomCommandsRepository)
          .getCommandsForUser(userId)
          : await repository.getAllCommands();
      if (!_isDisposed) {
        _commands = _sortCommands(
          rows.where(_belongsToCurrentUser).toList(),
        );
        _updateLoadingStatus();
      }
    } catch (_) {
      // Preserve the last known state and surface the original mutation error.
    }
  }

  CustomCommandOperationResult<T> _failure<T>(
      CustomCommandOperationStatus status,
      String message, {
        List<String> errors = const [],
        Object? error,
      }) {
    return CustomCommandOperationResult<T>.failure(
      status: status,
      message: message,
      errors: errors,
      error: error,
    );
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    if (_loadingStatus == CustomCommandsLoadingStatus.error) {
      _loadingStatus = _commands.isEmpty
          ? CustomCommandsLoadingStatus.empty
          : CustomCommandsLoadingStatus.loaded;
    }
    _notify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    super.dispose();
  }
}
