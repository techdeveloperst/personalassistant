import '../../../organizer/services/alarm_service.dart';
import '../../../organizer/services/notes_service.dart';
import '../../../organizer/services/reminders_service.dart';
import '../command_execution_service.dart';
import 'alarm_command_handler.dart';
import 'bluetooth_command_handler.dart';
import 'call_command_handler.dart';
import 'device_control_handler.dart';
import 'launch_app_handler.dart';
import 'message_command_handler.dart';
import 'note_command_handler.dart';
import 'reminder_command_handler.dart';

/// Explicit handler-ID configuration.
///
/// Every value must exactly match `command_actions.handler_id` in the local
/// database. These identifiers are configuration, not values inferred from
/// speech input.
class CommandHandlerIds {
  const CommandHandlerIds({
    required this.launchApp,
    required this.alarm,
    required this.reminder,
    required this.note,
    required this.deviceControl,
    required this.call,
    required this.message,
    required this.bluetooth,
  });

  final String launchApp;
  final String alarm;
  final String reminder;
  final String note;
  final String deviceControl;
  final String call;
  final String message;
  final String bluetooth;

  Map<String, String> asMap() => {
    'launchApp': launchApp,
    'alarm': alarm,
    'reminder': reminder,
    'note': note,
    'deviceControl': deviceControl,
    'call': call,
    'message': message,
    'bluetooth': bluetooth,
  };
}

/// Creates and registers the trusted handlers used by CommandExecutionService.
///
/// Call [register] once after the database and organizer services are ready,
/// before making command execution available to the UI.
class CommandHandlerRegistry {
  CommandHandlerRegistry({
    required CommandExecutionService executionService,
    required AlarmService alarmService,
    required RemindersService remindersService,
    required NotesService notesService,
    required CommandHandlerIds ids,
  })  : _executionService = executionService,
        _ids = ids,
        _handlers = {
          'launchApp': LaunchAppHandler(),
          'alarm': AlarmCommandHandler(alarmService: alarmService),
          'reminder': ReminderCommandHandler(reminders: remindersService),
          'note': NoteCommandHandler(notes: notesService),
          'deviceControl': DeviceControlHandler(),
          'call': CallCommandHandler(),
          'message': MessageCommandHandler(),
          'bluetooth': BluetoothCommandHandler(),
        } {
    _validateConfiguration();
  }

  final CommandExecutionService _executionService;
  final CommandHandlerIds _ids;
  final Map<String, CommandActionHandler> _handlers;

  bool _registered = false;
  Set<String> _registeredIds = <String>{};

  /// The configured database handler IDs, in registry order.
  List<String> get configuredHandlerIds =>
      List<String>.unmodifiable(_ids.asMap().values.map((id) => id.trim()));

  /// Whether all eight handlers are currently registered with the executor.
  bool get isRegistered {
    if (!_registered) return false;
    return _registeredIds.every(_executionService.isHandlerRegistered);
  }

  /// Human-readable verification of the registry-to-executor connection.
  Map<String, bool> get registrationStatus => {
    for (final entry in _ids.asMap().entries)
      entry.key: _executionService.isHandlerRegistered(entry.value.trim()),
  };

  void _validateConfiguration() {
    final idMap = _ids.asMap();
    if (idMap.length != _handlers.length) {
      throw StateError('Handler configuration does not cover every handler.');
    }

    final seen = <String>{};
    for (final key in _handlers.keys) {
      final id = idMap[key]?.trim() ?? '';
      if (id.isEmpty) {
        throw ArgumentError.value(idMap[key], key, 'Handler ID cannot be empty.');
      }
      if (!seen.add(id)) {
        throw ArgumentError.value(id, key, 'Handler IDs must be unique.');
      }
    }
  }

  /// Registers all eight handlers atomically.
  ///
  /// The executor rejects duplicate IDs and performs an atomic registration,
  /// so a partial registry is not left behind if registration fails.
  void register() {
    if (isRegistered) return;

    // If this registry was marked registered but an ID was externally
    // unregistered, don't silently register over another handler.
    final idMap = _ids.asMap();
    final registrations = <String, CommandActionHandler>{};

    for (final entry in _handlers.entries) {
      final id = idMap[entry.key]!.trim();
      if (_executionService.isHandlerRegistered(id)) {
        throw StateError(
          'Handler ID "$id" is already registered outside this registry. '
              'Resolve the duplicate before registering this registry.',
        );
      }
      registrations[id] = entry.value;
    }

    _executionService.registerHandlers(registrations);
    _registeredIds = registrations.keys.toSet();

    final missing = _registeredIds
        .where((id) => !_executionService.isHandlerRegistered(id))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      // Defensive rollback. The executor's batch registration should make
      // this branch unnecessary, but keep registry state consistent.
      for (final id in _registeredIds) {
        _executionService.unregisterHandler(id);
      }
      _registeredIds = <String>{};
      throw StateError('Handler registration verification failed: $missing');
    }

    _registered = true;
  }

  /// Removes only the handler IDs registered by this registry instance.
  void unregister() {
    for (final id in _registeredIds) {
      _executionService.unregisterHandler(id);
    }
    _registeredIds = <String>{};
    _registered = false;
  }
}
