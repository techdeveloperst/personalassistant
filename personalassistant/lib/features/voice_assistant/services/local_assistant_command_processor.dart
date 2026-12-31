import 'dart:convert';
import 'dart:math';

import '../models/command_result.dart';
import '../models/voice_command_model.dart';
import '../providers/voice_assistant_provider.dart';
import 'command_execution_service.dart';
import 'intent_recognition_service.dart' as intent;

/// Connects the voice-assistant provider to the existing local intent
/// recognizer and the security-enforcing command execution service.
///
/// Important separation:
/// - process() only recognises and validates. It never executes an action.
/// - execute() delegates execution to CommandExecutionService.
/// - confirm() consumes a one-time local confirmation handle or an execution
///   token returned by CommandExecutionService.
/// - reject() discards the matching pending confirmation.
///
/// This class deliberately does not call CommandEngine. The current
/// CommandEngine.CommandActionExecutor contract and the current
/// CommandExecutionService API have different result/request models and their
/// confirmation lifecycles are not interchangeable. Wiring them together
/// through an unsafe shim could execute an action before the user's approval.
class LocalAssistantCommandProcessor implements AssistantCommandProcessor {
  LocalAssistantCommandProcessor({
    required intent.IntentRecognitionService intentRecognizer,
    required CommandExecutionService executionService,
    this.confirmationLifetime = const Duration(minutes: 2),
  })  : _intentRecognizer = intentRecognizer,
        _executionService = executionService;

  final intent.IntentRecognitionService _intentRecognizer;
  final CommandExecutionService _executionService;
  final Duration confirmationLifetime;
  final Random _secureRandom = Random.secure();

  final Map<String, _PreparedConfirmation> _preparedConfirmations = {};
  bool _isDisposed = false;

  @override
  Future<CommandResult> process(VoiceCommand command) async {
    if (_isDisposed) {
      return _failure(
        command,
        'Kutty command processing is no longer available.',
        code: 'PROCESSOR_DISPOSED',
        failureType: CommandFailureType.serviceUnavailable,
      );
    }

    final validationErrors = command.validate();
    if (validationErrors.isNotEmpty) {
      return _failure(
        command,
        validationErrors.join(' '),
        code: 'INVALID_VOICE_COMMAND',
        failureType: CommandFailureType.invalidInput,
      );
    }

    if (!command.isFinalTranscript) {
      return _failure(
        command,
        'Please wait until I finish recognising your speech.',
        code: 'INTERIM_TRANSCRIPT',
        failureType: CommandFailureType.invalidInput,
        canRetry: true,
      );
    }

    final recognized = await _recognize(
      command.originalText,
      command.inputSource,
    );
    return _mapRecognitionResult(recognized, command);
  }

  @override
  Future<CommandResult> execute(VoiceCommand command) async {
    if (_isDisposed) {
      return _failure(command, 'Kutty is unavailable.', code: 'PROCESSOR_DISPOSED');
    }

    final actionId = command.actionId?.trim();
    if (actionId == null || actionId.isEmpty || command.needsInput) {
      return _failure(
        command,
        'I still need the required command details before I can continue.',
        code: 'COMMAND_NOT_READY',
        failureType: CommandFailureType.missingArguments,
      );
    }

    // A command flagged for confirmation must pass through confirm(), never
    // through execute(). This is a second guard in addition to the provider.
    if (command.requiresConfirmation) {
      return CommandResult.needsConfirmation(
        input: command.originalText,
        actionId: actionId,
        confirmationId: _createPreparedConfirmation(command),
        response: 'Please confirm before I continue.',
        arguments: command.arguments,
        conversationId: command.conversationId,
      );
    }

    final execution = await _executionService.execute(
      actionId: actionId,
      arguments: Map<String, dynamic>.unmodifiable(command.arguments),
    );
    return _mapExecutionResult(execution, command);
  }

  @override
  Future<CommandResult> continueWithInput({
    required VoiceCommand previousCommand,
    required String additionalInput,
  }) async {
    if (_isDisposed) {
      return _failure(previousCommand, 'Kutty is unavailable.', code: 'PROCESSOR_DISPOSED');
    }

    final followUp = additionalInput.trim();
    if (followUp.isEmpty) {
      return CommandResult.needsInput(
        input: previousCommand.originalText,
        missingArguments: previousCommand.missingArguments,
        actionId: previousCommand.actionId,
        conversationId: previousCommand.conversationId,
        response: 'Please provide the missing information.',
      );
    }

    // Re-run the normal recognizer against the complete utterance. The
    // recognizer only extracts values explicitly supported by the registered
    // action schema; it does not guess recipients, dates or package names.
    final combinedInput = '${previousCommand.originalText.trim()} $followUp'.trim();
    final recognized = await _recognize(
      combinedInput,
      previousCommand.inputSource,
    );
    final updatedCommand = previousCommand.copyWith(
      originalText: combinedInput,
      normalizedText: VoiceCommand.normalizeText(combinedInput),
      status: VoiceCommandStatus.recognizing,
      updatedAt: DateTime.now(),
    );
    return _mapRecognitionResult(recognized, updatedCommand);
  }

  @override
  Future<CommandResult> confirm({
    required VoiceCommand command,
    required String confirmationId,
  }) async {
    if (_isDisposed) {
      return _failure(command, 'Kutty is unavailable.', code: 'PROCESSOR_DISPOSED');
    }

    final handle = _preparedConfirmations.remove(confirmationId);
    if (handle != null) {
      if (handle.expiresAt.isBefore(DateTime.now())) {
        return CommandResult.failure(
          response: 'The confirmation request has expired. Please issue the command again.',
          originalInput: command.originalText,
          actionId: command.actionId,
          errorCode: 'CONFIRMATION_EXPIRED',
          failureType: CommandFailureType.confirmationExpired,
        );
      }

      if (!_matchesPreparedCommand(handle, command)) {
        return _failure(
          command,
          'The command changed after it was prepared. Please issue it again.',
          code: 'CONFIRMATION_COMMAND_MISMATCH',
          failureType: CommandFailureType.securityBlocked,
        );
      }

      final actionId = command.actionId?.trim();
      if (actionId == null || actionId.isEmpty) {
        return _failure(command, 'The confirmed action is invalid.', code: 'INVALID_CONFIRMATION_ACTION');
      }

      // This call occurs only after the provider has received explicit user
      // confirmation. If the execution service independently requires its
      // own one-time token, consume that token immediately afterward.
      final firstAttempt = await _executionService.execute(
        actionId: actionId,
        arguments: Map<String, dynamic>.unmodifiable(command.arguments),
      );

      if (firstAttempt.status == CommandExecutionStatus.confirmationRequired) {
        final executionId = firstAttempt.executionId;
        if (executionId == null || executionId.trim().isEmpty) {
          return _failure(
            command,
            'The execution service did not return a valid confirmation token.',
            code: 'MISSING_EXECUTION_CONFIRMATION_ID',
            failureType: CommandFailureType.securityBlocked,
          );
        }
        final confirmed = await _executionService.confirmExecution(executionId);
        return _mapExecutionResult(confirmed, command);
      }

      // The user has already explicitly confirmed in the UI. If the service
      // no longer considers a second confirmation necessary, its checked
      // execution result is returned directly.
      return _mapExecutionResult(firstAttempt, command);
    }

    // A real execution token is created by CommandExecutionService when an
    // execute() attempt returns confirmationRequired.
    if (confirmationId.trim().isEmpty) {
      return _failure(command, 'The confirmation token is missing.', code: 'EMPTY_CONFIRMATION_ID');
    }

    final confirmed = await _executionService.confirmExecution(confirmationId);
    return _mapExecutionResult(confirmed, command);
  }

  @override
  Future<CommandResult> reject({
    required VoiceCommand command,
    required String confirmationId,
  }) async {
    if (_isDisposed) {
      return _failure(command, 'Kutty is unavailable.', code: 'PROCESSOR_DISPOSED');
    }

    final prepared = _preparedConfirmations.remove(confirmationId);
    if (prepared != null) {
      if (!_matchesPreparedCommand(prepared, command)) {
        return _failure(
          command,
          'The pending confirmation does not match this command.',
          code: 'CONFIRMATION_COMMAND_MISMATCH',
          failureType: CommandFailureType.securityBlocked,
        );
      }
      return CommandResult.cancelled(
        response: 'Okay. I cancelled that action.',
        actionId: command.actionId,
        originalInput: command.originalText,
      );
    }

    final rejected = _executionService.rejectExecution(confirmationId);
    return _mapExecutionResult(rejected, command);
  }

  Future<intent.RecognizedIntent> _recognize(
      String text,
      CommandInputSource source,
      ) {
    // Use the rich recognition API. The engine-facing `recognize()` adapter
    // returns a different result model and is not the provider's intent model.
    return _intentRecognizer.recognizeIntent(
      text: text,
      source: _mapInputSource(source),
    );
  }

  intent.IntentInputSource _mapInputSource(CommandInputSource source) {
    switch (source) {
      case CommandInputSource.text:
        return intent.IntentInputSource.text;
      case CommandInputSource.voice:
      case CommandInputSource.wakeWord:
        return intent.IntentInputSource.voice;
      case CommandInputSource.quickAction:
        return intent.IntentInputSource.quickAction;
      case CommandInputSource.routine:
        return intent.IntentInputSource.routine;
      case CommandInputSource.system:
        return intent.IntentInputSource.system;
    }
  }

  CommandResult _mapRecognitionResult(
      intent.RecognizedIntent recognized,
      VoiceCommand command,
      ) {
    switch (recognized.status) {
      case intent.IntentRecognitionStatus.needsClarification:
        final missing = recognized.missingArguments.isNotEmpty
            ? recognized.missingArguments
            : (recognized.alternativeActionIds.isNotEmpty
            ? recognized.alternativeActionIds
            : const ['clarification']);
        return CommandResult.needsInput(
          input: command.originalText,
          missingArguments: missing,
          actionId: recognized.actionId,
          conversationId: command.conversationId,
          response: recognized.message,
        );

      case intent.IntentRecognitionStatus.notRecognized:
        return CommandResult.notRecognized(
          input: command.originalText,
          response: recognized.message,
          inputSource: command.inputSource,
        );

      case intent.IntentRecognitionStatus.actionUnavailable:
        return CommandResult.unsupported(
          input: command.originalText,
          response: recognized.message,
          inputSource: command.inputSource,
        );

      case intent.IntentRecognitionStatus.notAuthenticated:
        return CommandResult.blocked(
          response: recognized.message,
          failureType: CommandFailureType.securityBlocked,
          actionId: recognized.actionId,
          errorCode: 'NOT_AUTHENTICATED',
          originalInput: command.originalText,
        );

      case intent.IntentRecognitionStatus.invalidInput:
        return _failure(
          command,
          recognized.message,
          code: 'INVALID_COMMAND_INPUT',
          failureType: CommandFailureType.invalidInput,
        );

      case intent.IntentRecognitionStatus.error:
        return _failure(
          command,
          recognized.message,
          code: 'INTENT_RECOGNITION_ERROR',
          failureType: CommandFailureType.recognitionFailed,
          canRetry: true,
        );

      case intent.IntentRecognitionStatus.recognized:
        final actionId = recognized.actionId?.trim();
        if (actionId == null || actionId.isEmpty) {
          return _failure(
            command,
            'The recognizer did not return a registered action.',
            code: 'RECOGNIZED_ACTION_ID_MISSING',
            failureType: CommandFailureType.actionNotRegistered,
          );
        }

        if (recognized.missingArguments.isNotEmpty) {
          return CommandResult.needsInput(
            input: command.originalText,
            missingArguments: recognized.missingArguments,
            actionId: actionId,
            conversationId: command.conversationId,
            response: 'Please provide: ${recognized.missingArguments.join(', ')}.',
          );
        }

        if (recognized.requiresConfirmation) {
          final confirmationId = _createPreparedConfirmation(
            command,
            actionId: actionId,
            arguments: recognized.arguments,
          );
          return CommandResult.needsConfirmation(
            input: command.originalText,
            actionId: actionId,
            confirmationId: confirmationId,
            response: 'This action needs your confirmation before Kutty continues.',
            arguments: recognized.arguments,
            conversationId: command.conversationId,
          );
        }

        return CommandResult.ready(
          input: command.originalText,
          actionId: actionId,
          arguments: Map<String, dynamic>.unmodifiable(recognized.arguments),
          handlerId: recognized.handlerId,
          commandId: recognized.customCommandId,
          conversationId: command.conversationId,
        );
    }
  }

  CommandResult _mapExecutionResult(
      CommandExecutionResult result,
      VoiceCommand command,
      ) {
    final actionId = result.actionId ?? command.actionId;
    switch (result.status) {
      case CommandExecutionStatus.success:
        return CommandResult.success(
          actionId: actionId ?? '',
          response: result.message,
          originalInput: command.originalText,
          executionData: result.data ?? const <String, dynamic>{},
          conversationId: command.conversationId,
          commandId: command.metadata['customCommandId'] is int
              ? command.metadata['customCommandId'] as int
              : null,
        );

      case CommandExecutionStatus.confirmationRequired:
        final executionId = result.executionId;
        if (executionId == null || executionId.trim().isEmpty) {
          return _failure(
            command,
            'The execution service did not provide a confirmation token.',
            code: 'MISSING_EXECUTION_ID',
            failureType: CommandFailureType.securityBlocked,
          );
        }
        return CommandResult.needsConfirmation(
          input: command.originalText,
          actionId: actionId ?? '',
          confirmationId: executionId,
          response: result.message,
          arguments: command.arguments,
          conversationId: command.conversationId,
        );

      case CommandExecutionStatus.permissionRequired:
        return CommandResult(
          status: CommandResultStatus.needsPermission,
          failureType: CommandFailureType.permissionDenied,
          originalInput: command.originalText,
          actionId: actionId,
          responseMessage: result.message,
          requiresPermission: true,
          conversationId: command.conversationId,
          createdAt: DateTime.now(),
        );

      case CommandExecutionStatus.specialAccessRequired:
        return CommandResult(
          status: CommandResultStatus.needsPermission,
          failureType: CommandFailureType.specialAccessRequired,
          originalInput: command.originalText,
          actionId: actionId,
          responseMessage: result.message,
          requiresSpecialAccess: true,
          conversationId: command.conversationId,
          createdAt: DateTime.now(),
        );

      case CommandExecutionStatus.appApprovalRequired:
        final packageName = _targetPackage(command);
        if (packageName == null) {
          return CommandResult.blocked(
            response: result.message,
            failureType: CommandFailureType.appNotApproved,
            actionId: actionId,
            errorCode: result.errorCode ?? 'APP_APPROVAL_REQUIRED_PACKAGE_UNKNOWN',
            originalInput: command.originalText,
          );
        }
        return CommandResult.needsAppApproval(
          input: command.originalText,
          packageName: packageName,
          response: result.message,
          actionId: actionId,
          conversationId: command.conversationId,
        );

      case CommandExecutionStatus.notAuthenticated:
        return CommandResult.blocked(
          response: result.message,
          failureType: CommandFailureType.securityBlocked,
          actionId: actionId,
          errorCode: result.errorCode ?? 'NOT_AUTHENTICATED',
          originalInput: command.originalText,
        );

      case CommandExecutionStatus.actionNotFound:
        return CommandResult.unsupported(
          input: command.originalText,
          response: result.message,
          inputSource: command.inputSource,
        );

      case CommandExecutionStatus.actionDisabled:
      case CommandExecutionStatus.actionUnsupported:
      case CommandExecutionStatus.handlerNotRegistered:
        return CommandResult.unsupported(
          input: command.originalText,
          response: result.message,
          inputSource: command.inputSource,
        );

      case CommandExecutionStatus.invalidInput:
        return _failure(
          command,
          result.message,
          code: result.errorCode ?? 'INVALID_EXECUTION_INPUT',
          failureType: CommandFailureType.invalidArguments,
        );

      case CommandExecutionStatus.deviceLocked:
        return CommandResult.blocked(
          response: result.message,
          failureType: CommandFailureType.securityBlocked,
          actionId: actionId,
          errorCode: result.errorCode ?? 'DEVICE_LOCKED',
          originalInput: command.originalText,
        );

      case CommandExecutionStatus.timeout:
        return CommandResult.timeout(
          response: result.message,
          actionId: actionId,
          originalInput: command.originalText,
        );

      case CommandExecutionStatus.cancelled:
      case CommandExecutionStatus.confirmationRejected:
        return CommandResult.cancelled(
          response: result.message,
          actionId: actionId,
          originalInput: command.originalText,
        );

      case CommandExecutionStatus.failed:
        return _failure(
          command,
          result.message,
          code: result.errorCode ?? 'COMMAND_EXECUTION_FAILED',
          failureType: CommandFailureType.executionFailed,
          canRetry: true,
        );
    }
  }

  String? _targetPackage(VoiceCommand command) {
    final direct = command.targetPackageName?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    for (final key in const ['packageName', 'package_name', 'targetPackage', 'appPackage']) {
      final value = command.arguments[key] ?? command.entities[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  String _createPreparedConfirmation(
      VoiceCommand command, {
        String? actionId,
        Map<String, dynamic>? arguments,
      }) {
    _removeExpiredConfirmations();
    final token = _newToken();
    final resolvedActionId = actionId ?? command.actionId ?? '';
    final resolvedArguments = Map<String, dynamic>.unmodifiable(
      arguments ?? command.arguments,
    );
    _preparedConfirmations[token] = _PreparedConfirmation(
      commandId: command.id,
      actionId: resolvedActionId,
      argumentsJson: jsonEncode(resolvedArguments),
      expiresAt: DateTime.now().add(confirmationLifetime),
    );
    return token;
  }

  bool _matchesPreparedCommand(
      _PreparedConfirmation prepared,
      VoiceCommand command,
      ) {
    if (prepared.commandId != command.id) return false;
    if (prepared.actionId != (command.actionId ?? '')) return false;
    try {
      return prepared.argumentsJson == jsonEncode(command.arguments);
    } catch (_) {
      return false;
    }
  }

  String _newToken() {
    const alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List<String>.generate(
      48,
          (_) => alphabet[_secureRandom.nextInt(alphabet.length)],
      growable: false,
    ).join();
  }

  void _removeExpiredConfirmations() {
    final now = DateTime.now();
    _preparedConfirmations.removeWhere((_, value) => value.expiresAt.isBefore(now));
  }

  CommandResult _failure(
      VoiceCommand command,
      String message, {
        String? code,
        CommandFailureType failureType = CommandFailureType.executionFailed,
        bool canRetry = false,
      }) {
    return CommandResult.failure(
      response: message,
      originalInput: command.originalText,
      actionId: command.actionId,
      conversationId: command.conversationId,
      errorCode: code,
      errorMessage: message,
      failureType: failureType,
      canRetry: canRetry,
    );
  }

  /// Call when the owning dependency container is disposed.
  void dispose() {
    _isDisposed = true;
    _preparedConfirmations.clear();
  }
}

class _PreparedConfirmation {
  const _PreparedConfirmation({
    required this.commandId,
    required this.actionId,
    required this.argumentsJson,
    required this.expiresAt,
  });

  final String commandId;
  final String actionId;
  final String argumentsJson;
  final DateTime expiresAt;
}
