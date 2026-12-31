
import 'package:drift/drift.dart';

/// Stores routines created by individual local users.
///
/// Examples:
/// - Morning Routine
/// - Night Routine
/// - Study Routine
/// - Work Routine
/// - Custom Automation Routine
///
/// Relationship:
/// routines.id -> routine_actions.routine_id
///
/// Security:
/// - Each routine belongs to one local user.
/// - Routine actions must use registered action IDs.
/// - App access and Android permissions must be checked
///   before executing individual actions.
/// - Never execute arbitrary code stored in the database.
@DataClassName('Routine')
class RoutinesTable extends Table {
  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// Owner of this routine.
  ///
  /// References the local users table.
  TextColumn get userId => text()
      .named('user_id')
      .customConstraint('NOT NULL REFERENCES users(id) ON DELETE CASCADE')();

  /// Routine name.
  ///
  /// Examples:
  /// Morning Routine, Study Routine, Night Routine.
  TextColumn get name => text()();

  /// Optional routine description.
  TextColumn get description => text().nullable()();

  /// Optional emoji or icon identifier.
  ///
  /// Example: sunrise, moon, book-open.
  TextColumn get iconKey =>
      text().named('icon_key').nullable()();

  /// Optional colour for the routine card.
  ///
  /// Example: #7657E8.
  TextColumn get colorHex =>
      text().named('color_hex').nullable()();

  /// Category of the routine.
  ///
  /// Suggested values:
  /// morning, night, study, work, personal, custom.
  TextColumn get category =>
      text().withDefault(const Constant('custom'))();

  /// Optional voice activation phrase.
  ///
  /// Example: "Start my study routine".
  ///
  /// This is an activation phrase, not a custom wake-word model.
  TextColumn get activationPhrase =>
      text().named('activation_phrase').nullable()();

  /// Normalized activation phrase used for matching.
  ///
  /// Store lowercase, trimmed text.
  TextColumn get normalizedActivationPhrase =>
      text().named('normalized_activation_phrase').nullable()();

  /// Whether the routine is enabled.
  ///
  /// Disabled routines must not be activated by voice or schedule.
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(true))();

  /// Whether the routine is pinned to the dashboard.
  BoolColumn get isPinned =>
      boolean().named('is_pinned').withDefault(const Constant(false))();

  /// Whether the routine is a favourite.
  BoolColumn get isFavourite =>
      boolean().named('is_favourite').withDefault(const Constant(false))();

  /// Routine execution mode.
  ///
  /// Suggested values:
  /// sequential, conditional.
  ///
  /// Sequential: execute enabled actions in actionOrder.
  /// Conditional: evaluate supported conditions before actions.
  TextColumn get executionMode => text()
      .named('execution_mode')
      .withDefault(const Constant('sequential'))();

  /// Policy when an action fails.
  ///
  /// Suggested values:
  /// stop, continue, continue_optional.
  TextColumn get failurePolicy => text()
      .named('failure_policy')
      .withDefault(const Constant('stop'))();

  /// Whether user confirmation is required before starting
  /// the complete routine.
  ///
  /// Individual action confirmation requirements still apply.
  BoolColumn get requiresConfirmation => boolean()
      .named('requires_confirmation')
      .withDefault(const Constant(false))();

  /// Whether the device must be unlocked before starting.
  ///
  /// Individual actions can have additional unlock requirements.
  BoolColumn get requiresUnlockedDevice => boolean()
      .named('requires_unlocked_device')
      .withDefault(const Constant(false))();

  /// Whether this routine can be started by voice.
  BoolColumn get allowVoiceActivation => boolean()
      .named('allow_voice_activation')
      .withDefault(const Constant(true))();

  /// Whether this routine can be started manually from the UI.
  BoolColumn get allowManualActivation => boolean()
      .named('allow_manual_activation')
      .withDefault(const Constant(true))();

  /// Whether this routine can be triggered by a schedule.
  BoolColumn get allowScheduledActivation => boolean()
      .named('allow_scheduled_activation')
      .withDefault(const Constant(false))();

  /// Recurrence type for scheduled activation.
  ///
  /// Suggested values:
  /// none, daily, weekly, monthly, custom.
  TextColumn get recurrenceType => text()
      .named('recurrence_type')
      .withDefault(const Constant('none'))();

  /// Recurrence configuration stored as JSON.
  ///
  /// Example:
  /// {"weekdays":[1,2,3,4,5]}
  ///
  /// Monday = 1, Sunday = 7.
  TextColumn get recurrenceConfigJson => text()
      .named('recurrence_config_json')
      .withDefault(const Constant('{}'))();

  /// Optional schedule start timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get scheduledAt =>
      integer().named('scheduled_at').nullable()();

  /// Optional recurrence end timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get recurrenceEndsAt =>
      integer().named('recurrence_ends_at').nullable()();

  /// Timezone for scheduled execution.
  ///
  /// Example: Asia/Kolkata.
  ///
  /// Use an IANA timezone identifier when available.
  /// Null means use the device's current timezone.
  TextColumn get timezoneId =>
      text().named('timezone_id').nullable()();

  /// Whether the routine is currently scheduled.
  ///
  /// This is cached state; the scheduling service must verify
  /// actual platform scheduling.
  BoolColumn get isScheduled =>
      boolean().named('is_scheduled').withDefault(const Constant(false))();

  /// Optional platform scheduling identifier.
  ///
  /// Used by the routine scheduling service to update or cancel
  /// scheduled execution.
  TextColumn get scheduleReference =>
      text().named('schedule_reference').nullable()();

  /// Last scheduled execution timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastScheduledAt =>
      integer().named('last_scheduled_at').nullable()();

  /// Last time the routine was started.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastExecutedAt =>
      integer().named('last_executed_at').nullable()();

  /// Last time the routine finished.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastCompletedAt =>
      integer().named('last_completed_at').nullable()();

  /// Current or most recent execution status.
  ///
  /// Suggested values:
  /// idle, pending, running, waiting_confirmation,
  /// success, failed, cancelled, partially_completed.
  TextColumn get executionStatus => text()
      .named('execution_status')
      .withDefault(const Constant('idle'))();

  /// Number of times the routine has been started.
  IntColumn get executionCount =>
      integer().named('execution_count').withDefault(const Constant(0))();

  /// Last safe execution error code.
  TextColumn get lastExecutionErrorCode =>
      text().named('last_execution_error_code').nullable()();

  /// Whether Kutty should speak a message before execution.
  BoolColumn get speakBeforeExecution => boolean()
      .named('speak_before_execution')
      .withDefault(const Constant(false))();

  /// Optional message spoken before execution.
  TextColumn get startMessage =>
      text().named('start_message').nullable()();

  /// Whether Kutty should speak a message after execution.
  BoolColumn get speakAfterExecution => boolean()
      .named('speak_after_execution')
      .withDefault(const Constant(true))();

  /// Optional message spoken after successful execution.
  TextColumn get completionMessage =>
      text().named('completion_message').nullable()();

  /// Whether to show routine execution notifications.
  BoolColumn get notificationsEnabled => boolean()
      .named('notifications_enabled')
      .withDefault(const Constant(true))();

  /// Whether the routine contains sensitive actions.
  ///
  /// This is informational metadata, not a replacement for
  /// individual action security checks.
  BoolColumn get containsSensitiveActions => boolean()
      .named('contains_sensitive_actions')
      .withDefault(const Constant(false))();

  /// Source through which the routine was created.
  ///
  /// Suggested values:
  /// manual, voice, template, imported.
  TextColumn get source =>
      text().withDefault(const Constant('manual'))();

  /// Optional extra routine settings stored as JSON.
  ///
  /// Only recognised configuration keys should be interpreted.
  /// Never store passwords, tokens or private credentials here.
  TextColumn get metadataJson =>
      text().named('metadata_json').nullable()();

  /// UTC epoch timestamp when the routine was created.
  IntColumn get createdAt => integer().named('created_at')();

  /// UTC epoch timestamp when the routine was last updated.
  IntColumn get updatedAt => integer().named('updated_at')();

  /// Optional soft-deletion timestamp.
  ///
  /// Deleted routines must not be activated or executed.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'routines';

  @override
  Set<Column> get primaryKey => {id};

  /// Prevent duplicate activation phrases for the same user.
  ///
  /// SQLite permits multiple NULL values in a unique constraint,
  /// so routines without activation phrases can coexist.
  @override
  List<Set<Column>> get uniqueKeys => [
    {userId, normalizedActivationPhrase},
  ];

  /// Indexes for user-specific routine queries.
  @override
  List<Set<Column>> get indexes => [
    {userId, isEnabled},
    {userId, category},
    {userId, isPinned},
    {userId, executionStatus},
    {userId, scheduledAt},
    {userId, recurrenceType},
    {userId, normalizedActivationPhrase},
  ];
}
