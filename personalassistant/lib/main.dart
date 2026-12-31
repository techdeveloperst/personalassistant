import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:drift/drift.dart' show Variable;

import 'core/theme/app_theme.dart';
import 'data/database/database_provider.dart';
import 'data/database/app_database.dart';
import 'data/repositories/notes_repository.dart';
import 'data/repositories/reminders_repository.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/profile_screen.dart';
import 'features/auth/screens/registration_screen.dart';
import 'features/auth/screens/welcome_screen.dart';
import 'features/auth/services/auth_dependencies.dart';
import 'features/auth/services/authentication_service.dart';
import 'features/auth/services/password_service.dart';
import 'features/dashboard/providers/dashboard_provider.dart';
import 'features/dashboard/screens/dashboard_screen.dart';
import 'features/organizer/providers/alarms_provider.dart';
import 'features/organizer/providers/reminders_provider.dart';
import 'features/organizer/providers/notes_provider.dart';
import 'features/organizer/services/alarm_service.dart';
import 'features/organizer/services/reminders_service.dart';
import 'features/organizer/services/notes_service.dart';
import 'features/organizer/screens/organizer_screen.dart';
import 'features/organizer/screens/alarms_screen.dart';
import 'features/organizer/screens/reminders_screen.dart';
import 'features/organizer/screens/notes_screen.dart';
import 'core/routes/app_routes.dart';
import 'core/routes/route_names.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/settings/screens/account_settings_screen.dart';
import 'features/settings/screens/assistant_personalization_screen.dart';
import 'features/settings/screens/language_settings_screen.dart';
import 'features/settings/screens/voice_settings_screen.dart';
import 'services/secure_storage_service.dart';
import 'dart:math';

import 'features/organizer/providers/tasks_provider.dart';
import 'features/organizer/services/tasks_service.dart';
import 'features/organizer/screens/tasks_screen.dart';
import 'features/history/providers/history_provider.dart';
import 'features/history/services/history_service.dart';
import 'features/history/screens/history_screen.dart';
import 'features/voice_assistant/providers/conversation_provider.dart';
import 'features/voice_assistant/providers/voice_assistant_provider.dart';
import 'features/voice_assistant/screens/voice_assistant_screen.dart';
import 'features/voice_assistant/services/command_execution_service.dart';
import 'features/voice_assistant/services/intent_recognition_service.dart';
import 'features/voice_assistant/services/local_assistant_command_processor.dart';
import 'services/native_bridge_service.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/commands_repository.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const KuttyApplication());
}

/// Backwards-compatible root name used by the default Flutter widget test.
///
/// The production entry point continues to launch KuttyApplication.
class MyApp extends KuttyApplication {
  const MyApp({super.key});
}

class KuttyApplication extends StatelessWidget {
  const KuttyApplication({super.key});

  @override
  Widget build(BuildContext context) {
    return DatabaseProvider(
      child: const _KuttyAppRoot(),
    );
  }
}

class _KuttyAppRoot extends StatelessWidget {
  const _KuttyAppRoot();

  @override
  Widget build(BuildContext context) {
    final databaseScope = DatabaseProvider.maybeOf(context);
    final database = databaseScope?.database;

    // Wait for the local database before creating providers
    // that depend on it.
    if (databaseScope?.status != DatabaseStatus.ready ||
        database == null) {
      return MaterialApp(
        title: 'Personal Assistant - Kutty',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        home: const KuttyStartupScreen(),
      );
    }

    return MultiProvider(
      providers: [
        // One bridge instance for the entire Flutter application. Voice routes
        // and the authenticated voice scope must never create competing
        // EventChannel subscriptions or native bridge instances.
        Provider<NativeBridgeService>(
          create: (_) => NativeBridgeService(),
          dispose: (_, service) => unawaited(service.dispose()),
        ),
        ChangeNotifierProvider<AuthProvider>(
          lazy: false,
          create: (_) {
            final secureStorage = SecureStorageService();

            final localDataSource =
            DriftAuthLocalDataSource(database);

            final sessionStorage =
            SecureAuthSessionStorage(secureStorage);

            final authenticationService = AuthenticationService(
              database: localDataSource,
              sessionStorage: sessionStorage,
              passwordHasher: PasswordService(),
            );

            return AuthProvider(
              authService: authenticationService,
            );
          },
        ),

        // Organizer services all receive the one AppDatabase instance
        // owned by DatabaseProvider. None of these services opens a database.
        Provider<AlarmService>(
          create: (_) => AlarmService(database: database),
        ),
        Provider<RemindersService>(
          create: (_) => RemindersService(database: database),
        ),
        Provider<NotesService>(
          create: (_) => NotesService(database: database),
        ),
        Provider<TasksService>(
          create: (_) => TasksService(database: database),
        ),

        // NotesRepository uses the same shared AppDatabase instance.
        // The current user ID is exposed as a String to match NoteModel IDs.
        Provider<NotesRepository>(
          create: (providerContext) {
            final authProvider = providerContext.read<AuthProvider>();
            return NotesRepository(
              database: database,
              currentUserId: () =>
                  authProvider.currentUserId?.toString(),
            );
          },
        ),

        Provider<RemindersRepository>(
          create: (providerContext) {
            final authProvider = providerContext.read<AuthProvider>();
            return RemindersRepository(
              database: database,
              currentUserId: () => authProvider.currentUserId,
            );
          },
        ),

        ChangeNotifierProvider<DashboardProvider>(
          lazy: false,
          create: (providerContext) {
            final authProvider = providerContext.read<AuthProvider>();
            return DashboardProvider(
              dataSource: _DriftDashboardDataSource(
                database: database,
                currentUserId: () => authProvider.currentUserId,
              ),
            );
          },
        ),
      ],
      child: _AuthenticatedVoiceScope(
        child: MaterialApp(
          title: 'Personal Assistant - Kutty',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          onGenerateRoute: _onGenerateRoute,
          home: const _AuthenticationGate(),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// NAMED ROUTE REGISTRATION
// -------------------------------------------------------------

/// Builds named routes requested by the dashboard and Organizer screens.
/// Organizer routes receive their own provider scope because routes pushed
/// by MaterialApp's root Navigator are siblings of the home widget and do not
/// inherit providers created only inside _AuthenticatedDashboard.
Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
  Widget? screen;

  switch (settings.name) {
    case AppRoutes.account:
      screen = const ProfileScreen();
      break;
    case AppRoutes.organizer:
      screen = const OrganizerScreen();
      break;
    case AppRoutes.notes:
      screen = const NotesScreen();
      break;
    case AppRoutes.reminders:
      screen = const RemindersScreen();
      break;
    case AppRoutes.alarms:
      screen = const AlarmsScreen();
      break;
    case AppRoutes.tasks:
      screen = const TasksScreen();
      break;
    case AppRoutes.history:
    case AppRoutes.activityHistory:
    case AppRoutes.commandHistory:
      screen = const HistoryScreen();
      break;
    case AppRoutes.voiceAssistant:
    case AppRoutes.assistant:
      screen = const VoiceAssistantScreen();
      break;

  // Named route keys used by the SettingsScreen.
    case RouteNames.account:
      screen = const AccountSettingsScreen();
      break;
    case RouteNames.assistantPersonalisation:
      screen = const AssistantPersonalizationScreen();
      break;
    case RouteNames.languageSettings:
      screen = const LanguageSettingsScreen();
      break;
    case RouteNames.voiceSettings:
      screen = const VoiceSettingsScreen();
      break;
  // Wake-word and background-listening controls are currently part of
  // AssistantPersonalizationScreen in this project.
    case RouteNames.wakeWordSettings:
      screen = const AssistantPersonalizationScreen();
      break;
    default:
      return null;
  }

  if (settings.name == AppRoutes.account) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => screen!,
    );
  }

  if (settings.name == AppRoutes.history ||
      settings.name == AppRoutes.activityHistory ||
      settings.name == AppRoutes.commandHistory) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => _HistoryRouteScope(child: screen!),
    );
  }

  if (settings.name == RouteNames.assistantPersonalisation ||
      settings.name == RouteNames.languageSettings ||
      settings.name == RouteNames.voiceSettings ||
      settings.name == RouteNames.wakeWordSettings) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => _SettingsRouteScope(child: screen!),
    );
  }

  return MaterialPageRoute<dynamic>(
    settings: settings,
    builder: (_) => _OrganizerRouteScope(child: screen!),
  );
}

/// Supplies authenticated Organizer providers to a named route while
/// reusing the services registered at the application root. Those services
/// all use the same AppDatabase owned by DatabaseProvider.
class _OrganizerRouteScope extends StatelessWidget {
  const _OrganizerRouteScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final authProvider = context.read<AuthProvider>();
    final userId = authProvider.currentUserId?.toString().trim();

    if (userId == null || userId.isEmpty) {
      return const Scaffold(
        body: Center(
          child: Text('Please sign in to access Organizer.'),
        ),
      );
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AlarmsProvider>(
          create: (providerContext) => AlarmsProvider(
            dataSource: providerContext.read<AlarmService>(),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<RemindersProvider>(
          create: (providerContext) => RemindersProvider(
            dataSource: providerContext.read<RemindersService>(),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<NotesProvider>(
          create: (providerContext) => NotesProvider(
            dataSource: providerContext.read<NotesService>(),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<TasksProvider>(
          create: (providerContext) => TasksProvider(
            service: providerContext.read<TasksService>(),
            userId: int.parse(userId),
          ),
        ),
      ],
      child: child,
    );
  }
}

/// History dependencies are scoped to the authenticated local user.
class _HistoryRouteScope extends StatelessWidget {
  const _HistoryRouteScope({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final userId = context.read<AuthProvider>().currentUserId;
    final database = DatabaseProvider.maybeOf(context)?.database;
    if (userId == null || userId <= 0 || database == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to view History.')),
      );
    }
    return MultiProvider(
      providers: [
        Provider<HistoryService>(
          create: (_) => HistoryService(
            dataSource: DriftHistoryDataSource(database: database),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<HistoryProvider>(
          create: (providerContext) => HistoryProvider(
            service: providerContext.read<HistoryService>(),
          ),
        ),
      ],
      child: child,
    );
  }
}

/// Provides the local settings repository/provider to settings pages
/// opened through the root Navigator.
class _SettingsRouteScope extends StatelessWidget {
  const _SettingsRouteScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final database = DatabaseProvider.maybeOf(context)?.database;

    if (database == null || auth.currentUserId == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to access settings.')),
      );
    }

    return ChangeNotifierProvider<SettingsProvider>(
      create: (_) => SettingsProvider(
        repository: SettingsRepository(
          database: database,
          currentUserId: () => auth.currentUserId,
        ),
      ),
      child: child,
    );
  }
}

/// Keeps voice-service ownership at the authenticated application level.
///
/// The Voice Assistant screen is only a UI route. Popping that route must not
/// dispose the provider that owns wake-word listening. The scope is removed
/// on logout (or application teardown), at which point the provider performs
/// its normal native microphone cleanup.
class _AuthenticatedVoiceScope extends StatelessWidget {
  const _AuthenticatedVoiceScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final userId = auth.currentUserId;
        final database = DatabaseProvider.maybeOf(context)?.database;

        if (!auth.isAuthenticated ||
            userId == null ||
            userId <= 0 ||
            database == null) {
          return child;
        }

        return MultiProvider(
          providers: [
            Provider<SettingsRepository>(
              create: (_) => SettingsRepository(
                database: database,
                currentUserId: () => auth.currentUserId,
              ),
            ),
            Provider<CommandsRepository>(
              create: (_) => CommandsRepository(
                database: database,
                currentUserId: () => auth.currentUserId,
              ),
            ),
            ChangeNotifierProvider<ConversationProvider>(
              create: (_) => ConversationProvider(
                userId: userId,
                database: database,
              ),
            ),
            Provider<CommandExecutionService>(
              create: (providerContext) => CommandExecutionService(
                database: database,
                commandsRepository:
                providerContext.read<CommandsRepository>(),
                nativeBridge: providerContext.read<NativeBridgeService>(),
                currentUserId: () => auth.currentUserId,
              ),
            ),
            Provider<IntentRecognitionService>(
              create: (providerContext) => IntentRecognitionService(
                commandsRepository:
                providerContext.read<CommandsRepository>(),
              ),
            ),
            Provider<LocalAssistantCommandProcessor>(
              create: (providerContext) => LocalAssistantCommandProcessor(
                intentRecognizer:
                providerContext.read<IntentRecognitionService>(),
                executionService:
                providerContext.read<CommandExecutionService>(),
              ),
            ),
            ChangeNotifierProvider<VoiceAssistantProvider>(
              create: (providerContext) => VoiceAssistantProvider(
                settingsRepository:
                providerContext.read<SettingsRepository>(),
                nativeBridge: providerContext.read<NativeBridgeService>(),
                conversationProvider:
                providerContext.read<ConversationProvider>(),
                commandProcessor:
                providerContext.read<LocalAssistantCommandProcessor>(),
                userId: userId,
                generateId: _generateLocalAssistantId,
              ),
            ),
          ],
          child: child,
        );
      },
    );
  }
}

String _generateLocalAssistantId() {
  final random = Random.secure().nextInt(1 << 32);
  return '${DateTime.now().microsecondsSinceEpoch}_$random';
}

// -------------------------------------------------------------
// AUTHENTICATION GATE
// -------------------------------------------------------------

/// Restores the saved local authentication session.
///
/// If a valid session exists, the dashboard is displayed.
/// Otherwise, the welcome screen is displayed.
class _AuthenticationGate extends StatefulWidget {
  const _AuthenticationGate();

  @override
  State<_AuthenticationGate> createState() =>
      _AuthenticationGateState();
}

class _AuthenticationGateState
    extends State<_AuthenticationGate> {

  late Future<void> _restoreFuture;

  @override
  void initState() {
    super.initState();

    // Do not notify AuthProvider while the widget tree is mounting.
    // restoreSession() can synchronously notify listeners before its first
    // await, so start it only after the first frame has completed.
    final completer = Completer<void>();
    _restoreFuture = completer.future;
    _startSessionRestoration(completer);
  }

  void _startSessionRestoration(Completer<void> completer) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        if (!completer.isCompleted) completer.complete();
        return;
      }

      try {
        await context.read<AuthProvider>().restoreSession();
        if (!completer.isCompleted) completer.complete();
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });
  }

  // -----------------------------------------------------------
  // NAVIGATE TO DASHBOARD
  // -----------------------------------------------------------

  /// Login and registration update AuthProvider. The authentication gate
  /// listens to that provider and switches to DashboardScreen itself.
  /// Pop the auth route instead of pushing a second dashboard on the stack.
  void _openDashboard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      }
    });
  }

  // -----------------------------------------------------------
  // OPEN LOGIN
  // -----------------------------------------------------------

  void _openLogin() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(
          name: '/login',
        ),
        builder: (_) => LoginScreen(
          onAuthenticated: _openDashboard,
        ),
      ),
    );
  }

  // -----------------------------------------------------------
  // OPEN REGISTRATION
  // -----------------------------------------------------------

  void _openRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(
          name: '/registration',
        ),
        builder: (_) => RegistrationScreen(
          onAuthenticated: _openDashboard,
        ),
      ),
    );
  }

  // -----------------------------------------------------------
  // RETRY SESSION RESTORATION
  // -----------------------------------------------------------

  Future<void> _retrySessionRestoration() async {
    if (!mounted) return;

    // Assign the future during setState, but defer the operation that notifies
    // AuthProvider until after this rebuild has completed.
    final completer = Completer<void>();
    setState(() {
      _restoreFuture = completer.future;
    });
    _startSessionRestoration(completer);
  }

  // -----------------------------------------------------------
  // BUILD
  // -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _restoreFuture,
      builder: (context, snapshot) {

        if (snapshot.connectionState != ConnectionState.done) {
          return const _StartupLoadingScreen();
        }

        if (snapshot.hasError) {
          return _StartupErrorScreen(
            message:
            'Kutty could not restore your local session. Please try again.',
            onRetry: _retrySessionRestoration,
          );
        }

        return Consumer<AuthProvider>(
          builder: (context, auth, _) {

            if (auth.isAuthenticated) {
              final userId = auth.currentUserId?.toString().trim();
              if (userId == null || userId.isEmpty) {
                return const _StartupErrorScreen(
                  message: 'Your local session is missing a valid user ID. '
                      'Please sign out and sign in again.',
                );
              }
              return _AuthenticatedDashboard(userId: userId);
            }

            return WelcomeScreen(
              onGetStarted: _openRegistration,
              onLogin: _openLogin,
            );
          },
        );
      },
    );
  }
}

// -------------------------------------------------------------
// AUTHENTICATED ORGANIZER PROVIDERS
// -------------------------------------------------------------

/// Organizer state is created only after a local user has authenticated.
/// Every provider receives the same user ID and services backed by the
/// shared AppDatabase instance registered above.
class _AuthenticatedDashboard extends StatelessWidget {
  const _AuthenticatedDashboard({
    required this.userId,
  });

  final String userId;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AlarmsProvider>(
          create: (providerContext) => AlarmsProvider(
            dataSource: providerContext.read<AlarmService>(),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<RemindersProvider>(
          create: (providerContext) => RemindersProvider(
            dataSource: providerContext.read<RemindersService>(),
            userId: userId,
          ),
        ),
        ChangeNotifierProvider<NotesProvider>(
          create: (providerContext) => NotesProvider(
            dataSource: providerContext.read<NotesService>(),
            userId: userId,
          ),
        ),
      ],
      child: const DashboardScreen(),
    );
  }
}

// -------------------------------------------------------------
// LOCAL DRIFT DASHBOARD DATA SOURCE
// -------------------------------------------------------------

/// Reads dashboard information from the current local user's SQLite records.
/// This class is read-only and never creates sample or fake activity.
class _DriftDashboardDataSource implements DashboardDataSource {
  _DriftDashboardDataSource({
    required this.database,
    required this.currentUserId,
  });

  final AppDatabase database;
  final int? Function() currentUserId;

  @override
  Future<DashboardData> loadDashboardData() async {
    final userId = currentUserId();
    if (userId == null || userId <= 0) return DashboardData.empty();

    final userIdText = userId.toString();
    final now = DateTime.now().millisecondsSinceEpoch;

    // Notes are stored as complete NoteModel JSON records in
    // kutty_note_records. deletedAt is serialized as an ISO-8601 string
    // or null, so exclude soft-deleted notes using SQLite JSON1.
    final noteCount = await database.customSelect(
      "SELECT COUNT(*) AS total FROM kutty_note_records "
          "WHERE user_id = ? AND json_extract(payload, '\$.deletedAt') IS NULL",
      variables: [Variable<String>(userIdText)],
    ).getSingle();

    final reminderCount = await database.customSelect(
      "SELECT COUNT(*) AS total FROM reminders "
          "WHERE user_id = ? AND deleted_at IS NULL AND is_enabled = 1 "
          "AND status IN ('scheduled', 'snoozed')",
      variables: [Variable<int>(userId)],
    ).getSingle();

    // organizer_alarms is currently a legacy/custom-SQL table and is not
    // part of the registered Drift schema in this project version. Check
    // whether the alarm service has created it before querying it.
    final alarmTable = await database.customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name = 'organizer_alarms' LIMIT 1",
    ).get();
    final alarmCount = alarmTable.isEmpty
        ? 0
        : (await database.customSelect(
      'SELECT COUNT(*) AS total FROM organizer_alarms WHERE user_id = ?',
      variables: [Variable<String>(userIdText)],
    ).getSingle()).read<int>('total');

    final nextReminderRows = await database.customSelect(
      "SELECT title, scheduled_at FROM reminders "
          "WHERE user_id = ? AND deleted_at IS NULL AND is_enabled = 1 "
          "AND status IN ('scheduled', 'snoozed') AND scheduled_at >= ? "
          'ORDER BY scheduled_at ASC LIMIT 1',
      variables: [Variable<int>(userId), Variable<int>(now)],
    ).get();

    final settingsRows = await database.customSelect(
      'SELECT assistant_name FROM assistant_settings '
          'WHERE user_id = ? ORDER BY updated_at DESC LIMIT 1',
      variables: [Variable<int>(userId)],
    ).get();

    final historyRows = await database.customSelect(
      'SELECT id, event_type, command_text, assistant_response, status, created_at '
          'FROM command_history WHERE user_id = ? AND deleted_at IS NULL '
          'ORDER BY created_at DESC LIMIT 5',
      variables: [Variable<String>(userIdText)],
    ).get();

    final assistantName = settingsRows.isEmpty
        ? 'Kutty'
        : (settingsRows.first.readNullable<String>('assistant_name') ?? 'Kutty');

    DateTime? nextReminder;
    String? nextReminderLabel;
    if (nextReminderRows.isNotEmpty) {
      final row = nextReminderRows.first;
      nextReminder = DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('scheduled_at'),
      );
      nextReminderLabel = row.read<String>('title');
    }

    final activities = historyRows.map((row) {
      final eventType = (row.readNullable<String>('event_type') ?? '').toLowerCase();
      final commandText = row.readNullable<String>('command_text') ?? '';
      final response = row.readNullable<String>('assistant_response') ?? '';
      final status = (row.readNullable<String>('status') ?? '').toLowerCase();
      final createdAt = row.read<int>('created_at');

      return DashboardActivity(
        id: row.read<int>('id').toString(),
        title: commandText.trim().isNotEmpty
            ? commandText.trim()
            : (eventType.isEmpty ? 'Assistant activity' : eventType),
        description: response,
        type: _activityType(eventType),
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt),
        isSuccessful: status == 'success' ||
            status == 'successful' || status == 'completed',
      );
    }).toList(growable: false);

    return DashboardData(
      assistantName: assistantName.trim().isEmpty ? 'Kutty' : assistantName.trim(),
      assistantStatus: DashboardAssistantStatus.ready,
      connectionStatus: DashboardConnectionStatus.unknown,
      summary: DashboardSummary(
        totalNotes: noteCount.read<int>('total'),
        totalAlarms: alarmCount,
        upcomingReminders: reminderCount.read<int>('total'),
      ),
      quickActions: const [],
      recentActivities: activities,
      nextReminder: nextReminder,
      nextReminderLabel: nextReminderLabel,
    );
  }

  DashboardActivityType _activityType(String value) {
    if (value.contains('voice') || value.contains('command')) {
      return DashboardActivityType.voiceCommand;
    }
    if (value.contains('app')) return DashboardActivityType.appLaunch;
    if (value.contains('alarm')) return DashboardActivityType.alarm;
    if (value.contains('reminder')) return DashboardActivityType.reminder;
    if (value.contains('note')) return DashboardActivityType.note;
    if (value.contains('call')) return DashboardActivityType.call;
    if (value.contains('message') || value.contains('sms')) {
      return DashboardActivityType.message;
    }
    if (value.contains('routine')) return DashboardActivityType.routine;
    if (value.contains('device')) return DashboardActivityType.deviceControl;
    return DashboardActivityType.other;
  }

  @override
  Future<void> refreshDashboardData() async {
    // Data is read from SQLite on each load; no remote refresh is needed.
  }
}

// -------------------------------------------------------------
// DATABASE STARTUP SCREEN
// -------------------------------------------------------------

class KuttyStartupScreen extends StatelessWidget {
  const KuttyStartupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final databaseScope = DatabaseProvider.maybeOf(context);

    if (databaseScope == null) {
      return const _StartupErrorScreen(
        message: 'Unable to initialize the application database.',
      );
    }

    switch (databaseScope.status) {

      case DatabaseStatus.initializing:
        return const _StartupLoadingScreen();

      case DatabaseStatus.ready:
      // Normally handled by _KuttyAppRoot.
        return const _StartupLoadingScreen();

      case DatabaseStatus.error:
        return _StartupErrorScreen(
          message:
          'Kutty could not initialize its local database.',
          onRetry: () async {
            databaseScope.retry();
          },
        );

      case DatabaseStatus.disposed:
        return const _StartupErrorScreen(
          message: 'The application database has been closed.',
        );
    }
  }
}

// -------------------------------------------------------------
// STARTUP LOADING SCREEN
// -------------------------------------------------------------

class _StartupLoadingScreen extends StatelessWidget {
  const _StartupLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.graphic_eq_rounded,
              size: 58,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 18),
            Text(
              'Kutty',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            Text(
              'Preparing your personal assistant...',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// STARTUP ERROR SCREEN
// -------------------------------------------------------------

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    required this.message,
    this.onRetry,
  });

  final String message;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.storage_rounded,
                  size: 54,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 18),
                Text(
                  'Startup problem',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () async {
                      await onRetry!();
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}