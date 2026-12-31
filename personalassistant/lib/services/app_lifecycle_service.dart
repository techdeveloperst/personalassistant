import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'background_service.dart';

/// Callback invoked whenever the application lifecycle state changes.
typedef LifecycleTransitionCallback = FutureOr<void> Function(
    AppLifecycleState previousState,
    AppLifecycleState currentState,
    );

/// Callback invoked when the application enters the foreground.
typedef LifecycleForegroundCallback = FutureOr<void> Function();

/// Callback invoked when the application enters the background.
typedef LifecycleBackgroundCallback = FutureOr<void> Function();

/// Callback invoked when the application becomes inactive.
typedef LifecycleInactiveCallback = FutureOr<void> Function();

/// Callback invoked when a lifecycle callback throws an error.
typedef LifecycleErrorCallback = void Function(
    Object error,
    StackTrace stackTrace,
    );

/// Central lifecycle manager for the Kutty application.
///
/// Responsibilities:
/// - Observe Flutter application lifecycle changes.
/// - Track foreground, background and inactive states.
/// - Notify registered lifecycle callbacks.
/// - Serialize asynchronous lifecycle callbacks.
/// - Optionally refresh the existing native BackgroundService state when
///   the app returns to the foreground.
///
/// Important background-listening behaviour:
/// - Moving the Flutter app to the background does NOT stop the Android
///   foreground voice service.
/// - Returning to the foreground refreshes the native service state.
/// - This class does not start a duplicate foreground service.
/// - This class does not own or dispose the injected BackgroundService.
///
/// This service does not directly:
/// - Start or stop the microphone.
/// - Stop Android foreground services when the app is paused.
/// - Schedule or cancel alarms.
/// - Close the local database.
class AppLifecycleService with WidgetsBindingObserver {
  AppLifecycleService({
    LifecycleTransitionCallback? onLifecycleChanged,
    LifecycleForegroundCallback? onForeground,
    LifecycleBackgroundCallback? onBackground,
    LifecycleInactiveCallback? onInactive,
    LifecycleErrorCallback? onError,
    BackgroundService? backgroundService,
    bool refreshBackgroundServiceOnResume = true,
  })  : _onLifecycleChanged = onLifecycleChanged,
        _onForeground = onForeground,
        _onBackground = onBackground,
        _onInactive = onInactive,
        _onError = onError,
        _backgroundService = backgroundService,
        _refreshBackgroundServiceOnResume =
            refreshBackgroundServiceOnResume;

  final LifecycleTransitionCallback? _onLifecycleChanged;
  final LifecycleForegroundCallback? _onForeground;
  final LifecycleBackgroundCallback? _onBackground;
  final LifecycleInactiveCallback? _onInactive;
  final LifecycleErrorCallback? _onError;

  final BackgroundService? _backgroundService;
  final bool _refreshBackgroundServiceOnResume;

  AppLifecycleState? _currentState;

  bool _isInitialized = false;
  bool _isDisposed = false;

  /// Keeps asynchronous lifecycle callbacks in transition order.
  Future<void> _callbackQueue = Future<void>.value();

  /// Notifies widgets and other listeners about state changes.
  final ValueNotifier<AppLifecycleState?> lifecycleState =
  ValueNotifier<AppLifecycleState?>(null);

  /// Notifies whether the app is currently resumed.
  final ValueNotifier<bool> foregroundNotifier = ValueNotifier<bool>(false);

  /// Notifies whether Flutter considers the app backgrounded.
  final ValueNotifier<bool> backgroundNotifier = ValueNotifier<bool>(false);

  /// Latest observed lifecycle state.
  AppLifecycleState? get currentState => _currentState;

  /// Whether the application is currently resumed and interactive.
  bool get isForeground => _currentState == AppLifecycleState.resumed;

  /// Whether the application is currently in a background state.
  ///
  /// `inactive` is intentionally excluded because it can represent temporary
  /// system UI, permission dialogs or interruptions.
  bool get isBackground {
    final state = _currentState;
    return state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
  }

  /// Whether the application is temporarily inactive.
  bool get isInactive => _currentState == AppLifecycleState.inactive;

  bool get isInitialized => _isInitialized;
  bool get isDisposed => _isDisposed;

  /// Initializes lifecycle observation.
  ///
  /// Call once during application startup. The initial state is read from
  /// WidgetsBinding. No foreground/background callbacks are executed during
  /// initialization.
  void initialize() {
    if (_isDisposed) {
      throw StateError(
        'AppLifecycleService has already been disposed.',
      );
    }

    if (_isInitialized) return;

    WidgetsBinding.instance.addObserver(this);

    _currentState = WidgetsBinding.instance.lifecycleState;
    lifecycleState.value = _currentState;
    foregroundNotifier.value =
        _currentState == AppLifecycleState.resumed;
    backgroundNotifier.value = _isBackgroundStateOrNull(_currentState);

    _isInitialized = true;
  }

  /// Receives lifecycle changes from Flutter.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed || !_isInitialized) return;

    final previousState = _currentState;
    if (previousState == state) return;

    _currentState = state;
    lifecycleState.value = state;
    foregroundNotifier.value = state == AppLifecycleState.resumed;
    backgroundNotifier.value = _isBackgroundState(state);

    _enqueueCallbacks(
      previousState: previousState,
      currentState: state,
    );
  }

  /// Adds lifecycle callbacks to a sequential queue.
  ///
  /// This prevents asynchronous callbacks from different lifecycle
  /// transitions from executing concurrently.
  void _enqueueCallbacks({
    required AppLifecycleState? previousState,
    required AppLifecycleState currentState,
  }) {
    _callbackQueue = _callbackQueue.then((_) async {
      if (_isDisposed) return;

      try {
        if (previousState != null) {
          await _onLifecycleChanged?.call(
            previousState,
            currentState,
          );
        }

        if (_isDisposed) return;

        if (currentState == AppLifecycleState.resumed &&
            previousState != AppLifecycleState.resumed) {
          await _handleForeground();
        } else if (_isBackgroundState(currentState) &&
            previousState != null &&
            !_isBackgroundState(previousState)) {
          await _handleBackground();
        } else if (currentState == AppLifecycleState.inactive) {
          await _onInactive?.call();
        }
      } catch (error, stackTrace) {
        _reportError(error, stackTrace);
      }
    }).catchError((Object error, StackTrace stackTrace) {
      _reportError(error, stackTrace);
    });
  }

  /// Handles app resume without restarting the native foreground service.
  Future<void> _handleForeground() async {
    if (_isDisposed) return;

    // The Android foreground service can continue while the Flutter UI is
    // backgrounded. Refresh its state when returning instead of starting it
    // again. A not-yet-initialized controller is left untouched.
    final service = _backgroundService;

    if (_refreshBackgroundServiceOnResume &&
        service != null &&
        service.isInitialized &&
        !service.isDisposed) {
      final result = await service.refreshStatus();

      if (!result.success) {
        _reportError(
          StateError(
            result.message ?? 'Unable to refresh background service status.',
          ),
          StackTrace.current,
        );
      }
    }

    if (_isDisposed) return;
    await _onForeground?.call();
  }

  /// Handles app backgrounding.
  ///
  /// Intentionally does not stop or dispose BackgroundService. Android's
  /// foreground service is designed to continue independently of the Flutter
  /// activity, subject to Android permissions and OS restrictions.
  Future<void> _handleBackground() async {
    if (_isDisposed) return;

    await _onBackground?.call();
  }

  bool _isBackgroundState(AppLifecycleState state) {
    return state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
  }

  bool _isBackgroundStateOrNull(AppLifecycleState? state) {
    if (state == null) return false;
    return _isBackgroundState(state);
  }

  /// Reports callback errors without crashing the application.
  void _reportError(Object error, StackTrace stackTrace) {
    if (_onError != null) {
      try {
        _onError!(error, stackTrace);
      } catch (reportingError, reportingStackTrace) {
        debugPrint(
          'AppLifecycleService error handler failed: '
              '$reportingError\n$reportingStackTrace',
        );
      }
    } else {
      debugPrint(
        'AppLifecycleService callback error: '
            '$error\n$stackTrace',
      );
    }
  }

  /// Waits until all already queued lifecycle callbacks finish.
  ///
  /// Useful for controlled shutdown and tests.
  Future<void> waitForPendingCallbacks() async {
    await _callbackQueue;
  }

  /// Removes the lifecycle observer and releases this manager's resources.
  ///
  /// This does not stop the Android foreground service, dispose the injected
  /// BackgroundService, close the database or cancel alarms.
  @mustCallSuper
  void dispose() {
    if (_isDisposed) return;

    if (_isInitialized) {
      WidgetsBinding.instance.removeObserver(this);
    }

    _isDisposed = true;
    _isInitialized = false;

    lifecycleState.dispose();
    foregroundNotifier.dispose();
    backgroundNotifier.dispose();
  }
}
