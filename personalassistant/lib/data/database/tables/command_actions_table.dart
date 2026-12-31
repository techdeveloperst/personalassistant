
import 'package:drift/drift.dart';

/// Registered command actions for Personal Assistant – Kutty.
///
/// This table defines the actions that Kutty is permitted to understand
/// and attempt to execute through its trusted action registry.
///
/// Security principles:
/// - Only registered action IDs can be executed.
/// - No arbitrary code or shell commands are stored or executed.
/// - Action arguments must be validated by the action handler.
/// - App access and Android permissions are checked separately.
/// - Sensitive actions require confirmation.
/// - Unsupported actions must be rejected.
/// - Action availability is checked at execution time.
///
/// This table defines action capabilities globally within the local app.
/// User-specific permissions and custom commands are stored separately.

@DataClassName('CommandAction')
class CommandActionsTable extends Table {
  // ---------------------------------------------------------------------------
  // PRIMARY KEY
  // ---------------------------------------------------------------------------

  TextColumn get id => text()();

  // ---------------------------------------------------------------------------
  // ACTION IDENTIFICATION
  // ---------------------------------------------------------------------------

  /// Stable action identifier.
  ///
  /// Examples:
  /// app.launch
  /// communication.call
  /// communication.message.open
  /// organizer.note.create
  /// organizer.timer.start
  /// device.bluetooth.enable
  TextColumn get actionId => text()
      .named('action_id')();

  /// Display name of the action.
  ///
  /// Example: Launch application
  TextColumn get actionName => text()
      .named('action_name')();

  /// Description of what this action does.
  TextColumn get description => text()
      .nullable()();

  // ---------------------------------------------------------------------------
  // ACTION CLASSIFICATION
  // ---------------------------------------------------------------------------

  /// Action category.
  ///
  /// Examples:
  /// application
  /// communication
  /// organizer
  /// device
  /// notification
  /// system
  TextColumn get category => text()
      .named('category')();

  /// Risk classification.
  ///
  /// Supported values:
  /// low, medium, high, critical
  TextColumn get riskLevel => text()
      .named('risk_level')
      .withDefault(const Constant('low'))();

  // ---------------------------------------------------------------------------
  // ACTION STATUS
  // ---------------------------------------------------------------------------

  /// Whether the action is registered in Kutty's trusted registry.
  BoolColumn get isRegistered => boolean()
      .named('is_registered')
      .withDefault(const Constant(true))();

  /// Whether the action is enabled in the application.
  ///
  /// Disabled actions must not be executed.
  BoolColumn get isEnabled => boolean()
      .named('is_enabled')
      .withDefault(const Constant(true))();

  /// Whether the action is currently supported by the application
  /// and its available native integrations.
  ///
  /// This must be verified against actual platform support.
  BoolColumn get isSupported => boolean()
      .named('is_supported')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // EXECUTION CONFIGURATION
  // ---------------------------------------------------------------------------

  /// Internal handler identifier.
  ///
  /// This maps to a registered Dart/Kotlin handler.
  /// Never treat this field as executable source code.
  TextColumn get handlerId => text()
      .named('handler_id')();

  /// Optional native Android method identifier.
  ///
  /// Must match an explicitly registered MethodChannel method.
  TextColumn get nativeMethodId => text()
      .named('native_method_id')
      .nullable()();

  /// Whether this action needs an Android native integration.
  BoolColumn get requiresNativeIntegration => boolean()
      .named('requires_native_integration')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // ARGUMENT VALIDATION
  // ---------------------------------------------------------------------------

  /// JSON schema describing permitted arguments.
  ///
  /// The trusted handler must validate incoming arguments against
  /// this schema before execution.
  ///
  /// Store valid JSON only. Never execute this value as code.
  TextColumn get argumentSchemaJson => text()
      .named('argument_schema_json')
      .nullable()();

  /// Whether this action accepts additional optional arguments.
  BoolColumn get allowsOptionalArguments => boolean()
      .named('allows_optional_arguments')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // PERMISSION REQUIREMENTS
  // ---------------------------------------------------------------------------

  /// Whether Android runtime permission is required.
  BoolColumn get requiresRuntimePermission => boolean()
      .named('requires_runtime_permission')
      .withDefault(const Constant(false))();

  /// Android runtime permission identifier.
  ///
  /// Example:
  /// android.permission.CALL_PHONE
  TextColumn get requiredRuntimePermission => text()
      .named('required_runtime_permission')
      .nullable()();

  /// Whether Android special access is required.
  BoolColumn get requiresSpecialAccess => boolean()
      .named('requires_special_access')
      .withDefault(const Constant(false))();

  /// Special access identifier.
  ///
  /// Examples:
  /// notification_listener
  /// exact_alarm
  /// dnd_access
  TextColumn get requiredSpecialAccess => text()
      .named('required_special_access')
      .nullable()();

  // ---------------------------------------------------------------------------
  // APPLICATION ACCESS REQUIREMENTS
  // ---------------------------------------------------------------------------

  /// Whether this action targets an installed application.
  ///
  /// If true, the execution service must verify the active user's
  /// AppAccessTable record and the corresponding AppCapabilitiesTable entry.
  BoolColumn get requiresAppAccess => boolean()
      .named('requires_app_access')
      .withDefault(const Constant(false))();

  /// Required application capability identifier.
  ///
  /// Examples:
  /// launch_app
  /// open_content
  /// open_chat
  /// read_notifications
  TextColumn get requiredAppCapability => text()
      .named('required_app_capability')
      .nullable()();

  // ---------------------------------------------------------------------------
  // USER CONFIRMATION AND SECURITY
  // ---------------------------------------------------------------------------

  /// Whether user confirmation is required before execution.
  BoolColumn get requiresConfirmation => boolean()
      .named('requires_confirmation')
      .withDefault(const Constant(false))();

  /// Whether the device must be unlocked.
  BoolColumn get requiresUnlockedDevice => boolean()
      .named('requires_unlocked_device')
      .withDefault(const Constant(false))();

  /// Whether the action can modify data or device state.
  BoolColumn get modifiesDataOrDevice => boolean()
      .named('modifies_data_or_device')
      .withDefault(const Constant(false))();

  /// Whether the action is destructive or irreversible.
  BoolColumn get isDestructive => boolean()
      .named('is_destructive')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // EXECUTION CONTROL
  // ---------------------------------------------------------------------------

  /// Maximum allowed execution time in milliseconds.
  IntColumn get timeoutMilliseconds => integer()
      .named('timeout_milliseconds')
      .withDefault(const Constant(10000))();

  /// Whether the action can be cancelled before completion.
  BoolColumn get isCancellable => boolean()
      .named('is_cancellable')
      .withDefault(const Constant(true))();

  /// Whether the action can be used inside a multi-action routine.
  BoolColumn get supportsRoutines => boolean()
      .named('supports_routines')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // DISPLAY AND HELP
  // ---------------------------------------------------------------------------

  /// Optional icon identifier.
  ///
  /// Store a valid icon key, not executable UI code.
  TextColumn get iconKey => text()
      .named('icon_key')
      .nullable()();

  /// Example voice phrase for the action.
  ///
  /// Example: Open YouTube.
  TextColumn get examplePhrase => text()
      .named('example_phrase')
      .nullable()();

  // ---------------------------------------------------------------------------
  // METADATA
  // ---------------------------------------------------------------------------

  /// Optional valid JSON metadata.
  ///
  /// Do not store executable code or secrets.
  TextColumn get metadataJson => text()
      .named('metadata_json')
      .nullable()();

  DateTimeColumn get createdAt => dateTime()
      .named('created_at')();

  DateTimeColumn get updatedAt => dateTime()
      .named('updated_at')();

  // ---------------------------------------------------------------------------
  // TABLE CONFIGURATION
  // ---------------------------------------------------------------------------

  @override
  String get tableName => 'command_actions';

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {actionId},
  ];

  @override
  List<Index> get indexes => [
    Index(
      'idx_command_actions_category',
      'CREATE INDEX idx_command_actions_category '
          'ON command_actions (category)',
    ),
    Index(
      'idx_command_actions_enabled',
      'CREATE INDEX idx_command_actions_enabled '
          'ON command_actions (is_enabled, is_supported)',
    ),
    Index(
      'idx_command_actions_risk',
      'CREATE INDEX idx_command_actions_risk '
          'ON command_actions (risk_level)',
    ),
  ];
}
