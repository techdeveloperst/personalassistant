
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'migrations/database_migrations.dart';
import 'tables/users_table.dart';
import 'tables/assistant_settings_table.dart';
import 'tables/installed_apps_table.dart';
import 'tables/app_access_table.dart';
import 'tables/app_capabilities_table.dart';
import 'tables/command_actions_table.dart';
import 'tables/custom_commands_table.dart';
import 'tables/routines_table.dart';
import 'tables/routine_actions_table.dart';
import 'tables/history_table.dart';
import 'tables/notes_table.dart';
import 'tables/reminders_table.dart';
import 'tables/alarms_table.dart';
import 'tables/tasks_table.dart';

part 'app_database.g.dart';

/// Main local SQLite database for Personal Assistant - Kutty.
/// Drift is the source of truth; application data remains on-device.
@DriftDatabase(tables: [
  UsersTable,
  AssistantSettingsTable,
  InstalledAppsTable,
  AppAccessTable,
  AppCapabilitiesTable,
  CommandActionsTable,
  CustomCommandsTable,
  RoutinesTable,
  RoutineActionsTable,
  HistoryTable,
  NotesTable,
  RemindersTable,
  AlarmsTable,
  TasksTable,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  static const String databaseFileName = 'kutty_database.sqlite';

  @override
  int get schemaVersion => DatabaseMigrations.schemaVersion;

  @override
  MigrationStrategy get migration => DatabaseMigrations.strategy(this);

  Future<bool> checkDatabaseConnection() async {
    try {
      await customSelect('SELECT 1 AS connection_status;').getSingle();
      return true;
    } catch (error, stackTrace) {
      _logDatabaseError('Connection check failed', error, stackTrace);
      return false;
    }
  }

  Future<void> enableForeignKeys() =>
      customStatement('PRAGMA foreign_keys = ON;');

  Future<bool> areForeignKeysEnabled() async {
    final row = await customSelect('PRAGMA foreign_keys;').getSingle();
    return row.read<int>('foreign_keys') == 1;
  }

  Future<bool> checkForeignKeyIntegrity() async {
    return (await customSelect('PRAGMA foreign_key_check;').get()).isEmpty;
  }

  Future<int> getCurrentSchemaVersion() async {
    final row = await customSelect('PRAGMA user_version;').getSingle();
    return row.read<int>('user_version');
  }

  Future<String> checkDatabaseIntegrity() async {
    final rows = await customSelect('PRAGMA integrity_check;').get();

    if (rows.isEmpty) {
      return 'SQLite integrity_check returned no result.';
    }

    final values = rows
        .map((row) => row.read<String>('integrity_check'))
        .toList();

    return values.length == 1 ? values.single : values.join('\n');
  }

  Future<Map<String, dynamic>> runDatabaseDiagnostics() async {
    final integrity = await checkDatabaseIntegrity();
    final foreignKeysValid = await checkForeignKeyIntegrity();
    final foreignKeysEnabled = await areForeignKeysEnabled();
    final connectionHealthy = await checkDatabaseConnection();
    final currentVersion = await getCurrentSchemaVersion();

    return {
      'connectionHealthy': connectionHealthy,
      'integrityResult': integrity,
      'integrityHealthy': integrity.trim().toLowerCase() == 'ok',
      'foreignKeysEnabled': foreignKeysEnabled,
      'foreignKeysValid': foreignKeysValid,
      'schemaVersion': currentVersion,
      'databaseFileName': databaseFileName,
    };
  }

  static Future<String> getDatabasePath() async {
    final directory = await getApplicationDocumentsDirectory();
    return p.join(directory.path, databaseFileName);
  }

  static Future<bool> databaseFileExists() async =>
      File(await getDatabasePath()).exists();

  static Future<int> getDatabaseFileSize() async {
    final file = File(await getDatabasePath());

    if (!await file.exists()) {
      return 0;
    }

    return await file.length();
  }

  Future<void> closeDatabase() => close();

  void _logDatabaseError(
      String operation,
      Object error,
      StackTrace stackTrace,
      ) {
    debugPrint('Kutty database: $operation: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final file = File(
      p.join(directory.path, AppDatabase.databaseFileName),
    );

    return NativeDatabase.createInBackground(file);
  });
}
