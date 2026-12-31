import 'dart:convert';
import 'dart:math' as math;

import '../../../data/database/app_database.dart';
import '../../../data/repositories/commands_repository.dart';
import 'command_engine.dart' as engine;
import '../models/command_result.dart' show CommandInputSource;

String _clarificationMessage(List<String> missing) {
  if (missing.isEmpty) return 'Could you clarify what you want me to do?';
  final readable = missing
      .map((value) => value
      .replaceAll(RegExp(r'([a-z])([A-Z])'), r'$1 $2')
      .replaceAll('_', ' ')
      .trim())
      .where((value) => value.isNotEmpty)
      .toList(growable: false);
  if (readable.isEmpty) {
    return 'Could you provide the missing details for that command?';
  }
  return 'I can do that. Please provide: ${readable.join(', ')}.';
}

// ============================================================================
// INTENT RECOGNITION ENUMS
// ============================================================================

enum IntentRecognitionStatus {
  recognized,
  needsClarification,
  notRecognized,
  notAuthenticated,
  actionUnavailable,
  invalidInput,
  error,
}

enum IntentInputSource {
  voice,
  text,
  quickAction,
  routine,
  system,
}

enum IntentMatchType {
  exactCustomCommand,
  exactActionName,
  exactExamplePhrase,
  normalizedPhrase,
  fuzzyPhrase,
  keywordMatch,
  none,
}

// ============================================================================
// RECOGNIZED INTENT
// ============================================================================

class RecognizedIntent {
  const RecognizedIntent({
    required this.status,
    required this.originalText,
    required this.normalizedText,
    required this.message,
    this.actionId,
    this.actionName,
    this.handlerId,
    this.arguments = const {},
    this.confidence = 0,
    this.matchType = IntentMatchType.none,
    this.customCommandId,
    this.requiresConfirmation = false,
    this.alternativeActionIds = const [],
    this.missingArguments = const [],
  });

  final IntentRecognitionStatus status;

  final String originalText;
  final String normalizedText;
  final String message;

  /// Stable action ID from command_actions.
  final String? actionId;

  /// Display name of the matched action.
  final String? actionName;

  /// Internal trusted handler ID.
  final String? handlerId;

  /// Structured arguments to pass to command execution.
  final Map<String, dynamic> arguments;

  /// Match confidence from 0.0 to 1.0.
  final double confidence;

  final IntentMatchType matchType;

  /// Present when the match came from a user's custom command.
  final int? customCommandId;

  final bool requiresConfirmation;

  /// Other possible registered actions when the request is ambiguous.
  final List<String> alternativeActionIds;

  /// Required action arguments that still need to be supplied by the user.
  final List<String> missingArguments;

  bool get isRecognized =>
      status == IntentRecognitionStatus.recognized;

  bool get needsClarification =>
      status == IntentRecognitionStatus.needsClarification;

  bool get isFailure => !isRecognized;

  factory RecognizedIntent.notRecognized({
    required String originalText,
    required String normalizedText,
    String message = 'I could not understand that command.',
  }) {
    return RecognizedIntent(
      status: IntentRecognitionStatus.notRecognized,
      originalText: originalText,
      normalizedText: normalizedText,
      message: message,
    );
  }

  factory RecognizedIntent.failure({
    required IntentRecognitionStatus status,
    required String originalText,
    required String normalizedText,
    required String message,
  }) {
    return RecognizedIntent(
      status: status,
      originalText: originalText,
      normalizedText: normalizedText,
      message: message,
    );
  }

  factory RecognizedIntent.recognized({
    required String originalText,
    required String normalizedText,
    required String actionId,
    required String actionName,
    required String handlerId,
    required Map<String, dynamic> arguments,
    required double confidence,
    required IntentMatchType matchType,
    int? customCommandId,
    bool requiresConfirmation = false,
  }) {
    return RecognizedIntent(
      status: IntentRecognitionStatus.recognized,
      originalText: originalText,
      normalizedText: normalizedText,
      message: 'Command recognized successfully.',
      actionId: actionId,
      actionName: actionName,
      handlerId: handlerId,
      arguments: Map.unmodifiable(arguments),
      confidence: confidence.clamp(0.0, 1.0).toDouble(),
      matchType: matchType,
      customCommandId: customCommandId,
      requiresConfirmation: requiresConfirmation,
    );
  }

  factory RecognizedIntent.ambiguous({
    required String originalText,
    required String normalizedText,
    required String message,
    required List<String> alternatives,
  }) {
    return RecognizedIntent(
      status: IntentRecognitionStatus.needsClarification,
      originalText: originalText,
      normalizedText: normalizedText,
      message: message,
      alternativeActionIds: List.unmodifiable(alternatives),
    );
  }

  factory RecognizedIntent.missingInformation({
    required String originalText,
    required String normalizedText,
    required String actionId,
    required String actionName,
    required String handlerId,
    required Map<String, dynamic> arguments,
    required List<String> missingArguments,
    required double confidence,
    required IntentMatchType matchType,
    int? customCommandId,
    bool requiresConfirmation = false,
  }) {
    final missing = List<String>.unmodifiable(missingArguments);
    return RecognizedIntent(
      status: IntentRecognitionStatus.needsClarification,
      originalText: originalText,
      normalizedText: normalizedText,
      message: _clarificationMessage(missing),
      actionId: actionId,
      actionName: actionName,
      handlerId: handlerId,
      arguments: Map.unmodifiable(arguments),
      confidence: confidence.clamp(0.0, 1.0).toDouble(),
      matchType: matchType,
      customCommandId: customCommandId,
      requiresConfirmation: requiresConfirmation,
      missingArguments: missing,
    );
  }
}

// ============================================================================
// INTENT CANDIDATE
// ============================================================================

class _IntentCandidate {
  const _IntentCandidate({
    required this.action,
    required this.score,
    required this.matchType,
    this.arguments = const {},
  });

  final CommandAction action;
  final double score;
  final IntentMatchType matchType;
  final Map<String, dynamic> arguments;
}

class IntentRecognitionService implements engine.CommandIntentRecognizer {
  IntentRecognitionService({
    required this._commandsRepository,
    this.minimumConfidence = 0.58,
    this.minimumFuzzyConfidence = 0.72,
    this.ambiguityDifference = 0.08,
    this.maximumCandidates = 5,
  })  : assert(minimumConfidence >= 0 && minimumConfidence <= 1),
        assert(minimumFuzzyConfidence >= 0 && minimumFuzzyConfidence <= 1),
        assert(ambiguityDifference >= 0 && ambiguityDifference <= 1),
        assert(maximumCandidates > 0);

  final CommandsRepository _commandsRepository;

  /// Minimum score required for a possible match.
  final double minimumConfidence;

  /// Higher threshold for typo-tolerant matching.
  final double minimumFuzzyConfidence;

  /// If the top two results are this close, ask the user to clarify.
  final double ambiguityDifference;

  final int maximumCandidates;

  // ==========================================================================
  // NORMALIZATION CONFIGURATION
  // ==========================================================================

  static const Set<String> _fillerWords = {
    'please',
    'hey',
    'hi',
    'hello',
    'kutty',
    'assistant',
    'can',
    'could',
    'would',
    'will',
    'kindly',
    'just',
  };

  static const Map<String, String> _wordAliases = {
    'whats': 'what is',
    'wanna': 'want to',
    'gonna': 'going to',
    'msgs': 'messages',
    'msg': 'message',
    'apps': 'app',
    'alarms': 'alarm',
    'notes': 'note',
    'contacts': 'contact',
    'bluetooth': 'bluetooth',
    'bt': 'bluetooth',
    'wi-fi': 'wifi',
    'wifi': 'wifi',
    'alaram': 'alarm',
    'alrm': 'alarm',
    'reminder': 'reminder',
    'reminders': 'reminder',
    'calender': 'calendar',
    'cal': 'calendar',
    'dial': 'call',
    'ring': 'call',
    'texts': 'message',
    'texting': 'message',
    'memo': 'note',
    'memos': 'note',
  };

  // ==========================================================================
  // COMMAND ENGINE SOURCE ADAPTER
  // ==========================================================================

  IntentInputSource _toIntentInputSource(CommandInputSource source) {
    switch (source) {
      case CommandInputSource.text:
        return IntentInputSource.text;
      case CommandInputSource.voice:
      case CommandInputSource.wakeWord:
        return IntentInputSource.voice;
      case CommandInputSource.quickAction:
        return IntentInputSource.quickAction;
      case CommandInputSource.routine:
        return IntentInputSource.routine;
      case CommandInputSource.system:
        return IntentInputSource.system;
    }
  }

  // ==========================================================================
  // MAIN RECOGNITION
  // ==========================================================================

  /// Adapter entry point used by the canonical CommandEngine.
  ///
  /// Recognition remains side-effect free: this method only translates the
  /// recognised intent into the engine contract. It never executes an action.
  @override
  Future<engine.IntentRecognitionResult> recognize({
    required String input,
    required String normalizedInput,
    required CommandInputSource source,
  }) async {
    // The recognizer owns normalization (aliases, filler words and Unicode
    // handling). The engine's normalizedInput is intentionally not used as it
    // applies a simpler normalization policy.
    final recognized = await recognizeIntent(
      text: input,
      source: _toIntentInputSource(source),
    );

    switch (recognized.status) {
      case IntentRecognitionStatus.recognized:
        final actionId = recognized.actionId;
        if (actionId == null || actionId.trim().isEmpty) {
          return engine.IntentRecognitionResult.failure(
            message: 'The recognized command did not contain a valid action.',
          );
        }
        return engine.IntentRecognitionResult.recognized(
          intent: engine.RecognizedCommandIntent(
            actionId: actionId,
            arguments: Map<String, dynamic>.unmodifiable(
              recognized.arguments,
            ),
            description: recognized.actionName ?? actionId,
          ),
          confidence: recognized.confidence,
        );

      case IntentRecognitionStatus.needsClarification:
        final missing = recognized.missingArguments.isNotEmpty
            ? recognized.missingArguments
            : const <String>['command choice'];
        return engine.IntentRecognitionResult.needsUserInput(
          missingFields: missing,
          message: recognized.message,
        );

      case IntentRecognitionStatus.notRecognized:
        return engine.IntentRecognitionResult.unknown(
          message: recognized.message,
        );

      case IntentRecognitionStatus.invalidInput:
      case IntentRecognitionStatus.notAuthenticated:
      case IntentRecognitionStatus.actionUnavailable:
      case IntentRecognitionStatus.error:
        return engine.IntentRecognitionResult.failure(
          message: recognized.message,
        );
    }
  }

  /// Original recognition API retained for existing callers that need the
  /// richer RecognizedIntent model directly.
  Future<RecognizedIntent> recognizeIntent({
    required String text,
    IntentInputSource source = IntentInputSource.text,
  }) async {
    final originalText = text.trim();

    if (minimumConfidence < 0 || minimumConfidence > 1 ||
        minimumFuzzyConfidence < 0 || minimumFuzzyConfidence > 1 ||
        ambiguityDifference < 0 || ambiguityDifference > 1 ||
        maximumCandidates <= 0) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.error,
        originalText: originalText,
        normalizedText: '',
        message: 'Intent recognition configuration is invalid.',
      );
    }

    if (originalText.isEmpty) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.invalidInput,
        originalText: originalText,
        normalizedText: '',
        message: 'Please say or type a command.',
      );
    }

    if (originalText.length > 1000) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.invalidInput,
        originalText: originalText,
        normalizedText: '',
        message: 'The command is too long.',
      );
    }

    final normalizedText = normalize(originalText);

    if (normalizedText.isEmpty) {
      return RecognizedIntent.notRecognized(
        originalText: originalText,
        normalizedText: normalizedText,
        message: 'Please provide a meaningful command.',
      );
    }

    try {
      // ----------------------------------------------------------------------
      // 1. Match a user's exact custom command first.
      // ----------------------------------------------------------------------

      final customMatch =
      await _commandsRepository.findMatchingCommand(
        normalizedText,
      );

      if (customMatch != null) {
        return _buildCustomIntent(
          originalText: originalText,
          normalizedText: normalizedText,
          resolved: customMatch,
        );
      }

      // ----------------------------------------------------------------------
      // 2. Load only trusted registered actions.
      // ----------------------------------------------------------------------

      final actions =
      await _commandsRepository.getAvailableActions();

      if (actions.isEmpty) {
        return RecognizedIntent.failure(
          status: IntentRecognitionStatus.actionUnavailable,
          originalText: originalText,
          normalizedText: normalizedText,
          message: 'No supported actions are currently available.',
        );
      }

      // ----------------------------------------------------------------------
      // 3. Generate possible matches.
      // ----------------------------------------------------------------------

      final candidates = <_IntentCandidate>[];

      for (final action in actions) {
        final candidate = _scoreAction(
          action: action,
          phrase: normalizedText,
        );

        if (candidate != null &&
            candidate.score >= minimumConfidence) {
          candidates.add(candidate);
        }
      }

      if (candidates.isEmpty) {
        return RecognizedIntent.notRecognized(
          originalText: originalText,
          normalizedText: normalizedText,
          message:
          'I could not find a matching action. Please try saying it differently.',
        );
      }

      // ----------------------------------------------------------------------
      // 4. Sort by confidence.
      // ----------------------------------------------------------------------

      candidates.sort(
            (a, b) => b.score.compareTo(a.score),
      );

      // Keep only the strongest candidate for each registered action ID.
      final seenActionIds = <String>{};
      final rankedCandidates = candidates.where((candidate) {
        return seenActionIds.add(candidate.action.actionId);
      }).toList(growable: false);

      final best = rankedCandidates.first;

      // ----------------------------------------------------------------------
      // 5. Detect ambiguity.
      // ----------------------------------------------------------------------

      if (rankedCandidates.length > 1) {
        final second = rankedCandidates[1];

        final difference = best.score - second.score;

        if (difference <= ambiguityDifference &&
            best.action.actionId != second.action.actionId) {
          return RecognizedIntent.ambiguous(
            originalText: originalText,
            normalizedText: normalizedText,
            message:
            'I found more than one possible action. Could you clarify what you want?',
            alternatives: rankedCandidates
                .take(maximumCandidates)
                .map((candidate) => candidate.action.actionId)
                .toSet()
                .toList(),
          );
        }
      }

      // ----------------------------------------------------------------------
      // 6. Return the selected action.
      // ----------------------------------------------------------------------

      final missingArguments = _findMissingRequiredArguments(
        action: best.action,
        arguments: best.arguments,
      );
      final requiresConfirmation =
          best.action.requiresConfirmation ||
              best.action.modifiesDataOrDevice ||
              best.action.isDestructive ||
              _isHighRisk(best.action.riskLevel);

      if (missingArguments.isNotEmpty) {
        return RecognizedIntent.missingInformation(
          originalText: originalText,
          normalizedText: normalizedText,
          actionId: best.action.actionId,
          actionName: best.action.actionName,
          handlerId: best.action.handlerId,
          arguments: best.arguments,
          missingArguments: missingArguments,
          confidence: best.score,
          matchType: best.matchType,
          requiresConfirmation: requiresConfirmation,
        );
      }

      return RecognizedIntent.recognized(
        originalText: originalText,
        normalizedText: normalizedText,
        actionId: best.action.actionId,
        actionName: best.action.actionName,
        handlerId: best.action.handlerId,
        arguments: best.arguments,
        confidence: best.score,
        matchType: best.matchType,
        requiresConfirmation: requiresConfirmation,
      );
    } catch (_) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.error,
        originalText: originalText,
        normalizedText: normalizedText,
        message:
        'Something went wrong while understanding your command.',
      );
    }
  }

  // ==========================================================================
  // CUSTOM COMMAND MATCH
  // ==========================================================================

  RecognizedIntent _buildCustomIntent({
    required String originalText,
    required String normalizedText,
    required ResolvedCustomCommand resolved,
  }) {
    final command = resolved.command;
    final action = resolved.action;

    if (!action.isRegistered || !action.isEnabled || !action.isSupported) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.actionUnavailable,
        originalText: originalText,
        normalizedText: normalizedText,
        message: 'This saved command is no longer available.',
      );
    }

    Map<String, dynamic> arguments;

    try {
      final decoded = jsonDecode(command.argumentsJson);

      if (decoded is! Map) {
        return RecognizedIntent.failure(
          status: IntentRecognitionStatus.invalidInput,
          originalText: originalText,
          normalizedText: normalizedText,
          message:
          'The saved custom command has invalid arguments.',
        );
      }

      arguments = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return RecognizedIntent.failure(
        status: IntentRecognitionStatus.invalidInput,
        originalText: originalText,
        normalizedText: normalizedText,
        message:
        'The saved custom command contains invalid JSON.',
      );
    }

    final missingArguments = _findMissingRequiredArguments(
      action: action,
      arguments: arguments,
    );
    final requiresConfirmation =
        command.requiresConfirmation ||
            action.requiresConfirmation ||
            action.modifiesDataOrDevice ||
            action.isDestructive ||
            _isHighRisk(action.riskLevel);

    if (missingArguments.isNotEmpty) {
      return RecognizedIntent.missingInformation(
        originalText: originalText,
        normalizedText: normalizedText,
        actionId: action.actionId,
        actionName: action.actionName,
        handlerId: action.handlerId,
        arguments: arguments,
        missingArguments: missingArguments,
        confidence: 1.0,
        matchType: IntentMatchType.exactCustomCommand,
        customCommandId: command.id,
        requiresConfirmation: requiresConfirmation,
      );
    }

    return RecognizedIntent.recognized(
      originalText: originalText,
      normalizedText: normalizedText,
      actionId: action.actionId,
      actionName: action.actionName,
      handlerId: action.handlerId,
      arguments: arguments,
      confidence: 1.0,
      matchType: IntentMatchType.exactCustomCommand,
      customCommandId: command.id,
      requiresConfirmation: requiresConfirmation,
    );
  }

  // ==========================================================================
  // BUILT-IN ACTION SCORING
  // ==========================================================================

  _IntentCandidate? _scoreAction({
    required CommandAction action,
    required String phrase,
  }) {
    final actionName = normalize(action.actionName);

    final examplePhrase = normalize(
      action.examplePhrase ?? '',
    );

    final description = normalize(
      action.description ?? '',
    );

    // Exact action name.
    if (actionName.isNotEmpty && phrase == actionName) {
      return _IntentCandidate(
        action: action,
        score: 1.0,
        matchType: IntentMatchType.exactActionName,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    // Exact example phrase.
    if (examplePhrase.isNotEmpty && phrase == examplePhrase) {
      return _IntentCandidate(
        action: action,
        score: 0.99,
        matchType: IntentMatchType.exactExamplePhrase,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    // Normalized containment.
    if (examplePhrase.isNotEmpty &&
        _containsPhrase(phrase, examplePhrase)) {
      return _IntentCandidate(
        action: action,
        score: 0.94,
        matchType: IntentMatchType.normalizedPhrase,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    if (actionName.isNotEmpty &&
        _containsPhrase(phrase, actionName)) {
      return _IntentCandidate(
        action: action,
        score: 0.91,
        matchType: IntentMatchType.normalizedPhrase,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    // Fuzzy phrase matching.
    final phrases = <String>[
      if (actionName.isNotEmpty) actionName,
      if (examplePhrase.isNotEmpty) examplePhrase,
    ];

    var fuzzyScore = 0.0;

    for (final candidatePhrase in phrases) {
      final score = _similarity(phrase, candidatePhrase);

      if (score > fuzzyScore) {
        fuzzyScore = score;
      }
    }

    final adjustedFuzzyScore = fuzzyScore * 0.92;
    if (adjustedFuzzyScore >= minimumFuzzyConfidence) {
      return _IntentCandidate(
        action: action,
        score: adjustedFuzzyScore,
        matchType: IntentMatchType.fuzzyPhrase,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    // Keyword matching.
    final keywordScore = _keywordSimilarity(
      phrase,
      [
        actionName,
        examplePhrase,
        description,
      ],
    );

    if (keywordScore >= minimumConfidence) {
      return _IntentCandidate(
        action: action,
        score: keywordScore * 0.85,
        matchType: IntentMatchType.keywordMatch,
        arguments: _extractArgumentsForAction(action, phrase),
      );
    }

    return null;
  }

  // ==========================================================================
  // ACTION-AWARE ARGUMENT EXTRACTION
  // ==========================================================================

  /// Extracts only explicit values that are declared by this action's schema.
  ///
  /// This prevents a value such as "volume 50" from being attached to an
  /// unrelated action merely because it appeared in the same utterance.
  /// Entity values such as contact names, phone numbers, message recipients,
  /// app package names and dates are deliberately not guessed here.
  Map<String, dynamic> _extractArgumentsForAction(
      CommandAction action,
      String input,
      ) {
    final extracted = extractBasicArguments(input);
    final schemaJson = action.argumentSchemaJson;

    if (schemaJson == null || schemaJson.trim().isEmpty) {
      return action.allowsOptionalArguments
          ? extracted
          : const <String, dynamic>{};
    }

    try {
      final decoded = jsonDecode(schemaJson);
      if (decoded is! Map) return const <String, dynamic>{};

      final properties = decoded['properties'];
      if (properties is! Map) return const <String, dynamic>{};

      final allowedNames = properties.keys.whereType<String>().toSet();
      return Map<String, dynamic>.unmodifiable(
        Map.fromEntries(
          extracted.entries.where((entry) => allowedNames.contains(entry.key)),
        ),
      );
    } catch (_) {
      // A malformed schema must not be used to infer accepted arguments.
      return const <String, dynamic>{};
    }
  }

  // ==========================================================================
  // TEXT NORMALIZATION
  // ==========================================================================

  String normalize(String input) {
    var value = input.toLowerCase().trim();

    // Remove punctuation but retain numbers and letters.
    value = value.replaceAll(
      RegExp(r'[^\p{L}\p{N}\s]', unicode: true),
      ' ',
    );

    value = value.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Apply common aliases.
    final words = value.split(' ');

    final expanded = <String>[];

    for (final word in words) {
      final alias = _wordAliases[word];

      if (alias != null) {
        expanded.addAll(alias.split(' '));
      } else {
        expanded.add(word);
      }
    }

    value = expanded.join(' ');

    // Remove filler words only when they are not meaningful
    // to the command's intent.
    final meaningfulWords = value
        .split(' ')
        .where((word) => !_fillerWords.contains(word))
        .toList();

    return meaningfulWords.join(' ').trim();
  }

  // ==========================================================================
  // PHRASE MATCHING
  // ==========================================================================

  bool _containsPhrase(
      String text,
      String candidate,
      ) {
    if (text == candidate) return true;

    return ' $text '.contains(' $candidate ');
  }

  // ==========================================================================
  // FUZZY SIMILARITY
  // ==========================================================================

  double _similarity(
      String first,
      String second,
      ) {
    if (first == second) return 1.0;

    if (first.isEmpty || second.isEmpty) {
      return 0.0;
    }

    final distance = _levenshteinDistance(
      first,
      second,
    );

    final maximumLength = math.max(
      first.length,
      second.length,
    );

    if (maximumLength == 0) return 1.0;

    return 1 - (distance / maximumLength);
  }

  int _levenshteinDistance(
      String first,
      String second,
      ) {
    final a = first.runes.toList();
    final b = second.runes.toList();

    final rows = a.length + 1;
    final columns = b.length + 1;

    var previous = List<int>.generate(
      columns,
          (index) => index,
    );

    for (var i = 1; i < rows; i++) {
      final current = List<int>.filled(columns, 0);

      current[0] = i;

      for (var j = 1; j < columns; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;

        current[j] = math.min(
          math.min(
            current[j - 1] + 1,
            previous[j] + 1,
          ),
          previous[j - 1] + cost,
        );
      }

      previous = current;
    }

    return previous[columns - 1];
  }

  // ==========================================================================
  // KEYWORD MATCHING
  // ==========================================================================

  double _keywordSimilarity(
      String input,
      List<String> candidates,
      ) {
    final inputWords = input
        .split(' ')
        .where((word) => word.length > 1)
        .toSet();

    if (inputWords.isEmpty) return 0;

    var bestScore = 0.0;

    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;

      final candidateWords = candidate
          .split(' ')
          .where((word) => word.length > 1)
          .toSet();

      if (candidateWords.isEmpty) continue;

      final intersection = inputWords.intersection(
        candidateWords,
      );

      final union = inputWords.union(candidateWords);

      final jaccard = intersection.length / union.length;
      final inputCoverage = intersection.length / inputWords.length;
      final candidateCoverage = intersection.length / candidateWords.length;

      // Jaccard handles overall overlap; coverage helps short commands such
      // as "open bluetooth" match a longer registered example phrase.
      final score = (jaccard * 0.55) +
          (inputCoverage * 0.30) +
          (candidateCoverage * 0.15);

      if (score > bestScore) {
        bestScore = score;
      }
    }

    return bestScore;
  }

  // ==========================================================================
  // BASIC ARGUMENT EXTRACTION
  // ==========================================================================

  /// Extracts only simple, explicitly recognized values.
  ///
  /// This does not guess contact names, phone numbers, package names,
  /// dates, or other sensitive values. Those require a dedicated
  /// entity resolver or a follow-up question.
  Map<String, dynamic> extractBasicArguments(
      String input,
      ) {
    final text = normalize(input);

    final arguments = <String, dynamic>{};

    // Numeric volume percentage.
    final volumeMatch = RegExp(
      r'\b(?:volume|sound)\s+(?:to\s+)?(\d{1,3})\s*(?:percent|%)?\b',
    ).firstMatch(text);

    if (volumeMatch != null) {
      final volume = int.tryParse(volumeMatch.group(1)!);

      if (volume != null && volume >= 0 && volume <= 100) {
        arguments['volume'] = volume;
      }
    }

    // Numeric brightness percentage.
    final brightnessMatch = RegExp(
      r'\bbrightness\s+(?:to\s+)?(\d{1,3})\s*(?:percent|%)?\b',
    ).firstMatch(text);

    if (brightnessMatch != null) {
      final brightness =
      int.tryParse(brightnessMatch.group(1)!);

      if (brightness != null &&
          brightness >= 0 &&
          brightness <= 100) {
        arguments['brightness'] = brightness;
      }
    }

    // Explicit duration in minutes.
    final durationMatch = RegExp(
      r'\b(?:for|after)\s+(\d{1,4})\s+minutes?\b',
    ).firstMatch(text);

    if (durationMatch != null) {
      final minutes = int.tryParse(durationMatch.group(1)!);

      if (minutes != null && minutes > 0 && minutes <= 1440) {
        arguments['durationMinutes'] = minutes;
      }
    }

    // Explicit duration in seconds.
    final secondsMatch = RegExp(
      r'\b(?:for|after)\s+(\d{1,5})\s+seconds?\b',
    ).firstMatch(text);

    if (secondsMatch != null) {
      final seconds = int.tryParse(secondsMatch.group(1)!);
      if (seconds != null && seconds > 0 && seconds <= 86400) {
        arguments['durationSeconds'] = seconds;
      }
    }

    // Explicit 24-hour clock time only. Natural-language time expressions
    // are intentionally left for a dedicated date/time resolver.
    final clockMatch = RegExp(
      r'\b(?:at\s+)?([01]?\d|2[0-3]):([0-5]\d)\b',
    ).firstMatch(text);
    if (clockMatch != null) {
      final hour = int.tryParse(clockMatch.group(1)!);
      final minute = int.tryParse(clockMatch.group(2)!);
      if (hour != null && minute != null) {
        arguments['hour'] = hour;
        arguments['minute'] = minute;
        arguments['time'] =
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      }
    }

    // Explicit 12-hour time (e.g. "at 7:30 pm").
    final twelveHourMatch = RegExp(
      r'\b(?:at\s+)?(1[0-2]|0?[1-9])(?::([0-5]\d))?\s*(am|pm)\b',
    ).firstMatch(text);
    if (twelveHourMatch != null) {
      final rawHour = int.tryParse(twelveHourMatch.group(1)!);
      final minute = int.tryParse(twelveHourMatch.group(2) ?? '0');
      final meridiem = twelveHourMatch.group(3);
      if (rawHour != null && minute != null && meridiem != null) {
        final hour = (rawHour % 12) + (meridiem == 'pm' ? 12 : 0);
        arguments['hour'] = hour;
        arguments['minute'] = minute;
        arguments['time'] =
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      }
    }

    // Explicit count, e.g. "set timer for 10 minutes" is handled above.
    // Do not infer recipients, application identities, message contents,
    // dates, contact numbers or package names from untrusted free text.

    return Map.unmodifiable(arguments);
  }

  // ==========================================================================
  // REQUIRED ARGUMENT VALIDATION
  // ==========================================================================

  /// Reads the JSON Schema's top-level `required` array. The execution layer
  /// must still perform full schema/type validation before running an action.
  List<String> _findMissingRequiredArguments({
    required CommandAction action,
    required Map<String, dynamic> arguments,
  }) {
    final schemaJson = action.argumentSchemaJson;
    if (schemaJson == null || schemaJson.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(schemaJson);
      if (decoded is! Map) return const [];
      final required = decoded['required'];
      if (required is! List) return const [];

      return required
          .whereType<String>()
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty)
          .where((name) {
        if (!arguments.containsKey(name)) return true;
        final value = arguments[name];
        return value == null ||
            (value is String && value.trim().isEmpty);
      })
          .toList(growable: false);
    } catch (_) {
      // A malformed schema must not be interpreted as permission to execute.
      // Return a sentinel missing field so the caller asks for clarification.
      return const ['valid action arguments'];
    }
  }

  bool _isHighRisk(String riskLevel) {
    final normalized = riskLevel.trim().toLowerCase();
    return normalized == 'high' || normalized == 'critical';
  }

  // ==========================================================================
  // AVAILABLE ACTIONS
  // ==========================================================================

  Future<List<CommandAction>> getAvailableActions() {
    return _commandsRepository.getAvailableActions();
  }

  // ==========================================================================
  // CUSTOM COMMAND MATCHING
  // ==========================================================================

  Future<ResolvedCustomCommand?> findCustomCommand(
      String phrase,
      ) {
    final normalized = normalize(phrase);

    if (normalized.isEmpty) {
      return Future.value(null);
    }

    return _commandsRepository.findMatchingCommand(
      normalized,
    );
  }

  // ==========================================================================
  // ACTION AVAILABILITY
  // ==========================================================================

  Future<bool> isActionAvailable(String actionId) {
    return _commandsRepository.isActionAvailable(
      actionId,
    );
  }
}
