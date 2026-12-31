import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';
import '../../../data/database/tables/app_capabilities_table.dart';
import '../../app_access/models/app_capability_model.dart';

/// Result states for capability-registry operations.
enum AppCapabilityServiceStatus {
  success,
  invalidInput,
  notFound,
  unavailable,
  error,
}

/// Consistent result wrapper for AppCapabilityService.
class AppCapabilityServiceResult<T> {
  const AppCapabilityServiceResult({
    required this.status,
    this.data,
    this.message,
    this.error,
  });

  final AppCapabilityServiceStatus status;
  final T? data;
  final String? message;
  final Object? error;

  bool get isSuccess =>
      status == AppCapabilityServiceStatus.success;

  bool get hasError => !isSuccess;

  factory AppCapabilityServiceResult.success(
      T data, {
        String? message,
      }) {
    return AppCapabilityServiceResult<T>(
      status: AppCapabilityServiceStatus.success,
      data: data,
      message: message,
    );
  }

  factory AppCapabilityServiceResult.failure(
      AppCapabilityServiceStatus status,
      String message, {
        Object? error,
      }) {
    return AppCapabilityServiceResult<T>(
      status: status,
      message: message,
      error: error,
    );
  }
}

/// Manages Kutty's global application capability registry.
///
/// A capability record describes technical support and device availability.
/// It is NOT a user's approval.
///
/// User approval remains in AppAccessTable/AppAccessModel and must be
/// checked separately by AppAccessPolicyService or the command execution
/// service immediately before an action is executed.
///
/// Security rules:
/// - A capability is unsupported by default.
/// - A capability is unavailable by default.
/// - Registering an installed app never grants user approval.
/// - This service never requests Android permissions.
/// - This service never grants special Android access.
/// - This service never launches apps or executes intents.
/// - A caller may mark a capability supported only when Kutty has a trusted,
///   implemented handler for that exact capability.
class AppCapabilityService {
  AppCapabilityService({
    required this._database,
  });

  final AppDatabase _database;

  static final RegExp _packagePattern = RegExp(
    r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$',
  );

  static final RegExp _capabilityPattern = RegExp(
    r'^[a-z0-9_]+$',
  );

  $AppCapabilitiesTableTable get _table =>
      _database.appCapabilitiesTable;

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  /// Returns all capability definitions registered for an app.
  ///
  /// Includes unsupported and unavailable definitions so the UI can explain
  /// why a feature cannot currently be used.
  Future<AppCapabilityServiceResult<List<AppCapabilityModel>>>
  getCapabilitiesForPackage({
    required String packageName,
  }) async {
    final package = _normalizePackage(packageName);
    if (!_isValidPackage(package)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'A valid Android package name is required.',
      );
    }

    try {
      final rows = await (_database.select(_table)
        ..where((row) => row.packageName.equals(package))
        ..orderBy([
              (row) => OrderingTerm(
            expression: row.capabilityName,
            mode: OrderingMode.asc,
          ),
        ]))
          .get();

      return AppCapabilityServiceResult.success(
        rows.map(_toModel).toList(growable: false),
      );
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to load application capabilities.',
        error: error,
      );
    }
  }

  /// Returns only definitions that are both supported and available.
  ///
  /// This is a technical filter, not an authorization decision.
  Future<AppCapabilityServiceResult<List<AppCapabilityModel>>>
  getUsableDefinitionsForPackage({
    required String packageName,
  }) async {
    final result = await getCapabilitiesForPackage(
      packageName: packageName,
    );

    if (!result.isSuccess || result.data == null) {
      return AppCapabilityServiceResult.failure(
        result.status,
        result.message ?? 'Unable to load capabilities.',
        error: result.error,
      );
    }

    return AppCapabilityServiceResult.success(
      result.data!
          .where((capability) => capability.canBeOffered)
          .toList(growable: false),
    );
  }

  /// Finds one capability by its package and stable capability ID.
  Future<AppCapabilityServiceResult<AppCapabilityModel>>
  getCapability({
    required String packageName,
    required String capabilityId,
  }) async {
    final package = _normalizePackage(packageName);
    final id = capabilityId.trim().toLowerCase();

    if (!_isValidPackage(package) || !_isValidCapabilityId(id)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'A valid package name and capability ID are required.',
      );
    }

    try {
      final row = await (_database.select(_table)
        ..where((table) =>
        table.packageName.equals(package) &
        table.capabilityId.equals(id)))
          .getSingleOrNull();

      if (row == null) {
        return AppCapabilityServiceResult.failure(
          AppCapabilityServiceStatus.notFound,
          'This capability is not registered for the application.',
        );
      }

      return AppCapabilityServiceResult.success(_toModel(row));
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to read the requested capability.',
        error: error,
      );
    }
  }

  /// Returns every capability definition in the global registry.
  Future<AppCapabilityServiceResult<List<AppCapabilityModel>>>
  getAllCapabilities() async {
    try {
      final rows = await (_database.select(_table)
        ..orderBy([
              (row) => OrderingTerm(
            expression: row.appName,
            mode: OrderingMode.asc,
          ),
              (row) => OrderingTerm(
            expression: row.capabilityName,
            mode: OrderingMode.asc,
          ),
        ]))
          .get();

      return AppCapabilityServiceResult.success(
        rows.map(_toModel).toList(growable: false),
      );
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to load the capability registry.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // REGISTER / UPDATE
  // ---------------------------------------------------------------------------

  /// Inserts or updates a global capability definition.
  ///
  /// The ID is deterministic for a package/capability pair, matching the
  /// table's unique key. Existing creation time is preserved.
  ///
  /// IMPORTANT: Do not set [AppCapabilityModel.isSupported] to true merely
  /// because Android reports that an app has an intent. Set it to true only
  /// when Kutty has a trusted execution handler for that capability.
  Future<AppCapabilityServiceResult<AppCapabilityModel>>
  registerCapability({
    required AppCapabilityModel capability,
  }) async {
    final validationErrors = capability.validate();
    if (validationErrors.isNotEmpty) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        validationErrors.join(' '),
      );
    }

    final package = _normalizePackage(capability.packageName);
    final capabilityId = capability.capabilityId.trim().toLowerCase();

    if (!_isValidPackage(package) ||
        !_isValidCapabilityId(capabilityId)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'The package name or capability ID is invalid.',
      );
    }

    // A capability requiring an Android permission/access must identify it.
    if (capability.requiresRuntimePermission &&
        (capability.requiredRuntimePermission?.trim().isNotEmpty != true)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'The required runtime permission identifier is missing.',
      );
    }

    if (capability.requiresSpecialAccess &&
        (capability.requiredSpecialAccess?.trim().isNotEmpty != true)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'The required special-access identifier is missing.',
      );
    }

    try {
      final now = DateTime.now();
      final existing = await (_database.select(_table)
        ..where((row) =>
        row.packageName.equals(package) &
        row.capabilityId.equals(capabilityId)))
          .getSingleOrNull();

      final createdAt = existing?.createdAt ?? capability.createdAt ?? now;
      final appName = capability.appName.trim();
      final name = capability.capabilityName.trim();

      final companion = AppCapabilitiesTableCompanion.insert(
        id: _stableRecordId(package, capabilityId),
        packageName: package,
        appName: appName,
        capabilityId: capabilityId,
        capabilityName: name,
        description: Value(_cleanNullable(capability.description)),
        isSupported: Value(capability.isSupported),
        // Unsupported definitions cannot be marked available.
        isAvailable: Value(
          capability.isSupported && capability.isAvailable,
        ),
        requiresRuntimePermission:
        Value(capability.requiresRuntimePermission),
        requiredRuntimePermission:
        Value(_cleanNullable(capability.requiredRuntimePermission)),
        requiresSpecialAccess:
        Value(capability.requiresSpecialAccess),
        requiredSpecialAccess:
        Value(_cleanNullable(capability.requiredSpecialAccess)),
        requiresConfirmation: Value(capability.requiresConfirmation),
        requiresUnlockedDevice: Value(capability.requiresUnlockedDevice),
        category: capability.category.trim().isEmpty
            ? AppCapabilityCategory.general
            : capability.category.trim(),
        riskLevel: Value(capability.riskLevel.name),
        discoverySource: Value(_discoverySourceToDatabase(
          capability.discoverySource,
        )),
        metadataJson: Value(_cleanNullable(capability.metadataJson)),
        createdAt: createdAt,
        updatedAt: now,
      );

      await _database.into(_table).insertOnConflictUpdate(companion);

      final saved = await (_database.select(_table)
        ..where((row) =>
        row.packageName.equals(package) &
        row.capabilityId.equals(capabilityId)))
          .getSingle();

      return AppCapabilityServiceResult.success(
        _toModel(saved),
        message: 'Capability definition saved.',
      );
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to save the capability definition.',
        error: error,
      );
    }
  }

  /// Registers multiple definitions in one database transaction.
  ///
  /// Every item is validated before writing, so invalid input cannot leave a
  /// partially registered batch.
  Future<AppCapabilityServiceResult<List<AppCapabilityModel>>>
  registerCapabilities({
    required List<AppCapabilityModel> capabilities,
  }) async {
    if (capabilities.isEmpty) {
      return AppCapabilityServiceResult.success(
        const <AppCapabilityModel>[],
        message: 'There are no capability definitions to register.',
      );
    }

    for (final capability in capabilities) {
      final errors = capability.validate();
      if (errors.isNotEmpty ||
          !_isValidPackage(_normalizePackage(capability.packageName)) ||
          !_isValidCapabilityId(capability.capabilityId.trim().toLowerCase())) {
        return AppCapabilityServiceResult.failure(
          AppCapabilityServiceStatus.invalidInput,
          errors.isEmpty
              ? 'A capability contains an invalid package name or ID.'
              : errors.join(' '),
        );
      }

      if (capability.requiresRuntimePermission &&
          (capability.requiredRuntimePermission?.trim().isNotEmpty != true)) {
        return AppCapabilityServiceResult.failure(
          AppCapabilityServiceStatus.invalidInput,
          'A required runtime permission identifier is missing.',
        );
      }

      if (capability.requiresSpecialAccess &&
          (capability.requiredSpecialAccess?.trim().isNotEmpty != true)) {
        return AppCapabilityServiceResult.failure(
          AppCapabilityServiceStatus.invalidInput,
          'A required special-access identifier is missing.',
        );
      }
    }

    try {
      final now = DateTime.now();
      final savedModels = <AppCapabilityModel>[];

      await _database.transaction(() async {
        for (final capability in capabilities) {
          final package = _normalizePackage(capability.packageName);
          final id = capability.capabilityId.trim().toLowerCase();

          final existing = await (_database.select(_table)
            ..where((row) =>
            row.packageName.equals(package) &
            row.capabilityId.equals(id)))
              .getSingleOrNull();

          final companion = AppCapabilitiesTableCompanion.insert(
            id: _stableRecordId(package, id),
            packageName: package,
            appName: capability.appName.trim(),
            capabilityId: id,
            capabilityName: capability.capabilityName.trim(),
            description: Value(_cleanNullable(capability.description)),
            isSupported: Value(capability.isSupported),
            isAvailable: Value(
              capability.isSupported && capability.isAvailable,
            ),
            requiresRuntimePermission:
            Value(capability.requiresRuntimePermission),
            requiredRuntimePermission:
            Value(_cleanNullable(capability.requiredRuntimePermission)),
            requiresSpecialAccess:
            Value(capability.requiresSpecialAccess),
            requiredSpecialAccess:
            Value(_cleanNullable(capability.requiredSpecialAccess)),
            requiresConfirmation: Value(capability.requiresConfirmation),
            requiresUnlockedDevice: Value(capability.requiresUnlockedDevice),
            category: capability.category.trim().isEmpty
                ? AppCapabilityCategory.general
                : capability.category.trim(),
            riskLevel: Value(capability.riskLevel.name),
            discoverySource: Value(
              _discoverySourceToDatabase(capability.discoverySource),
            ),
            metadataJson: Value(_cleanNullable(capability.metadataJson)),
            createdAt: existing?.createdAt ?? capability.createdAt ?? now,
            updatedAt: now,
          );

          await _database.into(_table).insertOnConflictUpdate(companion);
          final row = await (_database.select(_table)
            ..where((item) =>
            item.packageName.equals(package) &
            item.capabilityId.equals(id)))
              .getSingle();
          savedModels.add(_toModel(row));
        }
      });

      return AppCapabilityServiceResult.success(
        List.unmodifiable(savedModels),
        message: 'Capability definitions saved.',
      );
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to register the capability definitions.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // AVAILABILITY / SUPPORT
  // ---------------------------------------------------------------------------

  /// Updates device availability for a registered capability.
  ///
  /// Availability is forcibly false when the definition is unsupported.
  /// This method does not change user approval or Android permission status.
  Future<AppCapabilityServiceResult<AppCapabilityModel>>
  setAvailability({
    required String packageName,
    required String capabilityId,
    required bool isAvailable,
  }) async {
    return _updateDefinition(
      packageName: packageName,
      capabilityId: capabilityId,
      update: (current) => current.copyWith(
        isAvailable: current.isSupported && isAvailable,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Changes whether Kutty has a trusted implementation for this capability.
  ///
  /// Setting support to false also makes it unavailable. Setting support to
  /// true does not automatically make it available.
  Future<AppCapabilityServiceResult<AppCapabilityModel>>
  setSupported({
    required String packageName,
    required String capabilityId,
    required bool isSupported,
  }) async {
    return _updateDefinition(
      packageName: packageName,
      capabilityId: capabilityId,
      update: (current) => current.copyWith(
        isSupported: isSupported,
        isAvailable: isSupported ? current.isAvailable : false,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Marks all capabilities for a package unavailable.
  ///
  /// Useful after an app is uninstalled or cannot be reached. Definitions
  /// remain in the registry for reinstall/history handling.
  Future<AppCapabilityServiceResult<int>>
  markPackageUnavailable({
    required String packageName,
  }) async {
    final package = _normalizePackage(packageName);
    if (!_isValidPackage(package)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'A valid Android package name is required.',
      );
    }

    try {
      final count = await (_database.update(_table)
        ..where((row) => row.packageName.equals(package)))
          .write(
        AppCapabilitiesTableCompanion(
          isAvailable: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );

      return AppCapabilityServiceResult.success(
        count,
        message: 'Capabilities for this app are now unavailable.',
      );
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to update app capability availability.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // INTERNALS
  // ---------------------------------------------------------------------------

  Future<AppCapabilityServiceResult<AppCapabilityModel>>
  _updateDefinition({
    required String packageName,
    required String capabilityId,
    required AppCapabilityModel Function(AppCapabilityModel current) update,
  }) async {
    final package = _normalizePackage(packageName);
    final id = capabilityId.trim().toLowerCase();

    if (!_isValidPackage(package) || !_isValidCapabilityId(id)) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.invalidInput,
        'A valid package name and capability ID are required.',
      );
    }

    try {
      return await _database.transaction(() async {
        final row = await (_database.select(_table)
          ..where((item) =>
          item.packageName.equals(package) &
          item.capabilityId.equals(id)))
            .getSingleOrNull();

        if (row == null) {
          return AppCapabilityServiceResult.failure(
            AppCapabilityServiceStatus.notFound,
            'The requested capability is not registered.',
          );
        }

        final current = _toModel(row);
        final updated = update(current);

        await (_database.update(_table)
          ..where((item) =>
          item.packageName.equals(package) &
          item.capabilityId.equals(id)))
            .write(
          AppCapabilitiesTableCompanion(
            isSupported: Value(updated.isSupported),
            isAvailable: Value(
              updated.isSupported && updated.isAvailable,
            ),
            updatedAt: Value(DateTime.now()),
          ),
        );

        final saved = await (_database.select(_table)
          ..where((item) =>
          item.packageName.equals(package) &
          item.capabilityId.equals(id)))
            .getSingle();

        return AppCapabilityServiceResult.success(_toModel(saved));
      });
    } catch (error) {
      return AppCapabilityServiceResult.failure(
        AppCapabilityServiceStatus.error,
        'Unable to update the capability definition.',
        error: error,
      );
    }
  }

  AppCapabilityModel _toModel(AppCapability row) {
    return AppCapabilityModel.fromDatabaseMap({
      'package_name': row.packageName,
      'app_name': row.appName,
      'capability_id': row.capabilityId,
      'capability_name': row.capabilityName,
      'description': row.description,
      'is_supported': row.isSupported,
      'is_available': row.isAvailable,
      'requires_runtime_permission': row.requiresRuntimePermission,
      'required_runtime_permission': row.requiredRuntimePermission,
      'requires_special_access': row.requiresSpecialAccess,
      'required_special_access': row.requiredSpecialAccess,
      'requires_confirmation': row.requiresConfirmation,
      'requires_unlocked_device': row.requiresUnlockedDevice,
      'category': row.category,
      'risk_level': row.riskLevel,
      'discovery_source': row.discoverySource,
      'metadata_json': row.metadataJson,
      'created_at': row.createdAt,
      'updated_at': row.updatedAt,
    });
  }

  static String _stableRecordId(String packageName, String capabilityId) =>
      '$packageName::$capabilityId';

  static String _normalizePackage(String value) => value.trim();

  static bool _isValidPackage(String value) =>
      value.length <= 255 && _packagePattern.hasMatch(value);

  static bool _isValidCapabilityId(String value) =>
      value.isNotEmpty &&
          value.length <= 128 &&
          _capabilityPattern.hasMatch(value);

  static String? _cleanNullable(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  static String _discoverySourceToDatabase(
      AppCapabilityDiscoverySource source,
      ) {
    switch (source) {
      case AppCapabilityDiscoverySource.builtinRegistry:
        return 'builtin_registry';
      case AppCapabilityDiscoverySource.androidDiscovery:
        return 'android_discovery';
      case AppCapabilityDiscoverySource.manual:
        return 'manual';
    }

    // Defensive fallback for any future discovery-source enum value.
    return 'builtin_registry';
  }
}
