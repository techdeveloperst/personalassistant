import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../features/app_access/models/app_permission_model.dart';
import '../../../features/permissions/providers/permissions_provider.dart';
import '../providers/settings_provider.dart';
import '../../../services/background_service.dart';

/// Controls Kutty's user-approved background voice-listening behaviour.
///
/// Settings are persisted locally through [SettingsProvider]. Actual
/// microphone access and foreground-service execution are handled by Android.
class BackgroundSettingsScreen extends StatefulWidget {
  const BackgroundSettingsScreen({super.key});

  @override
  State<BackgroundSettingsScreen> createState() =>
      _BackgroundSettingsScreenState();
}

class _BackgroundSettingsScreenState extends State<BackgroundSettingsScreen>
    with WidgetsBindingObserver {
  static const List<String> _requiredPermissionIds = [
    'microphone',
    'foreground_service_microphone',
    'post_notifications',
  ];

  late final BackgroundService _backgroundService;

  StreamSubscription<BackgroundServiceEvent>? _eventSubscription;
  SettingsProvider? _settingsProvider;
  PermissionsProvider? _permissionsProvider;

  bool _initialized = false;
  bool _initializing = false;
  bool _saving = false;
  bool _refreshing = false;
  bool _startingOrStopping = false;

  bool _wakeWordEnabled = false;
  bool _backgroundListeningEnabled = false;
  bool _autoResumeListening = false;
  bool _activationFeedbackEnabled = true;

  BackgroundServiceStatus _serviceStatus =
      BackgroundServiceStatus.stopped;
  String? _serviceMessage;
  String? _serviceError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _backgroundService = BackgroundService();
    _serviceStatus = _backgroundService.status;
    _backgroundService.statusNotifier.addListener(_handleServiceStatus);
    _backgroundService.errorNotifier.addListener(_handleServiceError);

    _eventSubscription = _backgroundService.events.listen(
      _handleBackgroundEvent,
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _serviceError = error.toString());
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _settingsProvider ??= context.read<SettingsProvider>();

    // PermissionsProvider is optional here because some app entry points
    // may open this screen before the Permission Centre is registered.
    _permissionsProvider ??=
        Provider.of<PermissionsProvider?>(context, listen: false);

    if (!_initialized && !_initializing) {
      _initializeScreen();
    }
  }

  Future<void> _initializeScreen() async {
    if (_initializing || !mounted) return;

    _initializing = true;
    final settings = _settingsProvider;

    try {
      if (settings == null) {
        if (mounted) {
          setState(() {
            _serviceError = 'Settings provider is not available.';
            _initialized = true;
          });
        }
        return;
      }

      if (!settings.isInitialized) {
        final settingsLoaded = await settings.initialize();
        if (!settingsLoaded && settings.settings == null) {
          if (mounted) {
            setState(() {
              _serviceError = settings.errorMessage ??
                  'Unable to load saved background settings.';
              _initialized = true;
            });
          }
          return;
        }
      }

      if (!mounted) return;

      if (settings.settings != null) {
        _loadSettings(settings);
      }

      final serviceResult = await _backgroundService.initialize();

      if (!mounted) return;

      setState(() {
        _serviceStatus = serviceResult.status;
        _serviceMessage = serviceResult.message;
        _serviceError = serviceResult.success ? null : serviceResult.message;
        _initialized = true;
      });

      await _refreshPermissions();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _serviceError = 'Unable to initialize background settings: $error';
        _initialized = true;
      });
    } finally {
      _initializing = false;
    }
  }

  void _loadSettings(SettingsProvider provider) {
    if (!mounted) return;

    setState(() {
      _wakeWordEnabled = provider.wakeWordEnabled;
      _backgroundListeningEnabled =
          provider.backgroundListeningEnabled;
      _autoResumeListening = provider.autoResumeListening;
      _activationFeedbackEnabled =
          provider.activationFeedbackEnabled;
    });
  }

  void _handleServiceStatus() {
    if (!mounted) return;
    setState(() {
      _serviceStatus = _backgroundService.statusNotifier.value;
    });
  }

  void _handleServiceError() {
    if (!mounted) return;
    setState(() {
      _serviceError = _backgroundService.errorNotifier.value;
    });
  }

  void _handleBackgroundEvent(BackgroundServiceEvent event) {
    if (!mounted) return;

    setState(() {
      _serviceMessage = event.message;
      if (event.type == BackgroundServiceEventType.microphoneError ||
          event.type == BackgroundServiceEventType.permissionRequired ||
          event.type == BackgroundServiceEventType.serviceError) {
        _serviceError = event.message ?? 'Background service error.';
      } else if (event.type == BackgroundServiceEventType.started ||
          event.type == BackgroundServiceEventType.resumed) {
        _serviceError = null;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAfterReturningFromSettings();
    }
  }

  Future<void> _refreshAfterReturningFromSettings() async {
    await _refreshPermissions();
    if (!mounted) return;

    final result = await _backgroundService.refreshStatus();
    if (!mounted) return;

    setState(() {
      _serviceStatus = result.status;
      if (result.success) {
        _serviceMessage = result.message;
        _serviceError = null;
      } else {
        _serviceError = result.message;
      }
    });
  }

  Future<void> _refreshPermissions() async {
    final permissions = _permissionsProvider;
    if (permissions == null) return;

    try {
      await permissions.refreshPermissions();
    } catch (_) {
      // The permission centre keeps its own error state. Do not prevent
      // the user from viewing or changing the background preferences.
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
          isError ? AppColors.error : AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _saveSettings() async {
    if (_saving || _startingOrStopping) return;

    final provider = _settingsProvider;
    if (provider == null) {
      _showMessage('Settings are not available yet.', isError: true);
      return;
    }

    setState(() => _saving = true);

    try {
      final success = await provider.updateWakeWordSettings(
        wakeWordEnabled: _wakeWordEnabled,
        backgroundListeningEnabled: _backgroundListeningEnabled,
        autoResumeListening: _autoResumeListening,
        activationFeedbackEnabled: _activationFeedbackEnabled,
      );

      if (!mounted) return;

      if (!success) {
        _showMessage(
          provider.errorMessage ?? 'Unable to save background settings.',
          isError: true,
        );
        return;
      }

      _showMessage('Background settings saved.');

      // Saving preferences does not silently start the microphone service.
      // The user must explicitly tap Start listening.
      if (!_backgroundListeningEnabled || !_wakeWordEnabled) {
        if (_backgroundService.isRunning ||
            _backgroundService.isPaused) {
          await _stopService(showResult: false);
        }
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to save settings: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startListening() async {
    if (_startingOrStopping || _saving) return;

    final provider = _settingsProvider;
    if (provider == null) return;

    if (!_wakeWordEnabled || !_backgroundListeningEnabled) {
      _showMessage(
        'Enable both wake-word detection and background listening, then save.',
        isError: true,
      );
      return;
    }

    setState(() => _startingOrStopping = true);

    try {
      // Persist the user's explicit choices before asking Android to start.
      final saved = await provider.updateWakeWordSettings(
        wakeWordEnabled: _wakeWordEnabled,
        backgroundListeningEnabled: _backgroundListeningEnabled,
        autoResumeListening: _autoResumeListening,
        activationFeedbackEnabled: _activationFeedbackEnabled,
      );

      if (!mounted) return;

      if (!saved) {
        _showMessage(
          provider.errorMessage ?? 'Could not save listening preferences.',
          isError: true,
        );
        return;
      }

      await _refreshPermissions();

      final missingPermissions = _getMissingRequiredPermissions();
      if (missingPermissions.isNotEmpty) {
        _showMessage(
          'Grant the required permissions before starting background listening.',
          isError: true,
        );
        return;
      }

      final initialized = await _backgroundService.initialize();
      if (!initialized.success) {
        _showMessage(
          initialized.message ?? 'Background service is unavailable.',
          isError: true,
        );
        return;
      }

      final result = await _backgroundService.startListening(
        configuration: BackgroundServiceConfiguration(
          assistantName: provider.assistantName,
          wakePhrase: provider.wakePhrase,
          languageCode: provider.textToSpeechLanguage,
          voiceGender: provider.voiceGender,
          speechSpeed: provider.speechSpeed,
          backgroundListeningEnabled: true,
          wakeWordEnabled: true,
          speechEnabled: provider.voiceEnabled,
        ),
      );

      if (!mounted) return;

      setState(() {
        _serviceStatus = result.status;
        _serviceMessage = result.message;
        _serviceError = result.success ? null : result.message;
      });

      _showMessage(
        result.message ??
            (result.success
                ? 'Kutty background listening started.'
                : 'Could not start background listening.'),
        isError: !result.success,
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to start background listening: $error',
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _startingOrStopping = false);
    }
  }

  Future<void> _pauseListening() async {
    if (_startingOrStopping) return;
    setState(() => _startingOrStopping = true);

    try {
      final result = await _backgroundService.pauseListening();
      if (!mounted) return;

      setState(() {
        _serviceStatus = result.status;
        _serviceMessage = result.message;
        _serviceError = result.success ? null : result.message;
      });

      _showMessage(
        result.message ?? 'Unable to pause listening.',
        isError: !result.success,
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to pause listening: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _startingOrStopping = false);
    }
  }

  Future<void> _resumeListening() async {
    if (_startingOrStopping) return;
    setState(() => _startingOrStopping = true);

    try {
      final result = await _backgroundService.resumeListening();
      if (!mounted) return;

      setState(() {
        _serviceStatus = result.status;
        _serviceMessage = result.message;
        _serviceError = result.success ? null : result.message;
      });

      _showMessage(
        result.message ?? 'Unable to resume listening.',
        isError: !result.success,
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to resume listening: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _startingOrStopping = false);
    }
  }

  Future<void> _stopService({bool showResult = true}) async {
    if (_startingOrStopping) return;

    setState(() => _startingOrStopping = true);

    try {
      final result = await _backgroundService.stopListening();
      if (!mounted) return;

      setState(() {
        _serviceStatus = result.status;
        _serviceMessage = result.message;
        _serviceError = result.success ? null : result.message;
      });

      if (showResult) {
        _showMessage(
          result.message ?? 'Unable to stop listening.',
          isError: !result.success,
        );
      }
    } catch (error) {
      if (mounted && showResult) {
        _showMessage('Unable to stop listening: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _startingOrStopping = false);
    }
  }

  List<String> _getMissingRequiredPermissions() {
    final permissions = _permissionsProvider;
    if (permissions == null) {
      // Native Android performs the authoritative permission check when the
      // service starts. Do not infer that permissions are granted.
      return const [];
    }

    return _requiredPermissionIds.where((id) {
      final permission = permissions.getPermission(id);
      return permission == null || !permission.isGranted;
    }).toList(growable: false);
  }

  Future<void> _handlePermissionAction(String permissionId) async {
    final permissions = _permissionsProvider;
    if (permissions == null) {
      _showMessage(
        'Open Permission Centre to manage this Android permission.',
        isError: true,
      );
      return;
    }

    final permission = permissions.getPermission(permissionId);
    if (permission == null) {
      _showMessage(
        'This permission is not available in the Permission Centre.',
        isError: true,
      );
      return;
    }

    if (permission.canRequest) {
      await permissions.requestPermission(permissionId);
    } else {
      await permissions.openPermissionSettings(permissionId);
    }

    await _refreshPermissions();

    if (!mounted) return;
    final updated = permissions.getPermission(permissionId);
    _showMessage(
      updated?.isGranted == true
          ? '${updated!.title} permission is enabled.'
          : 'Check ${permission.title} in Android settings.',
      isError: updated?.isGranted != true,
    );
  }

  Future<void> _refreshAll() async {
    if (_refreshing || _saving || _startingOrStopping) return;
    setState(() => _refreshing = true);

    try {
      final provider = _settingsProvider;
      if (provider != null) {
        final success = await provider.refreshSettings();
        if (success && mounted) _loadSettings(provider);
      }

      await _refreshPermissions();

      final serviceResult = await _backgroundService.refreshStatus();
      if (!mounted) return;

      setState(() {
        _serviceStatus = serviceResult.status;
        _serviceMessage = serviceResult.message;
        _serviceError =
        serviceResult.success ? null : serviceResult.message;
      });

      _showMessage(
        serviceResult.success
            ? 'Background settings refreshed.'
            : serviceResult.message ?? 'Unable to refresh service status.',
        isError: !serviceResult.success,
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to refresh settings: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backgroundService.statusNotifier.removeListener(_handleServiceStatus);
    _backgroundService.errorNotifier.removeListener(_handleServiceError);
    _eventSubscription?.cancel();
    _backgroundService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, provider, _) {
        if (!_initialized &&
            (provider.isLoading || _initializing || !provider.isInitialized)) {
          return Scaffold(
            backgroundColor: AppColors.scaffoldBackground,
            appBar: _buildAppBar(),
            body: const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (provider.hasError && !provider.isInitialized) {
          return Scaffold(
            backgroundColor: AppColors.scaffoldBackground,
            appBar: _buildAppBar(),
            body: _buildErrorState(provider),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: _buildAppBar(),
          body: Stack(
            children: [
              RefreshIndicator(
                onRefresh: _refreshAll,
                color: AppColors.primary,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 34),
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 16),
                    _buildServiceStatusCard(),
                    const SizedBox(height: 15),
                    _buildListeningControls(),
                    const SizedBox(height: 15),
                    _buildPermissionCard(),
                    const SizedBox(height: 15),
                    _buildBehaviourCard(),
                    const SizedBox(height: 15),
                    _buildImportantInformation(),
                  ],
                ),
              ),
              if (_saving || _refreshing || _startingOrStopping)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    color: AppColors.primary,
                    backgroundColor: AppColors.lavenderBackground,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.scaffoldBackground,
      elevation: 0,
      title: const Text(
        'Background Settings',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refreshing || _saving || _startingOrStopping
              ? null
              : _refreshAll,
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kutty in the background',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Choose when Kutty can listen for your wake phrase while you use other apps.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 60,
            width: 60,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.settings_voice_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServiceStatusCard() {
    final isActive = _serviceStatus == BackgroundServiceStatus.running;
    final isPaused = _serviceStatus == BackgroundServiceStatus.paused;
    final color = isActive
        ? AppColors.success
        : isPaused
        ? AppColors.secondary
        : _serviceStatus == BackgroundServiceStatus.error
        ? AppColors.error
        : AppColors.textSecondary;

    final label = switch (_serviceStatus) {
      BackgroundServiceStatus.running => 'Listening',
      BackgroundServiceStatus.starting => 'Starting',
      BackgroundServiceStatus.paused => 'Paused',
      BackgroundServiceStatus.stopping => 'Stopping',
      BackgroundServiceStatus.unavailable => 'Unavailable',
      BackgroundServiceStatus.error => 'Needs attention',
      BackgroundServiceStatus.stopped => 'Stopped',
    };

    return _sectionCard(
      icon: Icons.radar_rounded,
      title: 'Background service status',
      subtitle: 'Live status reported by the Android service.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 10,
                width: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                _backgroundService.isListening ? 'MIC ACTIVE' : 'MIC NOT ACTIVE',
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if ((_serviceMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _serviceMessage!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
          if ((_serviceError ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _serviceError!,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildServiceActionButtons(),
        ],
      ),
    );
  }

  Widget _buildServiceActionButtons() {
    final busy = _startingOrStopping || _saving;
    final running = _serviceStatus == BackgroundServiceStatus.running;
    final paused = _serviceStatus == BackgroundServiceStatus.paused;

    if (running) {
      return Row(
        children: [
          Expanded(
            child: _actionButton(
              label: 'Pause',
              icon: Icons.pause_rounded,
              onPressed: busy ? null : _pauseListening,
              outlined: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _actionButton(
              label: 'Stop',
              icon: Icons.stop_rounded,
              onPressed: busy ? null : _stopService,
            ),
          ),
        ],
      );
    }

    if (paused) {
      return Row(
        children: [
          Expanded(
            child: _actionButton(
              label: 'Resume',
              icon: Icons.play_arrow_rounded,
              onPressed: busy ? null : _resumeListening,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _actionButton(
              label: 'Stop',
              icon: Icons.stop_rounded,
              onPressed: busy ? null : _stopService,
              outlined: true,
            ),
          ),
        ],
      );
    }

    return _actionButton(
      label: _startingOrStopping ? 'Starting…' : 'Start listening',
      icon: Icons.mic_rounded,
      onPressed: busy ? null : _startListening,
    );
  }

  Widget _buildListeningControls() {
    return _sectionCard(
      icon: Icons.tune_rounded,
      title: 'Listening preferences',
      subtitle: 'These choices are saved on this device.',
      child: Column(
        children: [
          _switchTile(
            title: 'Wake-word detection',
            subtitle: 'Allow Kutty to respond to your configured wake phrase.',
            value: _wakeWordEnabled,
            onChanged: (value) {
              setState(() => _wakeWordEnabled = value);
            },
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Background listening',
            subtitle:
            'Allow the Android foreground service to listen while Kutty is not on screen.',
            value: _backgroundListeningEnabled,
            onChanged: (value) {
              setState(() => _backgroundListeningEnabled = value);
            },
          ),
          const SizedBox(height: 5),
          _saveButton(
            label: 'Save listening preferences',
            loading: _saving,
            onPressed: _saving || _startingOrStopping ? null : _saveSettings,
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard() {
    final permissions = _permissionsProvider;

    return _sectionCard(
      icon: Icons.verified_user_outlined,
      title: 'Required Android access',
      subtitle:
      'Check these permissions before starting the microphone foreground service.',
      child: Column(
        children: [
          for (final item in const [
            (
            id: 'microphone',
            title: 'Microphone',
            detail: 'Required to detect your voice and wake phrase.',
            ),
            (
            id: 'foreground_service_microphone',
            title: 'Microphone foreground service',
            detail: 'Allows supported microphone foreground-service operation.',
            ),
            (
            id: 'post_notifications',
            title: 'Notifications',
            detail: 'Shows the persistent notification while listening.',
            ),
            (
            id: 'battery_optimization',
            title: 'Battery optimization',
            detail: 'Optional device setting that may improve reliability.',
            ),
          ])
            _permissionRow(
              id: item.id,
              title: item.title,
              detail: item.detail,
              model: permissions?.getPermission(item.id),
              optional: item.id == 'battery_optimization',
            ),
        ],
      ),
    );
  }

  Widget _permissionRow({
    required String id,
    required String title,
    required String detail,
    required AppPermissionModel? model,
    bool optional = false,
  }) {
    final granted = model?.isGranted == true;
    final statusText = model == null
        ? 'Not checked'
        : granted
        ? 'Granted'
        : model.status.name.replaceAll('_', ' ');

    final statusColor = granted
        ? AppColors.success
        : model == null
        ? AppColors.textTertiary
        : AppColors.error;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : Icons.info_outline_rounded,
            color: statusColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  optional ? '$statusText • Optional' : statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (model != null && !granted)
            TextButton(
              onPressed: _startingOrStopping || _saving
                  ? null
                  : () => _handlePermissionAction(id),
              child: Text(
                model.canRequest ? 'Allow' : 'Open',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else if (model == null)
            IconButton(
              tooltip: 'Check permission',
              onPressed: _refreshPermissions,
              icon: const Icon(
                Icons.refresh_rounded,
                color: AppColors.textSecondary,
                size: 18,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBehaviourCard() {
    return _sectionCard(
      icon: Icons.more_time_rounded,
      title: 'Background behaviour',
      subtitle: 'Optional behaviour for supported Android devices.',
      child: Column(
        children: [
          _switchTile(
            title: 'Resume after interruption',
            subtitle:
            'Ask the native service to resume listening after supported interruptions.',
            value: _autoResumeListening,
            onChanged: (value) {
              setState(() => _autoResumeListening = value);
            },
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Activation feedback',
            subtitle:
            'Allow the service to provide feedback when the wake phrase is detected.',
            value: _activationFeedbackEnabled,
            onChanged: (value) {
              setState(() => _activationFeedbackEnabled = value);
            },
          ),
          const SizedBox(height: 5),
          _saveButton(
            label: 'Save behaviour settings',
            loading: _saving,
            onPressed: _saving || _startingOrStopping ? null : _saveSettings,
          ),
        ],
      ),
    );
  }

  Widget _buildImportantInformation() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.blueBackground,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppColors.secondary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Background listening starts only after you enable and save the settings, grant the required Android access, and tap Start listening. Android may stop or restrict microphone services depending on OS version, battery policy, app state, and device manufacturer. Battery optimization access is optional and does not guarantee uninterrupted operation. Locked-screen behaviour is subject to Android restrictions.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _switchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: _saving || _startingOrStopping ? null : onChanged,
      activeTrackColor: AppColors.primary,
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 10,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _saveButton({
    required String label,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 45,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
          AppColors.primary.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: loading
            ? const SizedBox(
          height: 19,
          width: 19,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool outlined = false,
  }) {
    return SizedBox(
      height: 44,
      child: outlined
          ? OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      )
          : FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(SettingsProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.settings_voice_outlined,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 13),
            const Text(
              'Unable to load background settings',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _initializeScreen,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
