import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Overall network and internet availability.
enum ConnectivityStatus {
  unknown,
  offline,
  noInternet,
  online,
}

/// Type of network currently connected to the device.
enum ConnectionType {
  none,
  wifi,
  mobile,
  ethernet,
  vpn,
  bluetooth,
  other,
  multiple,
}

/// Central connectivity service for the Kutty application.
///
/// Responsibilities:
/// - Monitor Wi-Fi and mobile network changes.
/// - Check actual internet reachability.
/// - Distinguish offline from connected-without-internet.
/// - Periodically refresh internet availability.
/// - Expose reactive status notifiers and streams.
///
/// Important:
/// connectivity_plus detects network connectivity, but does not
/// independently guarantee that the internet is reachable.
///
/// This service performs a real HTTP request to verify internet access.
class ConnectivityService {
  ConnectivityService({
    Connectivity? connectivity,
    http.Client? httpClient,
    this.checkInterval = const Duration(seconds: 30),
    this.checkTimeout = const Duration(seconds: 5),
    this.internetCheckUrl =
    'https://connectivitycheck.gstatic.com/generate_204',
  })  : _connectivity = connectivity ?? Connectivity(),
        _httpClient = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null;

  final Connectivity _connectivity;
  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// How frequently actual internet availability is checked.
  final Duration checkInterval;

  /// Maximum time allowed for an internet check.
  final Duration checkTimeout;

  /// Endpoint used to verify internet reachability.
  ///
  /// A successful response must have HTTP status 204.
  final String internetCheckUrl;

  ConnectivityStatus _status = ConnectivityStatus.unknown;
  ConnectionType _connectionType = ConnectionType.none;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isChecking = false;

  DateTime? _lastCheckedAt;
  String? _lastError;

  Timer? _periodicTimer;
  StreamSubscription<List<ConnectivityResult>>?
  _connectivitySubscription;

  /// Reactive overall internet status.
  final ValueNotifier<ConnectivityStatus> statusNotifier =
  ValueNotifier<ConnectivityStatus>(
    ConnectivityStatus.unknown,
  );

  /// Reactive connection type.
  final ValueNotifier<ConnectionType> connectionTypeNotifier =
  ValueNotifier<ConnectionType>(
    ConnectionType.none,
  );

  /// Reactive internet availability.
  final ValueNotifier<bool> hasInternetNotifier =
  ValueNotifier<bool>(false);

  /// Reactive error information.
  final ValueNotifier<String?> errorNotifier =
  ValueNotifier<String?>(null);

  /// Stream of overall connectivity status changes.
  final StreamController<ConnectivityStatus> _statusController =
  StreamController<ConnectivityStatus>.broadcast();

  /// Stream of connection type changes.
  final StreamController<ConnectionType> _typeController =
  StreamController<ConnectionType>.broadcast();

  Stream<ConnectivityStatus> get statusStream =>
      _statusController.stream;

  Stream<ConnectionType> get connectionTypeStream =>
      _typeController.stream;

  ConnectivityStatus get status => _status;

  ConnectionType get connectionType => _connectionType;

  bool get hasInternet => _status == ConnectivityStatus.online;

  bool get isOffline => _status == ConnectivityStatus.offline;

  bool get hasNoInternet =>
      _status == ConnectivityStatus.noInternet;

  bool get isUnknown => _status == ConnectivityStatus.unknown;

  bool get isInitialized => _isInitialized;

  bool get isDisposed => _isDisposed;

  DateTime? get lastCheckedAt => _lastCheckedAt;

  String? get lastError => _lastError;

  /// Human-readable connection status.
  String get statusMessage {
    switch (_status) {
      case ConnectivityStatus.unknown:
        return 'Checking internet connection...';

      case ConnectivityStatus.offline:
        return 'You are offline. No network connection.';

      case ConnectivityStatus.noInternet:
        return 'Connected to a network, but internet is unavailable.';

      case ConnectivityStatus.online:
        return 'Internet connection is available.';
    }
  }

  /// Human-readable network type.
  String get connectionTypeMessage {
    switch (_connectionType) {
      case ConnectionType.none:
        return 'No network';

      case ConnectionType.wifi:
        return 'Wi-Fi connected';

      case ConnectionType.mobile:
        return 'Mobile data connected';

      case ConnectionType.ethernet:
        return 'Ethernet connected';

      case ConnectionType.vpn:
        return 'VPN connected';

      case ConnectionType.bluetooth:
        return 'Bluetooth network';

      case ConnectionType.other:
        return 'Other network';

      case ConnectionType.multiple:
        return 'Multiple networks connected';
    }
  }

  /// Initializes connectivity monitoring.
  ///
  /// Safe to call multiple times.
  ///
  /// The first internet check runs immediately.
  Future<void> initialize() async {
    _ensureNotDisposed();

    if (_isInitialized) {
      return;
    }

    _isInitialized = true;

    _connectivitySubscription =
        _connectivity.onConnectivityChanged.listen(
          _handleConnectivityChange,
          onError: (Object error, StackTrace stackTrace) {
            _setError(
              'Unable to monitor network changes: $error',
            );
          },
        );

    await refresh();

    _startPeriodicChecks();
  }

  /// Handles network changes reported by connectivity_plus.
  Future<void> _handleConnectivityChange(
      List<ConnectivityResult> results,
      ) async {
    if (_isDisposed) {
      return;
    }

    final type = _mapConnectionType(results);

    _setConnectionType(type);

    if (type == ConnectionType.none) {
      _setStatus(ConnectivityStatus.offline);
      _lastCheckedAt = DateTime.now();
      _setError(null);
      return;
    }

    // A network connection exists, but this does not prove internet access.
    // Verify actual internet reachability.
    await refresh();
  }

  /// Manually refreshes the network and internet status.
  ///
  /// Returns the latest ConnectivityStatus.
  Future<ConnectivityStatus> refresh() async {
    if (_isDisposed) {
      return ConnectivityStatus.unknown;
    }

    if (_isChecking) {
      return _status;
    }

    _isChecking = true;

    try {
      final results = await _connectivity.checkConnectivity();

      if (_isDisposed) {
        return ConnectivityStatus.unknown;
      }

      final type = _mapConnectionType(results);

      _setConnectionType(type);

      if (type == ConnectionType.none) {
        _lastCheckedAt = DateTime.now();
        _setError(null);
        _setStatus(ConnectivityStatus.offline);

        return _status;
      }

      final internetAvailable = await _checkInternetAccess();

      if (_isDisposed) {
        return ConnectivityStatus.unknown;
      }

      _lastCheckedAt = DateTime.now();

      if (internetAvailable) {
        _setError(null);
        _setStatus(ConnectivityStatus.online);
      } else {
        _setError('Internet access could not be verified.');
        _setStatus(ConnectivityStatus.noInternet);
      }

      return _status;
    } on Object catch (error) {
      if (_isDisposed) {
        return ConnectivityStatus.unknown;
      }

      _lastCheckedAt = DateTime.now();
      _setError('Connectivity check failed: $error');

      // If we cannot determine the network state, do not falsely
      // report that the device is offline.
      if (_status == ConnectivityStatus.unknown) {
        _setStatus(ConnectivityStatus.unknown);
      }

      return _status;
    } finally {
      _isChecking = false;
    }
  }

  /// Checks actual internet reachability using HTTP.
  ///
  /// Returns true only when the configured endpoint responds with 204.
  Future<bool> _checkInternetAccess() async {
    try {
      final uri = Uri.parse(internetCheckUrl);

      if (!uri.hasScheme ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        _setError('Invalid internet-check URL.');
        return false;
      }

      final response = await _httpClient
          .get(
        uri,
        headers: const {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      )
          .timeout(checkTimeout);

      return response.statusCode == 204;
    } on TimeoutException {
      _setError('Internet check timed out.');
      return false;
    } on http.ClientException catch (error) {
      _setError('Internet request failed: ${error.message}');
      return false;
    } catch (error) {
      _setError('Unable to verify internet access: $error');
      return false;
    }
  }

  /// Starts periodic internet checks.
  void _startPeriodicChecks() {
    _periodicTimer?.cancel();

    if (checkInterval <= Duration.zero) {
      return;
    }

    _periodicTimer = Timer.periodic(
      checkInterval,
          (_) {
        if (!_isDisposed) {
          refresh();
        }
      },
    );
  }

  /// Maps connectivity_plus results to the application's connection type.
  ConnectionType _mapConnectionType(
      List<ConnectivityResult> results,
      ) {
    if (results.isEmpty ||
        results.every(
              (result) => result == ConnectivityResult.none,
        )) {
      return ConnectionType.none;
    }

    final activeResults = results
        .where(
          (result) => result != ConnectivityResult.none,
    )
        .toSet();

    if (activeResults.isEmpty) {
      return ConnectionType.none;
    }

    if (activeResults.length > 1) {
      return ConnectionType.multiple;
    }

    final result = activeResults.first;

    switch (result) {
      case ConnectivityResult.wifi:
        return ConnectionType.wifi;

      case ConnectivityResult.mobile:
        return ConnectionType.mobile;

      case ConnectivityResult.ethernet:
        return ConnectionType.ethernet;

      case ConnectivityResult.vpn:
        return ConnectionType.vpn;

      case ConnectivityResult.bluetooth:
        return ConnectionType.bluetooth;

      case ConnectivityResult.other:
        return ConnectionType.other;

    // Satellite connectivity is supported by newer connectivity_plus
    // versions. Keep the app's public connection types stable by
    // classifying it as another network type.
      case ConnectivityResult.satellite:
        return ConnectionType.other;

      case ConnectivityResult.none:
        return ConnectionType.none;
    }
  }

  /// Updates overall connectivity state.
  void _setStatus(ConnectivityStatus newStatus) {
    if (_status == newStatus) {
      return;
    }

    _status = newStatus;

    if (!_isDisposed) {
      statusNotifier.value = newStatus;
      hasInternetNotifier.value =
          newStatus == ConnectivityStatus.online;

      if (!_statusController.isClosed) {
        _statusController.add(newStatus);
      }
    }
  }

  /// Updates connection type.
  void _setConnectionType(ConnectionType newType) {
    if (_connectionType == newType) {
      return;
    }

    _connectionType = newType;

    if (!_isDisposed) {
      connectionTypeNotifier.value = newType;

      if (!_typeController.isClosed) {
        _typeController.add(newType);
      }
    }
  }

  /// Stores the latest error message.
  void _setError(String? message) {
    _lastError = message;

    if (!_isDisposed) {
      errorNotifier.value = message;
    }
  }

  /// Checks whether internet is available.
  ///
  /// Performs a fresh check rather than relying only on cached status.
  Future<bool> hasInternetConnection() async {
    final result = await refresh();
    return result == ConnectivityStatus.online;
  }

  /// Checks whether the device has any active network connection.
  Future<bool> hasNetworkConnection() async {
    if (_isDisposed) {
      return false;
    }

    try {
      final results = await _connectivity.checkConnectivity();

      return _mapConnectionType(results) != ConnectionType.none;
    } catch (error) {
      _setError('Unable to check network connection: $error');
      return false;
    }
  }

  /// Returns true if the device is currently using Wi-Fi.
  bool get isWifiConnected =>
      _connectionType == ConnectionType.wifi;

  /// Returns true if the device is currently using mobile data.
  bool get isMobileConnected =>
      _connectionType == ConnectionType.mobile;

  /// Returns true if any active network is available.
  bool get hasNetwork =>
      _connectionType != ConnectionType.none;

  /// Stops monitoring and releases resources.
  ///
  /// This does not disable Wi-Fi or mobile data.
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }

    _isDisposed = true;
    _isInitialized = false;

    _periodicTimer?.cancel();
    _periodicTimer = null;

    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;

    if (_ownsHttpClient) {
      _httpClient.close();
    }

    await _statusController.close();
    await _typeController.close();

    statusNotifier.dispose();
    connectionTypeNotifier.dispose();
    hasInternetNotifier.dispose();
    errorNotifier.dispose();
  }

  void _ensureNotDisposed() {
    if (_isDisposed) {
      throw StateError(
        'ConnectivityService has already been disposed.',
      );
    }
  }
}
