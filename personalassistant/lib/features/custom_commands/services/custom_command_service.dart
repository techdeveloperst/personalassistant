import '../models/custom_command_model.dart';

/// Local storage contract for custom commands.
///
/// Implement this with the app's Drift repository. This service does not use
/// Firebase, Supabase, a network API, or dynamically executable command code.
abstract class CustomCommandsDataSource {
  Future<List<CustomCommandModel>> getAllCommands();

  Future<CustomCommandModel?> getCommandById(String commandId);

  Future<void> insertCommand(CustomCommandModel command);

  Future<void> updateCommand(CustomCommandModel command);

  Future<void> setCommandEnabled({
    required String commandId,
    required bool isEnabled,
    String? disabledReason,
  });

  Future<void> deleteCommand(String commandId);

  /// Legacy global delete. The service intentionally does not call this
  /// method because commands are owned by individual local users.
  Future<void> deleteAllCommands();
}

/// Optional contract for repositories that enforce ownership in SQL.
///
/// Prefer implementing this interface in the Drift repository. It prevents
/// one local user's service instance from reading or changing another user's
/// commands.
abstract class UserScopedCustomCommandsDataSource
    implements CustomCommandsDataSource {
  Future<List<CustomCommandModel>> getCommandsForUser(String userId);

  Future<CustomCommandModel?> getCommandForUser({
    required String userId,
    required String commandId,
  });

  Future<void> insertCommandForUser({
    required String userId,
    required CustomCommandModel command,
  });

  Future<void> updateCommandForUser({
    required String userId,
    required CustomCommandModel command,
  });

  Future<void> setCommandEnabledForUser({
    required String userId,
    required String commandId,
    required bool isEnabled,
    String? disabledReason,
  });

  Future<void> deleteCommandForUser({
    required String userId,
    required String commandId,
  });

  Future<void> deleteAllCommandsForUser(String userId);
}

/// Errors raised by [CustomCommandsService].
class CustomCommandsServiceException implements Exception {
  final String message;
  final String? code;
  final Object? cause;

  const CustomCommandsServiceException(
      this.message, {
        this.code,
        this.cause,
      });

  @override
  String toString() => message;
}

/// Business logic for user-defined command definitions.
///
/// A command is only a mapping from a phrase to a trusted action ID plus
/// validated arguments. This service never evaluates scripts, invokes code
/// stored in arguments, or executes actions directly.
///
/// The command executor must still resolve [CustomCommandModel.actionId]
/// through the trusted action registry and re-check app approvals,
/// capabilities, Android permissions, routine policy and confirmation policy
/// immediately before execution.
class CustomCommandsService {
  final CustomCommandsDataSource dataSource;

  /// Local user ID from the app's authenticated/local session.
  ///
  /// Keep this as the local users-table ID (TEXT). It is optional only for
  /// compatibility with legacy, single-user data sources. For multi-user
  /// safety, pass it and implement [UserScopedCustomCommandsDataSource].
  final String? userId;

  CustomCommandsService({
    required this.dataSource,
    String? userId,
  }) : userId = _normalizeOptionalUserId(userId);

  static String? _normalizeOptionalUserId(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  bool get _isScoped => dataSource is UserScopedCustomCommandsDataSource;

  String get _requiredUserId {
    final id = userId;
    if (id == null) {
      throw const CustomCommandsServiceException(
        'A local user session is required for this operation.',
        code: 'USER_CONTEXT_REQUIRED',
      );
    }
    return id;
  }

  void _ensureOwner(CustomCommandModel command) {
    final expectedUserId = userId;
    if (expectedUserId == null) {
      if (_isScoped) {
        throw const CustomCommandsServiceException(
          'A local user session is required for this operation.',
          code: 'USER_CONTEXT_REQUIRED',
        );
      }
      return;
    }

    if (command.userId.trim().isEmpty ||
        command.userId.trim() != expectedUserId.trim()) {
      throw const CustomCommandsServiceException(
        'This command does not belong to the current local user.',
        code: 'COMMAND_OWNER_MISMATCH',
      );
    }
  }

  Future<List<CustomCommandModel>> _readCommands() async {
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      final commands = await source.getCommandsForUser(_requiredUserId);
      for (final command in commands) {
        _ensureOwner(command);
      }
      return commands;
    }

    final commands = await dataSource.getAllCommands();
    final expectedUserId = userId;

    // A legacy source may still return every row. Filter it before exposing
    // data whenever the current local user is known.
    if (expectedUserId != null) {
      return commands
          .where((command) => command.userId == expectedUserId)
          .toList(growable: true);
    }

    return commands;
  }

  Future<CustomCommandModel?> _readCommand(String commandId) async {
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      final command = await source.getCommandForUser(
        userId: _requiredUserId,
        commandId: commandId,
      );
      if (command != null) _ensureOwner(command);
      return command;
    }

    final command = await dataSource.getCommandById(commandId);
    if (command == null) return null;
    _ensureOwner(command);
    return command;
  }

  Future<void> _insert(CustomCommandModel command) async {
    _ensureOwner(command);
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      await source.insertCommandForUser(
        userId: _requiredUserId,
        command: command,
      );
      return;
    }
    await dataSource.insertCommand(command);
  }

  Future<void> _update(CustomCommandModel command) async {
    _ensureOwner(command);
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      await source.updateCommandForUser(
        userId: _requiredUserId,
        command: command,
      );
      return;
    }
    await dataSource.updateCommand(command);
  }

  Future<void> _setEnabled({
    required String commandId,
    required bool isEnabled,
    String? disabledReason,
  }) async {
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      await source.setCommandEnabledForUser(
        userId: _requiredUserId,
        commandId: commandId,
        isEnabled: isEnabled,
        disabledReason: disabledReason,
      );
      return;
    }
    await dataSource.setCommandEnabled(
      commandId: commandId,
      isEnabled: isEnabled,
      disabledReason: disabledReason,
    );
  }

  Future<void> _delete(String commandId) async {
    if (_isScoped) {
      final source = dataSource as UserScopedCustomCommandsDataSource;
      await source.deleteCommandForUser(
        userId: _requiredUserId,
        commandId: commandId,
      );
      return;
    }
    await dataSource.deleteCommand(commandId);
  }

  // ---------------------------------------------------------------------------
  // LOAD
  // ---------------------------------------------------------------------------

  Future<List<CustomCommandModel>> getAllCommands() async {
    try {
      final commands = await _readCommands();

      // Archived rows remain in storage for phrase uniqueness, but are not
      // presented as active commands and can never be matched for execution.
      final visibleCommands =
      commands.where((command) => !command.isArchived).toList();

      visibleCommands.sort((a, b) {
        final dateComparison = b.updatedAt.compareTo(a.updatedAt);
        if (dateComparison != 0) return dateComparison;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      return List<CustomCommandModel>.unmodifiable(visibleCommands);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to load custom commands.',
        code: 'LOAD_COMMANDS_FAILED',
        cause: error,
      );
    }
  }

  /// Returns a command by ID. Archived commands are hidden by default.
  Future<CustomCommandModel?> getCommandById(String commandId) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) return null;
      return command;
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to load the selected command.',
        code: 'LOAD_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  /// Explicitly retrieves an archived command for restore/archive management.
  Future<CustomCommandModel?> getCommandIncludingArchived(
      String commandId,
      ) async {
    final id = _validateId(commandId);
    try {
      return await _readCommand(id);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to load the selected command.',
        code: 'LOAD_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // CREATE
  // ---------------------------------------------------------------------------

  Future<CustomCommandModel> createCommand(
      CustomCommandModel command,
      ) async {
    _validateCommand(command);
    _validateId(command.commandId);
    _ensureOwner(command);

    try {
      final existingCommands = await _readCommands();

      _checkDuplicateName(
        command: command,
        existingCommands: existingCommands,
      );

      // The current Drift unique key includes archived rows too. Therefore
      // phrases stay reserved after archive until the row is permanently
      // deleted or the database index is changed to a partial unique index.
      _checkDuplicatePhrases(
        command: command,
        existingCommands: existingCommands,
      );

      if (existingCommands.any(
            (existing) => existing.commandId == command.commandId,
      )) {
        throw const CustomCommandsServiceException(
          'A command with this ID already exists.',
          code: 'DUPLICATE_COMMAND_ID',
        );
      }

      await _insert(command);
      return command;
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to save the custom command.',
        code: 'CREATE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  Future<CustomCommandModel> updateCommand(
      CustomCommandModel command,
      ) async {
    _validateCommand(command);
    final id = _validateId(command.commandId);
    _ensureOwner(command);

    try {
      final existing = await _readCommand(id);
      if (existing == null || existing.isArchived) {
        throw const CustomCommandsServiceException(
          'The command you are trying to edit no longer exists.',
          code: 'COMMAND_NOT_FOUND',
        );
      }

      if (existing.commandId != command.commandId) {
        throw const CustomCommandsServiceException(
          'The command ID cannot be changed.',
          code: 'COMMAND_ID_CHANGED',
        );
      }

      // Preserve immutable ownership from the stored row.
      if (existing.userId.isNotEmpty &&
          command.userId != existing.userId) {
        throw const CustomCommandsServiceException(
          'The command owner cannot be changed.',
          code: 'COMMAND_OWNER_MISMATCH',
        );
      }

      final allCommands = await _readCommands();
      _checkDuplicateName(
        command: command,
        existingCommands: allCommands,
        excludedCommandId: id,
      );
      _checkDuplicatePhrases(
        command: command,
        existingCommands: allCommands,
        excludedCommandId: id,
      );

      final updatedCommand = command.copyWith(updatedAt: DateTime.now());
      await _update(updatedCommand);
      return updatedCommand;
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to update the custom command.',
        code: 'UPDATE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // ENABLE / DISABLE
  // ---------------------------------------------------------------------------

  Future<void> enableCommand(String commandId) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }

      _validateCommand(command);
      if (command.isHighRisk && !command.requiresConfirmation) {
        throw const CustomCommandsServiceException(
          'High-risk and critical commands must require confirmation.',
          code: 'CONFIRMATION_REQUIRED',
        );
      }

      await _setEnabled(commandId: id, isEnabled: true);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to enable this command.',
        code: 'ENABLE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  Future<void> disableCommand(
      String commandId, {
        String reason = 'Disabled by user.',
      }) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }

      await _setEnabled(
        commandId: id,
        isEnabled: false,
        disabledReason: reason.trim().isEmpty
            ? 'Disabled by user.'
            : reason.trim(),
      );
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to disable this command.',
        code: 'DISABLE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // ARCHIVE / RESTORE / PER-MODE CONTROLS
  // ---------------------------------------------------------------------------

  Future<void> archiveCommand(String commandId) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }
      // Archiving always disables the command before setting deletedAt.
      final archived = command.archive().copyWith(updatedAt: DateTime.now());
      await _update(archived);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to archive this command.',
        code: 'ARCHIVE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  Future<void> restoreCommand(String commandId) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || !command.isArchived) {
        throw const CustomCommandsServiceException(
          'Archived command not found.',
          code: 'ARCHIVED_COMMAND_NOT_FOUND',
        );
      }

      final restored = command.restore();
      _validateCommand(restored);
      final allCommands = await _readCommands();
      _checkDuplicateName(
        command: restored,
        existingCommands: allCommands,
        excludedCommandId: id,
      );
      _checkDuplicatePhrases(
        command: restored,
        existingCommands: allCommands,
        excludedCommandId: id,
      );
      // Restore is intentionally disabled. The user must explicitly enable it.
      await _update(restored);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to restore this command.',
        code: 'RESTORE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  Future<void> setVoiceEnabled(
      String commandId, {
        required bool enabled,
      }) =>
      _updateInputMode(commandId, voiceEnabled: enabled);

  Future<void> setTextEnabled(
      String commandId, {
        required bool enabled,
      }) =>
      _updateInputMode(commandId, textEnabled: enabled);

  Future<void> _updateInputMode(
      String commandId, {
        bool? voiceEnabled,
        bool? textEnabled,
      }) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }
      final updated = command.copyWith(
        voiceEnabled: voiceEnabled,
        textEnabled: textEnabled,
        updatedAt: DateTime.now(),
      );
      _validateCommand(updated);
      await _update(updated);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to update command input settings.',
        code: 'UPDATE_INPUT_MODE_FAILED',
        cause: error,
      );
    }
  }

  Future<void> setRoutineAllowed(
      String commandId, {
        required bool allowed,
      }) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }
      await _update(
        command.copyWith(
          allowInRoutines: allowed,
          updatedAt: DateTime.now(),
        ),
      );
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to update routine access.',
        code: 'UPDATE_ROUTINE_ACCESS_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  Future<void> deleteCommand(String commandId) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }
      await _delete(id);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to delete the custom command.',
        code: 'DELETE_COMMAND_FAILED',
        cause: error,
      );
    }
  }

  /// Deletes only the current user's commands.
  ///
  /// For a legacy source, rows are deleted one at a time after filtering by
  /// owner. The unsafe global delete method is never called.
  Future<void> deleteAllCommands() async {
    try {
      if (_isScoped) {
        await (dataSource as UserScopedCustomCommandsDataSource)
            .deleteAllCommandsForUser(_requiredUserId);
        return;
      }

      final commands = await _readCommands();
      if (userId == null && commands.isNotEmpty) {
        throw const CustomCommandsServiceException(
          'A local user session is required to safely delete commands.',
          code: 'USER_CONTEXT_REQUIRED',
        );
      }

      for (final command in commands) {
        _ensureOwner(command);
        await dataSource.deleteCommand(command.commandId);
      }
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        "Unable to delete this user's custom commands.",
        code: 'DELETE_ALL_COMMANDS_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // SEARCH / MATCHING
  // ---------------------------------------------------------------------------

  Future<List<CustomCommandModel>> searchCommands(String query) async {
    final normalizedQuery = CustomCommandModel.normalizePhrase(query);
    final commands = await getAllCommands();
    if (normalizedQuery.isEmpty) return commands;

    final results = commands.where((command) {
      final values = <String>[
        command.name,
        command.phrase,
        ...command.alternativePhrases,
        command.description,
        command.actionId,
        ...command.tags,
        command.category.name,
      ];
      return values.any(
            (value) => CustomCommandModel.normalizePhrase(value)
            .contains(normalizedQuery),
      );
    }).toList(growable: false);

    return List<CustomCommandModel>.unmodifiable(results);
  }

  Future<List<CustomCommandModel>> getEnabledCommands() async {
    final commands = await getAllCommands();
    return List.unmodifiable(commands.where((command) => command.isEnabled));
  }

  Future<List<CustomCommandModel>> getDisabledCommands() async {
    final commands = await getAllCommands();
    return List.unmodifiable(commands.where((command) => !command.isEnabled));
  }

  Future<List<CustomCommandModel>> getCommandsForVoice() async {
    final commands = await getAllCommands();
    return List.unmodifiable(
      commands.where((command) => command.canBeTriggeredByVoice),
    );
  }

  Future<List<CustomCommandModel>> getCommandsForText() async {
    final commands = await getAllCommands();
    return List.unmodifiable(
      commands.where((command) => command.canBeTriggeredByText),
    );
  }

  /// Exact phrase matching only. No fuzzy inference or automatic execution.
  Future<CustomCommandModel?> findMatchingVoiceCommand(String transcript) async {
    final matches = await findAllMatchingVoiceCommands(transcript);
    if (matches.isEmpty) return null;
    if (matches.length > 1) {
      throw const CustomCommandsServiceException(
        'More than one command matches this phrase. Resolve duplicate phrases before use.',
        code: 'AMBIGUOUS_COMMAND_MATCH',
      );
    }
    return matches.single;
  }

  Future<List<CustomCommandModel>> findAllMatchingVoiceCommands(
      String transcript,
      ) async {
    final normalized = CustomCommandModel.normalizePhrase(transcript);
    if (normalized.isEmpty) return const [];

    final commands = await getCommandsForVoice();
    final matches = commands
        .where((command) => command.matchesVoicePhrase(normalized))
        .toList(growable: false);

    return List.unmodifiable(matches);
  }

  Future<CustomCommandModel?> findMatchingTextCommand(String text) async {
    final matches = await findAllMatchingTextCommands(text);
    if (matches.isEmpty) return null;
    if (matches.length > 1) {
      throw const CustomCommandsServiceException(
        'More than one command matches this text. Resolve duplicate phrases before use.',
        code: 'AMBIGUOUS_COMMAND_MATCH',
      );
    }
    return matches.single;
  }

  Future<List<CustomCommandModel>> findAllMatchingTextCommands(
      String text,
      ) async {
    final normalized = CustomCommandModel.normalizePhrase(text);
    if (normalized.isEmpty) return const [];

    final commands = await getCommandsForText();
    final matches = commands
        .where((command) => command.matchesTextPhrase(normalized))
        .toList(growable: false);

    return List.unmodifiable(matches);
  }

  // ---------------------------------------------------------------------------
  // USAGE HISTORY
  // ---------------------------------------------------------------------------

  Future<void> recordSuccessfulUsage(String commandId) async {
    await _recordUsage(commandId, success: true);
  }

  Future<void> recordFailedUsage(
      String commandId, {
        String? errorCode,
      }) async {
    await _recordUsage(
      commandId,
      success: false,
      errorCode: errorCode,
    );
  }

  Future<void> _recordUsage(
      String commandId, {
        required bool success,
        String? errorCode,
      }) async {
    final id = _validateId(commandId);
    try {
      final command = await _readCommand(id);
      if (command == null || command.isArchived) {
        throw const CustomCommandsServiceException(
          'Command not found.',
          code: 'COMMAND_NOT_FOUND',
        );
      }
      final updated = (success
          ? command.recordSuccessfulUsage()
          : command.recordFailedUsage(errorCode: _safeErrorCode(errorCode)))
          .copyWith(updatedAt: DateTime.now());
      await _update(updated);
    } on CustomCommandsServiceException {
      rethrow;
    } catch (error) {
      throw CustomCommandsServiceException(
        'Unable to save command usage information.',
        code: 'RECORD_USAGE_FAILED',
        cause: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // STATISTICS
  // ---------------------------------------------------------------------------

  Future<int> getTotalCommandCount() async =>
      (await getAllCommands()).length;

  Future<int> getEnabledCommandCount() async =>
      (await getAllCommands()).where((command) => command.isEnabled).length;

  Future<int> getDisabledCommandCount() async =>
      (await getAllCommands()).where((command) => !command.isEnabled).length;

  Future<int> getConfirmationRequiredCount() async =>
      (await getAllCommands()).where((command) => command.needsConfirmation).length;

  Future<int> getHighRiskCommandCount() async =>
      (await getAllCommands()).where((command) => command.isHighRisk).length;

  // ---------------------------------------------------------------------------
  // VALIDATION / DUPLICATES
  // ---------------------------------------------------------------------------

  void _validateCommand(CustomCommandModel command) {
    final errors = command.validate();
    if (errors.isNotEmpty) {
      throw CustomCommandsServiceException(
        errors.join('\n'),
        code: 'INVALID_COMMAND',
      );
    }

    if (command.isHighRisk && !command.requiresConfirmation) {
      throw const CustomCommandsServiceException(
        'High-risk and critical commands must require confirmation.',
        code: 'CONFIRMATION_REQUIRED',
      );
    }

    // The model can only validate JSON compatibility. The trusted action
    // registry must validate the action ID and its argument schema.
  }

  void _checkDuplicateName({
    required CustomCommandModel command,
    required List<CustomCommandModel> existingCommands,
    String? excludedCommandId,
  }) {
    final normalizedName = _normalize(command.name);
    final duplicate = existingCommands.any((existing) {
      if (existing.commandId == excludedCommandId || existing.isArchived) {
        return false;
      }
      return _normalize(existing.name) == normalizedName;
    });

    if (duplicate) {
      throw const CustomCommandsServiceException(
        'A command with this name already exists.',
        code: 'DUPLICATE_COMMAND_NAME',
      );
    }
  }

  void _checkDuplicatePhrases({
    required CustomCommandModel command,
    required List<CustomCommandModel> existingCommands,
    String? excludedCommandId,
  }) {
    final newPhrases = command.normalizedPhrases.toSet();

    for (final existing in existingCommands) {
      if (existing.commandId == excludedCommandId) continue;

      // Do not skip archived rows: the current Drift unique key is not partial
      // and therefore reserves their normalized trigger phrase as well.
      final existingPhrases = existing.normalizedPhrases.toSet();
      final duplicate = newPhrases.intersection(existingPhrases);
      if (duplicate.isNotEmpty) {
        final phrase = duplicate.first;
        throw CustomCommandsServiceException(
          'The phrase "$phrase" is already used by "${existing.name}". '
              'Choose a different phrase.',
          code: 'DUPLICATE_COMMAND_PHRASE',
        );
      }
    }
  }

  String _normalize(String value) =>
      CustomCommandModel.normalizePhrase(value);

  String _validateId(String commandId) {
    final id = commandId.trim();
    if (id.isEmpty || id.length > 128) {
      throw const CustomCommandsServiceException(
        'A valid command ID is required.',
        code: 'INVALID_COMMAND_ID',
      );
    }
    return id;
  }

  String? _safeErrorCode(String? value) {
    final code = value?.trim();
    if (code == null || code.isEmpty) return null;
    // Store only a short code, never raw exception text or private content.
    return code.length <= 80 ? code : code.substring(0, 80);
  }
}
