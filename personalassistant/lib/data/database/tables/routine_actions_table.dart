
import 'package:drift/drift.dart';

/// Stores individual actions belonging to a user-created routine.
///
/// Examples:
/// - Morning routine
/// - Night routine
/// - Study routine
/// - Work routine
/// - Custom automation routines
///
/// Relationship:
/// routines.id -> routine_actions.routine_id
///
/// Security:
/// - Each action belongs to a routine owned by a local user.
/// - Only registered action IDs from command_actions may execute.
/// - Never execute arbitrary code or commands stored in JSON.
/// - Permissions, app access, confirmations and device state
///   must be checked again immediately before execution.
@DataClassName('RoutineAction')
class RoutineActionsTable extends Table {
  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// Parent routine ID.
  ///
  /// References routines.id.
  IntColumn get routineId => integer()
      .named('routine_id')
      .customConstraint(
    'NOT NULL REFERENCES routines(id) ON DELETE CASCADE',
  )();

  /// Position of this action inside the routine.
  ///
  /// Actions execute in ascending order.
  ///
  /// Example:
  /// 1 = Enable DND
  /// 2 = Open study application
  /// 3 = Start timer
  IntColumn get actionOrder =>
      integer().named('action_order')();

  /// Registered action identifier.
  ///
  /// Examples:
  /// device.set_dnd
  /// device.set_volume
  /// app.launch
  /// timer.start
  /// assistant.speak
  ///
  /// Must refer to a trusted registered action.
  TextColumn get actionId => text().named('action_id')();

  /// User-visible action name.
  ///
  /// Example: "Open YouTube".
  TextColumn get actionName => text().named('action_name')();

  /// Optional action description.
  TextColumn get description =>
      text().nullable()();

  /// Action category.
  ///
  /// Examples:
  /// apps, device, communication, organizer,
  /// assistant, timer, routines.
  TextColumn get category =>
      text().withDefault(const Constant('general'))();

  /// Arguments passed to the registered action handler.
  ///
  /// Example:
  /// {"packageName":"com.google.android.youtube"}
  ///
  /// Must be valid JSON and validated against the registered
  /// command action's argument schema before execution.
  TextColumn get argumentsJson => text()
      .named('arguments_json')
      .withDefault(const Constant('{}'))();

  /// Whether this action is enabled.
  ///
  /// Disabled actions are skipped during routine execution.
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(true))();

  /// Whether this action is optional.
  ///
  /// Optional action failure may allow the routine to continue,
  /// depending on the routine execution policy.
  BoolColumn get isOptional =>
      boolean().named('is_optional').withDefault(const Constant(false))();

  /// Whether the action requires user confirmation.
  ///
  /// The action registry's security requirements and user settings
  /// must also be checked.
  BoolColumn get requiresConfirmation => boolean()
      .named('requires_confirmation')
      .withDefault(const Constant(false))();

  /// Whether the device must be unlocked for this action.
  BoolColumn get requiresUnlockedDevice => boolean()
      .named('requires_unlocked_device')
      .withDefault(const Constant(false))();

  /// Whether execution should wait for the previous action.
  ///
  /// For sequential routines, this should normally be true.
  BoolColumn get waitForPreviousAction => boolean()
      .named('wait_for_previous_action')
      .withDefault(const Constant(true))();

  /// Delay before executing this action, in milliseconds.
  ///
  /// Example: 2000 means wait for two seconds.
  IntColumn get delayBeforeMs => integer()
      .named('delay_before_ms')
      .withDefault(const Constant(0))();

  /// Maximum time allowed for this action, in milliseconds.
  IntColumn get timeoutMilliseconds => integer()
      .named('timeout_milliseconds')
      .withDefault(const Constant(10000))();

  /// Whether this action can be cancelled while executing.
  BoolColumn get isCancellable =>
      boolean().named('is_cancellable').withDefault(const Constant(true))();

  /// Whether a failed action should stop the remaining routine.
  ///
  /// When false, the executor may continue if the action is optional
  /// and the routine's failure policy permits it.
  BoolColumn get stopRoutineOnFailure => boolean()
      .named('stop_routine_on_failure')
      .withDefault(const Constant(true))();

  /// Optional condition that must be satisfied before execution.
  ///
  /// Store a validated condition definition as JSON.
  ///
  /// Example:
  /// {"type":"time_range","start":"09:00","end":"17:00"}
  ///
  /// Only supported condition types should be interpreted.
  TextColumn get conditionJson =>
      text().named('condition_json').nullable()();

  /// Optional action execution status.
  ///
  /// Suggested values:
  /// pending, running, success, failed, skipped, cancelled.
  ///
  /// This field is suitable for a simple latest-run display.
  /// For reliable per-run history, store execution records in
  /// a separate routine execution log table.
  TextColumn get lastExecutionStatus => text()
      .named('last_execution_status')
      .withDefault(const Constant('pending'))();

  /// Timestamp of the last execution.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastExecutedAt =>
      integer().named('last_executed_at').nullable()();

  /// Last safe execution error code.
  TextColumn get lastExecutionErrorCode =>
      text().named('last_execution_error_code').nullable()();

  /// Optional icon identifier for the routine action UI.
  ///
  /// Example: play, volume-2, alarm-clock.
  TextColumn get iconKey =>
      text().named('icon_key').nullable()();

  /// Optional extra metadata stored as valid JSON.
  ///
  /// Do not store passwords, authentication tokens or private data.
  TextColumn get metadataJson =>
      text().named('metadata_json').nullable()();

  /// UTC epoch timestamp when the action was created.
  IntColumn get createdAt => integer().named('created_at')();

  /// UTC epoch timestamp when the action was last updated.
  IntColumn get updatedAt => integer().named('updated_at')();

  /// Optional soft-deletion timestamp.
  ///
  /// Deleted actions must be excluded from routine execution.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'routine_actions';

  @override
  Set<Column> get primaryKey => {id};

  /// Prevent duplicate action positions inside the same routine.
  @override
  List<Set<Column>> get uniqueKeys => [
    {routineId, actionOrder},
  ];

  /// Indexes for routine loading and ordered execution.
  @override
  List<Set<Column>> get indexes => [
    {routineId, actionOrder},
    {routineId, isEnabled},
    {routineId, lastExecutionStatus},
    {actionId},
  ];
}
