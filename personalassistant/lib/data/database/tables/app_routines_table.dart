import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores routines created by individual local users.
///
/// Examples:
/// - Morning Routine
/// - Night Routine
/// - Study Routine
/// - Work Routine
/// - Custom automation routine
///
/// Relationship:
/// routines.id -> routine_actions.routine_id
/// routines.user_id -> users.id
///
/// Security:
/// - Every routine belongs to one local user.
/// - Routine actions must use registered action IDs.
/// - App approval, capability approval, Android permissions, special access,
///   device state and confirmation requirements must be checked again
///   immediately before each action executes.
/// - Never execute arbitrary code stored in the database.
/// - Disabled or soft-deleted routines must not be activated or executed.
@DataClassName('Routine')
class RoutinesTable extends Table {
  // ---------------------------------------------------------------------------
  // PRIMARY KEY AND OWNER
  // ---------------------------------------------------------------------------

  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// Local user who owns this routine.
  ///
  /// UsersTable.id is an integer, so this column must also be an integer.
  /// Deleting a local user cascades to their routines.
  IntColumn get userId => integer()
      .named('user_id')
      .references(UsersTable, #id, onDelete: KeyAction.cascade)();

  // ---------------------------------------------------------------------------
  // BASIC DETAILS
  // ---------------------------------------------------------------------------

  /// User-visible routine name.
  TextColumn get name =>
      text().withLength(min: 1, max: 100)();

  /// Optional routine description.
  TextColumn get description =>
      text().nullable()();

  /// Optional emoji or icon identifier, for example sunrise or book-open.
  TextColumn get iconKey =>
      text().named('icon_key').nullable()();

  /// Optional UI colour, for example #7657E8.
  TextColumn get colorHex =>
      text().named('color_hex').nullable()();

  /// Routine category.
  ///
  /// Suggested values: morning, night, study, work, personal, custom.
  TextColumn get category =>
      text().withDefault(const Constant('custom'))();

  // ---------------------------------------------------------------------------
  // VOICE ACTIVATION
  // ---------------------------------------------------------------------------

  /// Optional phrase used to start this routine by voice.
  ///
  /// This is a routine activation phrase, not the assistant wake phrase
  /// and not a custom wake-word detection model.
  TextColumn get activationPhrase =>
      text().named('activation_phrase').nullable()();

  /// Normalized activation phrase used for matching.
  ///
  /// Store a trimmed, lowercase, consistently normalized phrase.
  TextColumn get normalizedActivationPhrase =>
      text().named('normalized_activation_phrase').nullable()();

  // ---------------------------------------------------------------------------
  // USER CONTROLS
  // ---------------------------------------------------------------------------

  /// Disabled routines must never be activated or executed.
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(true))();

  /// Whether this routine is pinned to the dashboard.
  BoolColumn get isPinned =>
      boolean().named('is_pinned').withDefault(const Constant(false))();

  /// Whether this routine is marked as a favourite.
  BoolColumn get isFavourite =>
      boolean().named('is_favourite').withDefault(const Constant(false))();

  /// Whether the routine may be started by voice.
  BoolColumn get allowVoiceActivation => boolean()
      .named('allow_voice_activation')
      .withDefault(const Constant(true))();

  /// Whether the routine may be started manually from the UI.
  BoolColumn get allowManualActivation => boolean()
      .named('allow_manual_activation')
      .withDefault(const Constant(true))();

  /// Whether the routine may be started by its configured schedule.
  BoolColumn get allowScheduledActivation => boolean()
      .named('allow_scheduled_activation')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // EXECUTION CONFIGURATION
  // ---------------------------------------------------------------------------

  /// Execution mode.
  ///
  /// Suggested values: sequential, conditional.
  /// Sequential routines run enabled actions in ascending actionOrder.
  /// Conditional routines may evaluate only supported condition types.
  TextColumn get executionMode => text()
      .named('execution_mode')
      .withDefault(const Constant('sequential'))();

  /// Behavior when an action fails.
  ///
  /// Suggested values: stop, continue, continue_optional.
  TextColumn get failurePolicy => text()
      .named('failure_policy')
      .withDefault(const Constant('stop'))();

  /// Whether confirmation is required before starting the whole routine.
  ///
  /// Individual action confirmation and risk policies still apply.
  BoolColumn get requiresConfirmation => boolean()
      .named('requires_confirmation')
      .withDefault(const Constant(false))();

  /// Whether the device must be unlocked before starting the routine.
  ///
  /// Individual actions may impose stricter unlock requirements.
  BoolColumn get requiresUnlockedDevice => boolean()
      .named('requires_unlocked_device')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // SCHEDULE AND RECURRENCE
  // ---------------------------------------------------------------------------

  /// Recurrence type for scheduled activation.
  ///
  /// Suggested values: none, daily, weekly, monthly, custom.
  TextColumn get recurrenceType => text()
      .named('recurrence_type')
      .withDefault(const Constant('none'))();

  /// Valid JSON configuration for recurrence.
  ///
  /// Example: {"weekdays":[1,2,3,4,5]} where Monday = 1 and Sunday = 7.
  /// Validate this JSON and accept only recognised configuration keys.
  TextColumn get recurrenceConfigJson => text()
      .named('recurrence_config_json')
      .withDefault(const Constant('{}'))();

  /// Optional schedule start time in UTC epoch milliseconds.
  IntColumn get scheduledAt =>
      integer().named('scheduled_at').nullable()();

  /// Optional recurrence end time in UTC epoch milliseconds.
  IntColumn get recurrenceEndsAt =>
      integer().named('recurrence_ends_at').nullable()();

  /// IANA timezone identifier, for example Asia/Kolkata.
  ///
  /// Null means use the device's current timezone.
  TextColumn get timezoneId =>
      text().named('timezone_id').nullable()();

  /// Cached scheduling state only.
  ///
  /// The scheduling service must verify actual Android/platform scheduling
  /// before reporting that a routine is scheduled.
  BoolColumn get isScheduled =>
      boolean().named('is_scheduled').withDefault(const Constant(false))();

  /// Optional identifier returned by the platform scheduling service.
  TextColumn get scheduleReference =>
      text().named('schedule_reference').nullable()();

  /// Last scheduled trigger timestamp in UTC epoch milliseconds.
  IntColumn get lastScheduledAt =>
      integer().named('last_scheduled_at').nullable()();

  // ---------------------------------------------------------------------------
  // EXECUTION HISTORY SUMMARY
  // ---------------------------------------------------------------------------

  /// Last time the routine started, in UTC epoch milliseconds.
  IntColumn get lastExecutedAt =>
      integer().named('last_executed_at').nullable()();

  /// Last time the routine finished, in UTC epoch milliseconds.
  IntColumn get lastCompletedAt =>
      integer().named('last_completed_at').nullable()();

  /// Current or most recent execution status.
  ///
  /// Suggested values: idle, pending, running, waiting_confirmation,
  /// success, failed, cancelled, partially_completed.
  TextColumn get executionStatus => text()
      .named('execution_status')
      .withDefault(const Constant('idle'))();

  /// Number of times the routine has been started.
  IntColumn get executionCount =>
      integer().named('execution_count').withDefault(const Constant(0))();

  /// Last non-sensitive execution error code.
  TextColumn get lastExecutionErrorCode =>
      text().named('last_execution_error_code').nullable()();

  // ---------------------------------------------------------------------------
  // KUTTY VOICE AND NOTIFICATIONS
  // ---------------------------------------------------------------------------

  /// Whether Kutty speaks a message before routine execution.
  BoolColumn get speakBeforeExecution => boolean()
      .named('speak_before_execution')
      .withDefault(const Constant(false))();

  /// Optional message spoken before execution.
  TextColumn get startMessage =>
      text().named('start_message').nullable()();

  /// Whether Kutty speaks a message after successful execution.
  BoolColumn get speakAfterExecution => boolean()
      .named('speak_after_execution')
      .withDefault(const Constant(true))();

  /// Optional message spoken after successful execution.
  TextColumn get completionMessage =>
      text().named('completion_message').nullable()();

  /// Whether routine execution notifications are enabled.
  BoolColumn get notificationsEnabled => boolean()
      .named('notifications_enabled')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // CLASSIFICATION AND METADATA
  // ---------------------------------------------------------------------------

  /// Informational flag indicating that the routine contains sensitive
  /// actions. This is not a substitute for checking each action's policy.
  BoolColumn get containsSensitiveActions => boolean()
      .named('contains_sensitive_actions')
      .withDefault(const Constant(false))();

  /// Source through which the routine was created.
  ///
  /// Suggested values: manual, voice, template, imported.
  TextColumn get source =>
      text().withDefault(const Constant('manual'))();

  /// Optional extra settings stored as valid JSON.
  ///
  /// Interpret only recognised keys. Never store passwords, tokens,
  /// credentials or other secrets here.
  TextColumn get metadataJson =>
      text().named('metadata_json').nullable()();

  // ---------------------------------------------------------------------------
  // TIMESTAMPS AND SOFT DELETION
  // ---------------------------------------------------------------------------

  /// Creation timestamp in UTC epoch milliseconds.
  IntColumn get createdAt =>
      integer().named('created_at')();

  /// Last update timestamp in UTC epoch milliseconds.
  IntColumn get updatedAt =>
      integer().named('updated_at')();

  /// Soft-deletion timestamp in UTC epoch milliseconds.
  ///
  /// Queries that list, match or execute routines must filter deletedAt
  /// to NULL. A soft-deleted routine must never be scheduled or executed.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  // ---------------------------------------------------------------------------
  // TABLE CONFIGURATION
  // ---------------------------------------------------------------------------

  @override
  String get tableName => 'routines';

  @override
  Set<Column> get primaryKey => {id};

  /// Prevent duplicate normalized activation phrases for one user.
  ///
  /// SQLite allows multiple NULL values in a unique key, so routines without
  /// an activation phrase can coexist.
  ///
  /// Note: this regular unique key also reserves the phrase for soft-deleted
  /// rows. Reusing a phrase after soft deletion requires a partial unique
  /// index with WHERE deleted_at IS NULL, managed through a migration.
  @override
  List<Set<Column>> get uniqueKeys => [
    {userId, normalizedActivationPhrase},
  ];

  /// Indexes for user-scoped routine listing, filtering and scheduling.
  ///
  /// The unique key already indexes userId + normalizedActivationPhrase.
  @override
  List<Set<Column>> get indexes => [
    {userId, isEnabled},
    {userId, category},
    {userId, isPinned},
    {userId, executionStatus},
    {userId, scheduledAt},
    {userId, recurrenceType},
  ];
}
