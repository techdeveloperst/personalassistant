
import 'package:drift/drift.dart';

import 'users_table.dart';

/// App access rules for Personal Assistant – Kutty.
///
/// Stores which installed applications each local user
/// has approved for assistant use.
///
/// Security principles:
/// - Default deny.
/// - Access is isolated per local user.
/// - Each capability is independently controlled.
/// - Revoking access disables every capability.
/// - Android runtime permissions and special access are checked separately.
///
/// IMPORTANT:
/// This table is managed by Drift.
/// Do not manually create the same table using raw SQL.
@DataClassName('AppAccess')
class AppAccessTable extends Table {
  // ---------------------------------------------------------------------------
  // PRIMARY KEY
  // ---------------------------------------------------------------------------

  /// Unique local access-rule ID.
  ///
  /// Generate this ID in the repository/service layer.
  TextColumn get id => text()();

  // ---------------------------------------------------------------------------
  // LOCAL USER RELATIONSHIP
  // ---------------------------------------------------------------------------

  /// Owner of this app access rule.
  ///
  /// References users.id.
  /// Deleting a local user deletes their app access rules.
  IntColumn get userId => integer()
      .named('user_id')
      .references(
    UsersTable,
    #id,
    onDelete: KeyAction.cascade,
  )();

  // ---------------------------------------------------------------------------
  // ANDROID APPLICATION DETAILS
  // ---------------------------------------------------------------------------

  /// Android package name.
  ///
  /// Example: com.whatsapp
  ///
  /// Use the package name as the stable application identifier.
  TextColumn get packageName => text()
      .named('package_name')();

  /// Display name of the installed application.
  ///
  /// Example: WhatsApp.
  ///
  /// This can change when the app is updated or its label changes.
  TextColumn get appName => text()
      .named('app_name')();

  /// Optional local icon reference.
  ///
  /// Store a package identifier or local reference.
  /// Do not store large image bytes in this column.
  TextColumn get appIconReference => text()
      .named('app_icon_reference')
      .nullable()();

  // ---------------------------------------------------------------------------
  // GENERAL APP ACCESS
  // ---------------------------------------------------------------------------

  /// Whether Kutty is allowed to use this application.
  ///
  /// false = denied.
  /// true = approved.
  ///
  /// Newly discovered apps must always be inserted as false.
  ///
  /// When this becomes false, the repository/service must
  /// disable every capability for this application.
  BoolColumn get isAllowed => boolean()
      .named('is_allowed')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // INDIVIDUAL CAPABILITIES
  // ---------------------------------------------------------------------------

  /// Allows Kutty to launch this application.
  ///
  /// Requires isAllowed = true.
  BoolColumn get canLaunch => boolean()
      .named('can_launch')
      .withDefault(const Constant(false))();

  /// Allows Kutty to open supported content or deep links.
  ///
  /// Requires isAllowed = true.
  /// Only supported Android intents and links are permitted.
  BoolColumn get canOpenContent => boolean()
      .named('can_open_content')
      .withDefault(const Constant(false))();

  /// Allows supported actions through registered Android intents.
  ///
  /// This does not permit arbitrary control of another app's UI.
  /// Requires isAllowed = true.
  BoolColumn get canUseSupportedActions => boolean()
      .named('can_use_supported_actions')
      .withDefault(const Constant(false))();

  /// Allows Kutty to read notifications from this application.
  ///
  /// This is an app-level preference only.
  ///
  /// Android Notification Listener special access must also
  /// be granted separately by the device user.
  BoolColumn get canReadNotifications => boolean()
      .named('can_read_notifications')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // ACCESS METADATA
  // ---------------------------------------------------------------------------

  /// Timestamp when this app was added to the user's access manager.
  DateTimeColumn get createdAt => dateTime()
      .named('created_at')();

  /// Timestamp of the latest access configuration update.
  DateTimeColumn get updatedAt => dateTime()
      .named('updated_at')();

  /// Timestamp when access was last revoked.
  ///
  /// Null means access has not been revoked.
  DateTimeColumn get revokedAt => dateTime()
      .named('revoked_at')
      .nullable()();

  // ---------------------------------------------------------------------------
  // TABLE CONFIGURATION
  // ---------------------------------------------------------------------------

  @override
  String get tableName => 'app_access_rules';

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// One access rule per user and installed application.
  ///
  /// The same application can have different approval
  /// settings for different local users.
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, packageName},
  ];

  // ---------------------------------------------------------------------------
  // INDEXES
  // ---------------------------------------------------------------------------

  /// Indexes for app access lookups.
  ///
  /// The unique constraint on (userId, packageName)
  /// already creates an index for that combination.
  @override
  List<Index> get indexes => [
    Index(
      'idx_app_access_user_allowed',
      'CREATE INDEX idx_app_access_user_allowed '
          'ON app_access_rules (user_id, is_allowed)',
    ),
    Index(
      'idx_app_access_package',
      'CREATE INDEX idx_app_access_package '
          'ON app_access_rules (package_name)',
    ),
  ];
}
