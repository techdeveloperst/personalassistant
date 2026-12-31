
import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores scheduled reminders for individual local Kutty users.
///
/// Examples:
/// - Remind me to submit my assignment at 6 PM.
/// - Remind me to take my books tomorrow morning.
/// - Remind me to call Mom every Monday.
///
/// Responsibilities:
/// - Store reminder details locally.
/// - Support one-time and recurring reminders.
/// - Track notification scheduling status.
/// - Support snoozing, dismissal and completion.
/// - Preserve reminder ownership per local user.
///
/// This table stores reminder data only.
/// Actual notification scheduling and cancellation are handled
/// by the native Android reminder scheduling service.
@DataClassName('Reminder')
class RemindersTable extends Table {
  // ---------------------------------------------------------------------------
  // PRIMARY KEY
  // ---------------------------------------------------------------------------

  /// Unique local reminder ID.
  IntColumn get id => integer().autoIncrement()();

  // ---------------------------------------------------------------------------
  // USER RELATIONSHIP
  // ---------------------------------------------------------------------------

  /// Owner of this reminder.
  ///
  /// References the local users table.
  /// Deleting a user also deletes their reminders.
  IntColumn get userId => integer()
      .named('user_id')
      .references(
    UsersTable,
    #id,
    onDelete: KeyAction.cascade,
  )();

  // ---------------------------------------------------------------------------
  // REMINDER DETAILS
  // ---------------------------------------------------------------------------

  /// Short reminder title.
  ///
  /// Example: Submit assignment.
  TextColumn get title => text()();

  /// Optional detailed reminder description.
  TextColumn get description => text().nullable()();

  /// Reminder category.
  ///
  /// Suggested values:
  /// personal, study, work, health,
  /// communication, general.
  TextColumn get category => text()
      .withDefault(const Constant('general'))();

  // ---------------------------------------------------------------------------
  // DATE AND TIME
  // ---------------------------------------------------------------------------

  /// Scheduled reminder date and time.
  ///
  /// UTC epoch milliseconds.
  /// Convert to the device's local timezone in the UI.
  IntColumn get scheduledAt =>
      integer().named('scheduled_at')();

  /// Optional IANA timezone identifier.
  ///
  /// Example: Asia/Kolkata.
  /// Null means use the device's current local timezone.
  TextColumn get timezoneId =>
      text().named('timezone_id').nullable()();

  // ---------------------------------------------------------------------------
  // RECURRENCE
  // ---------------------------------------------------------------------------

  /// Recurrence type.
  ///
  /// Supported values:
  /// none, daily, weekly, monthly, yearly, custom.
  TextColumn get recurrenceType => text()
      .named('recurrence_type')
      .withDefault(const Constant('none'))();

  /// Recurrence configuration stored as JSON.
  ///
  /// Example:
  /// {"weekdays":[1,3,5]}
  ///
  /// Monday = 1, Sunday = 7.
  ///
  /// Another example:
  /// {"interval":2}
  ///
  /// Validate the JSON before calculating future reminders.
  TextColumn get recurrenceConfigJson => text()
      .named('recurrence_config_json')
      .withDefault(const Constant('{}'))();

  /// Optional end date for recurring reminders.
  ///
  /// UTC epoch milliseconds.
  IntColumn get recurrenceEndsAt =>
      integer().named('recurrence_ends_at').nullable()();

  /// Whether this reminder repeats.
  ///
  /// Keep this consistent with recurrenceType.
  BoolColumn get isRecurring => boolean()
      .named('is_recurring')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // ENABLED STATE AND LIFECYCLE
  // ---------------------------------------------------------------------------

  /// Whether this reminder is enabled.
  ///
  /// Disabled reminders must not be scheduled.
  BoolColumn get isEnabled => boolean()
      .named('is_enabled')
      .withDefault(const Constant(true))();

  /// Reminder lifecycle status.
  ///
  /// Suggested values:
  /// scheduled, triggered, completed, dismissed,
  /// snoozed, cancelled, missed.
  TextColumn get status => text()
      .withDefault(const Constant('scheduled'))();

  /// Reminder priority.
  ///
  /// Suggested values:
  /// low, normal, high, urgent.
  TextColumn get priority => text()
      .withDefault(const Constant('normal'))();

  // ---------------------------------------------------------------------------
  // NOTIFICATION SCHEDULING
  // ---------------------------------------------------------------------------

  /// Stable notification identifier.
  ///
  /// Used by the native scheduling service to update
  /// or cancel the corresponding notification.
  IntColumn get notificationId =>
      integer().named('notification_id').nullable()();

  /// Whether notification scheduling succeeded.
  ///
  /// This is cached state. The native scheduling service
  /// must verify the actual platform scheduling state.
  BoolColumn get isNotificationScheduled => boolean()
      .named('is_notification_scheduled')
      .withDefault(const Constant(false))();

  /// Last successful scheduling timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get notificationScheduledAt =>
      integer().named('notification_scheduled_at').nullable()();

  /// Last notification trigger timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get triggeredAt =>
      integer().named('triggered_at').nullable()();

  // ---------------------------------------------------------------------------
  // SNOOZE SETTINGS
  // ---------------------------------------------------------------------------

  /// Number of times this reminder has been snoozed.
  IntColumn get snoozeCount => integer()
      .named('snooze_count')
      .withDefault(const Constant(0))();

  /// Snooze duration in minutes.
  ///
  /// Default: 10 minutes.
  IntColumn get snoozeDurationMinutes => integer()
      .named('snooze_duration_minutes')
      .withDefault(const Constant(10))();

  /// Next snoozed notification timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get snoozedUntil =>
      integer().named('snoozed_until').nullable()();

  /// Maximum allowed snooze count.
  ///
  /// Null means no application-defined limit.
  IntColumn get maxSnoozeCount =>
      integer().named('max_snooze_count').nullable()();

  // ---------------------------------------------------------------------------
  // NOTIFICATION PREFERENCES
  // ---------------------------------------------------------------------------

  /// Whether notification sound is enabled.
  BoolColumn get soundEnabled => boolean()
      .named('sound_enabled')
      .withDefault(const Constant(true))();

  /// Whether vibration is requested.
  BoolColumn get vibrationEnabled => boolean()
      .named('vibration_enabled')
      .withDefault(const Constant(true))();

  /// Whether Kutty should read the reminder aloud.
  ///
  /// Actual speech depends on assistant voice settings,
  /// Android permissions and service availability.
  BoolColumn get readAloudEnabled => boolean()
      .named('read_aloud_enabled')
      .withDefault(const Constant(false))();

  /// Whether this reminder contains sensitive information.
  ///
  /// Sensitive details should not be exposed in lock-screen
  /// previews when privacy settings prohibit it.
  BoolColumn get isSensitive => boolean()
      .named('is_sensitive')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // REMINDER SOURCE
  // ---------------------------------------------------------------------------

  /// Source through which the reminder was created.
  ///
  /// Suggested values:
  /// manual, voice, quick_action, custom_command, routine.
  TextColumn get source => text()
      .withDefault(const Constant('manual'))();

  // ---------------------------------------------------------------------------
  // LINKED RECORDS
  // ---------------------------------------------------------------------------

  /// Optional linked note ID.
  ///
  /// References notes.id at the application level.
  /// The note repository should validate that the note
  /// belongs to the same local user.
  IntColumn get linkedNoteId =>
      integer().named('linked_note_id').nullable()();

  /// Optional linked todo item ID.
  ///
  /// References the todo item at the application level.
  /// The repository should validate ownership before linking.
  IntColumn get linkedTodoId =>
      integer().named('linked_todo_id').nullable()();

  // ---------------------------------------------------------------------------
  // SCHEDULING ERRORS AND RETRIES
  // ---------------------------------------------------------------------------

  /// Safe scheduling error code.
  ///
  /// Do not store private exception messages or sensitive data.
  TextColumn get schedulingErrorCode =>
      text().named('scheduling_error_code').nullable()();

  /// Number of scheduling failures.
  IntColumn get schedulingRetryCount => integer()
      .named('scheduling_retry_count')
      .withDefault(const Constant(0))();

  // ---------------------------------------------------------------------------
  // COMPLETION AND DISMISSAL
  // ---------------------------------------------------------------------------

  /// Reminder completion timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get completedAt =>
      integer().named('completed_at').nullable()();

  /// Reminder dismissal timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get dismissedAt =>
      integer().named('dismissed_at').nullable()();

  // ---------------------------------------------------------------------------
  // TIMESTAMPS
  // ---------------------------------------------------------------------------

  /// Reminder creation timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get createdAt =>
      integer().named('created_at')();

  /// Last reminder update timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get updatedAt =>
      integer().named('updated_at')();

  /// Optional soft-deletion timestamp.
  ///
  /// Deleted reminders must not appear in normal reminder lists.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  // ---------------------------------------------------------------------------
  // TABLE CONFIGURATION
  // ---------------------------------------------------------------------------

  @override
  String get tableName => 'reminders';

  @override
  Set<Column<Object>> get primaryKey => {id};

  // ---------------------------------------------------------------------------
  // INDEXES
  // ---------------------------------------------------------------------------

  /// Indexes for common reminder queries.
  ///
  /// These support:
  /// - Upcoming reminders for a user.
  /// - Filtering by reminder status.
  /// - Enabled reminders.
  /// - Recurring reminder lookup.
  /// - Finding reminders linked to notes or tasks.
  List<Set<Column<Object>>> get indexes => [
    {userId, scheduledAt},
    {userId, status, scheduledAt},
    {userId, isEnabled, scheduledAt},
    {userId, recurrenceType},
    {userId, linkedNoteId},
    {userId, linkedTodoId},
    {notificationId},
  ];
}
