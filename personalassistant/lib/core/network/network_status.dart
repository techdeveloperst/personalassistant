
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Describes the actual network state of the device.
enum NetworkStatus {
  /// Network state has not yet been determined.
  unknown,

  /// No active network interface is available.
  offline,

  /// A network interface is connected, but internet access
  /// could not be verified.
  noInternet,

  /// Internet access has been verified.
  online,
}

/// Describes the active network connection type.
enum NetworkConnectionType {
  none,
  wifi,
  mobile,
  ethernet,
  vpn,
  bluetooth,
  other,
  unknown,
}

/// Provides network status information for the application.
///
/// This class distinguishes between:
/// - Device network connectivity.
/// - Actual internet reachability.
///
/// Local-first features must not depend on NetworkStatus.online.
class NetworkStatusService {
  NetworkStatusService({
    Connectivity? connectivity,
    http.Client? httpClient,
    this.internetCheckUrl = 'https://connectivitycheck.gstatic.com/generate_204',
    this.checkInterval = const Duration(seconds: 30),
    this.requestTimeout = const Duration(seconds: 5),
  })  : _connectivity = connectivity ?? Connectivity(),
        _httpClient = httpClient ?? http.Client();

  final Connectivity _connectivity;
  final http.Client _httpClient;

  /// Endpoint used to verify internet reachability.
  ///
  /// The endpoint should return HTTP 204 when reachable.
  final String internetCheckUrl;

  /// Periodic interval for refreshing internet reachability.
  final Duration checkInterval;

  /// Maximum time allowed for an internet check.
  final Duration requestTimeout;

  final ValueNotifier<NetworkStatus> status =
  ValueNotifier<NetworkStatus>(NetworkStatus.unknown);

  final ValueNotifier<NetworkConnectionType> connectionType =
  ValueNotifier<NetworkConnectionType>(
    NetworkConnectionType.unknown,
  );

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  Timer? _periodicTimer;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isChecking = false;

  /// Returns the current network status.
  NetworkStatus get currentStatus => status.value;

  /// Returns the current connection type.
  NetworkConnectionType get currentConnectionType =>
      connectionType.value;

  /// True only when internet reachability has been verified.
  bool get isOnline => currentStatus == NetworkStatus.online;

  /// True when there is no active network interface.
  bool get isOffline => currentStatus == NetworkStatus.offline;

  /// True when connected to a network but internet is unavailable.
  bool get hasNoInternet =>
      currentStatus == NetworkStatus.noInternet;

  /// True when the state has not yet been determined.
  bool get isUnknown => currentStatus == NetworkStatus.unknown;

  /// Initializes network monitoring.
  ///
  /// Call this once during application startup.
  Future<void> initialize() async {
    if (_isInitialized || _isDisposed) return;

    _isInitialized = true;

    try {
      final initialResults = await _connectivity.checkConnectivity();

      await _updateFromConnectivity(initialResults);

      _connectivitySubscription =
          _connectivity.onConnectivityChanged.listen(
                (results) {
              _updateFromConnectivity(results);
            },
            onError: (Object error, StackTrace stackTrace) {
              _setUnknown();
              debugPrint('Network monitoring error: $error');
            },
          );

      _periodicTimer = Timer.periodic(
        checkInterval,
            (_) {
          refresh();
        },
      );
    } catch (error, stackTrace) {
      _setUnknown();

      debugPrint('Network initialization error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Manually refreshes the network status.
  Future<NetworkStatus> refresh() async {
    if (_isDisposed) return NetworkStatus.unknown;

    try {
      final results = await _connectivity.checkConnectivity();

      await _updateFromConnectivity(results);

      return currentStatus;
    } catch (error, stackTrace) {
      debugPrint('Network refresh error: $error');
      debugPrintStack(stackTrace: stackTrace);

      _setUnknown();

      return NetworkStatus.unknown;
    }
  }

  /// Checks whether the device has a network connection.
  ///
  /// This checks connectivity only, not actual internet access.
  Future<bool> hasNetworkConnection() async {
    if (_isDisposed) return false;

    try {
      final results = await _connectivity.checkConnectivity();

      return _hasActiveConnection(results);
    } catch (error) {
      debugPrint('Connection check error: $error');
      return false;
    }
  }

  /// Verifies actual internet reachability.
  ///
  /// A successful response must be HTTP 204.
  /// A captive portal or failed request is treated as no internet.
  Future<bool> checkInternetAccess() async {
    if (_isDisposed) return false;

    try {
      final uri = Uri.parse(internetCheckUrl);

      final response = await _httpClient
          .get(
        uri,
        headers: const {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      )
          .timeout(requestTimeout);

      return response.statusCode == 204;
    } on TimeoutException {
      return false;
    } catch (error) {
      debugPrint('Internet reachability check failed: $error');
      return false;
    }
  }

  /// Processes a connectivity change and updates the status.
  Future<void> _updateFromConnectivity(
      List<ConnectivityResult> results,
      ) async {
    if (_isDisposed) return;

    _updateConnectionType(results);

    if (!_hasActiveConnection(results)) {
      status.value = NetworkStatus.offline;
      return;
    }

    await _verifyInternetAccess();
  }

  /// Verifies internet access and updates the state.
  Future<void> _verifyInternetAccess() async {
    if (_isDisposed || _isChecking) return;

    _isChecking = true;

    try {
      final hasInternet = await checkInternetAccess();

      if (_isDisposed) return;

      status.value = hasInternet
          ? NetworkStatus.online
          : NetworkStatus.noInternet;
    } finally {
      _isChecking = false;
    }
  }

  /// Checks if at least one active network interface exists.
  bool _hasActiveConnection(List<ConnectivityResult> results) {
    return results.any(
          (result) => result != ConnectivityResult.none,
    );
  }

  /// Updates the current connection type.
  void _updateConnectionType(List<ConnectivityResult> results) {
    if (results.isEmpty ||
        results.every((result) => result == ConnectivityResult.none)) {
      connectionType.value = NetworkConnectionType.none;
      return;
    }

    if (results.contains(ConnectivityResult.wifi)) {
      connectionType.value = NetworkConnectionType.wifi;
    } else if (results.contains(ConnectivityResult.mobile)) {
      connectionType.value = NetworkConnectionType.mobile;
    } else if (results.contains(ConnectivityResult.ethernet)) {
      connectionType.value = NetworkConnectionType.ethernet;
    } else if (results.contains(ConnectivityResult.vpn)) {
      connectionType.value = NetworkConnectionType.vpn;
    } else if (results.contains(ConnectivityResult.bluetooth)) {
      connectionType.value = NetworkConnectionType.bluetooth;
    } else if (results.contains(ConnectivityResult.other)) {
      connectionType.value = NetworkConnectionType.other;
    } else {
      connectionType.value = NetworkConnectionType.unknown;
    }
  }

  void _setUnknown() {
    if (_isDisposed) return;

    status.value = NetworkStatus.unknown;
    connectionType.value = NetworkConnectionType.unknown;
  }

  /// Returns a user-friendly network status message.
  String get statusMessage {
    switch (currentStatus) {
      case NetworkStatus.unknown:
        return 'Checking internet connection...';

      case NetworkStatus.offline:
        return 'You are offline. Local features are still available.';

      case NetworkStatus.noInternet:
        return 'Connected to a network, but internet is unavailable.';

      case NetworkStatus.online:
        return 'You are connected to the internet.';
    }
  }

  /// Indicates whether an internet-dependent operation can be attempted.
  ///
  /// This does not guarantee the remote server is available.
  bool get canAttemptOnlineOperation =>
      currentStatus == NetworkStatus.online;

  /// Cleans up timers, subscriptions and notifiers.
  void dispose() {
    if (_isDisposed) return;

    _isDisposed = true;

    _periodicTimer?.cancel();
    _connectivitySubscription?.cancel();

    status.dispose();
    connectionType.dispose();

    _httpClient.close();
  }
}
