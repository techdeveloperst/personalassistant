import 'package:flutter/services.dart';

import '../models/contact_model.dart';

/// Describes the result of a calling operation.
enum CallOperationStatus {
  success,
  invalidNumber,
  permissionDenied,
  permissionPermanentlyDenied,
  userCancelled,
  platformUnavailable,
  platformError,
  unsupported,
}

/// Represents the type of call action.
enum CallActionType {
  dialer,
  directCall,
}

/// Result returned by CallsService.
class CallOperationResult {
  const CallOperationResult({
    required this.status,
    required this.message,
    this.phoneNumber,
    this.actionType,
    this.errorCode,
  });

  final CallOperationStatus status;
  final String message;
  final String? phoneNumber;
  final CallActionType? actionType;
  final String? errorCode;

  bool get isSuccess => status == CallOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory CallOperationResult.success({
    required String phoneNumber,
    required CallActionType actionType,
    String? message,
  }) {
    return CallOperationResult(
      status: CallOperationStatus.success,
      phoneNumber: phoneNumber,
      actionType: actionType,
      message: message ??
          (actionType == CallActionType.dialer
              ? 'Dialer opened successfully.'
              : 'Call started successfully.'),
    );
  }

  factory CallOperationResult.failure({
    required CallOperationStatus status,
    required String message,
    String? phoneNumber,
    CallActionType? actionType,
    String? errorCode,
  }) {
    return CallOperationResult(
      status: status,
      message: message,
      phoneNumber: phoneNumber,
      actionType: actionType,
      errorCode: errorCode,
    );
  }
}

/// Android call permission state.
enum CallPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
}

/// Contract for native Android calling operations.
///
/// The implementation communicates with Kotlin through a MethodChannel.
abstract class CallsPlatform {
  Future<CallPermissionStatus> checkCallPermission();

  Future<CallPermissionStatus> requestCallPermission();

  Future<bool> canOpenDialer();

  Future<void> openDialer(String phoneNumber);

  Future<void> makeDirectCall(String phoneNumber);
}

/// Default Flutter-to-Android implementation.
///
/// The corresponding Kotlin MethodChannel implementation must expose:
/// - checkCallPermission
/// - requestCallPermission
/// - canOpenDialer
/// - openDialer
/// - makeDirectCall
class MethodChannelCallsPlatform implements CallsPlatform {
  MethodChannelCallsPlatform({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(
    'com.personalassistant.kutty/calls',
  );

  final MethodChannel _channel;

  @override
  Future<CallPermissionStatus> checkCallPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'checkCallPermission',
      );

      return _parsePermissionStatus(result);
    } on MissingPluginException {
      return CallPermissionStatus.unavailable;
    } on PlatformException {
      return CallPermissionStatus.unavailable;
    } catch (_) {
      return CallPermissionStatus.unavailable;
    }
  }

  @override
  Future<CallPermissionStatus> requestCallPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'requestCallPermission',
      );

      return _parsePermissionStatus(result);
    } on MissingPluginException {
      return CallPermissionStatus.unavailable;
    } on PlatformException {
      return CallPermissionStatus.unavailable;
    } catch (_) {
      return CallPermissionStatus.unavailable;
    }
  }

  @override
  Future<bool> canOpenDialer() async {
    try {
      return await _channel.invokeMethod<bool>(
        'canOpenDialer',
      ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openDialer(String phoneNumber) async {
    await _channel.invokeMethod<void>(
      'openDialer',
      <String, dynamic>{
        'phoneNumber': phoneNumber,
      },
    );
  }

  @override
  Future<void> makeDirectCall(String phoneNumber) async {
    await _channel.invokeMethod<void>(
      'makeDirectCall',
      <String, dynamic>{
        'phoneNumber': phoneNumber,
      },
    );
  }

  CallPermissionStatus _parsePermissionStatus(String? value) {
    switch (value?.toLowerCase()) {
      case 'granted':
        return CallPermissionStatus.granted;

      case 'denied':
        return CallPermissionStatus.denied;

      case 'permanently_denied':
      case 'permanentlydenied':
      case 'permanent_denial':
        return CallPermissionStatus.permanentlyDenied;

      case 'restricted':
        return CallPermissionStatus.restricted;

      case 'unavailable':
      default:
        return CallPermissionStatus.unavailable;
    }
  }
}

/// Main calling service used by the Communication feature.
class CallsService {
  CallsService({
    CallsPlatform? platform,
  }) : _platform = platform ?? MethodChannelCallsPlatform();

  final CallsPlatform _platform;

  /// Checks whether direct calling permission is available.
  ///
  /// Opening the dialer does not require this permission.
  Future<CallPermissionStatus> checkCallPermission() async {
    try {
      return await _platform.checkCallPermission();
    } catch (_) {
      return CallPermissionStatus.unavailable;
    }
  }

  /// Requests permission for direct calling.
  ///
  /// Only request this when the user chooses the direct-call feature.
  Future<CallPermissionStatus> requestCallPermission() async {
    try {
      return await _platform.requestCallPermission();
    } catch (_) {
      return CallPermissionStatus.unavailable;
    }
  }

  /// Opens the Android dialer with the supplied number.
  ///
  /// This is the default and recommended calling action.
  Future<CallOperationResult> openDialer(String phoneNumber) async {
    final normalizedNumber = _normalizePhoneNumber(phoneNumber);

    if (normalizedNumber == null) {
      return CallOperationResult.failure(
        status: CallOperationStatus.invalidNumber,
        message: 'Please enter a valid phone number.',
      );
    }

    try {
      final available = await _platform.canOpenDialer();

      if (!available) {
        return CallOperationResult.failure(
          status: CallOperationStatus.platformUnavailable,
          message: 'The phone dialer is not available on this device.',
          phoneNumber: normalizedNumber,
          actionType: CallActionType.dialer,
        );
      }

      await _platform.openDialer(normalizedNumber);

      return CallOperationResult.success(
        phoneNumber: normalizedNumber,
        actionType: CallActionType.dialer,
      );
    } on MissingPluginException {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformUnavailable,
        message: 'Calling functionality is not connected to Android yet.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.dialer,
      );
    } on PlatformException catch (error) {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformError,
        message: error.message ?? 'Unable to open the phone dialer.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.dialer,
        errorCode: error.code,
      );
    } catch (error) {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformError,
        message: 'Unable to open the phone dialer.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.dialer,
        errorCode: error.runtimeType.toString(),
      );
    }
  }

  /// Makes a direct call.
  ///
  /// The caller must explicitly confirm the call before invoking this method.
  /// This method never silently starts a call. The Android implementation must
  /// independently check CALL_PHONE permission immediately before ACTION_CALL.
  Future<CallOperationResult> makeDirectCall({
    required String phoneNumber,
    required bool userConfirmed,
  }) async {
    final normalizedNumber = _normalizePhoneNumber(phoneNumber);

    if (normalizedNumber == null) {
      return CallOperationResult.failure(
        status: CallOperationStatus.invalidNumber,
        message: 'Please enter a valid phone number.',
      );
    }

    if (!userConfirmed) {
      return CallOperationResult.failure(
        status: CallOperationStatus.userCancelled,
        message: 'Direct calling was not confirmed.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.directCall,
      );
    }

    try {
      final permission = await _platform.checkCallPermission();

      if (permission != CallPermissionStatus.granted) {
        final status = switch (permission) {
          CallPermissionStatus.permanentlyDenied =>
          CallOperationStatus.permissionPermanentlyDenied,
          CallPermissionStatus.unavailable =>
          CallOperationStatus.platformUnavailable,
          _ => CallOperationStatus.permissionDenied,
        };

        final message = switch (permission) {
          CallPermissionStatus.permanentlyDenied =>
          'Phone permission is disabled. Enable it in Android settings.',
          CallPermissionStatus.unavailable =>
          'Direct calling permission is unavailable on this device.',
          CallPermissionStatus.restricted =>
          'Direct calling is restricted on this device.',
          CallPermissionStatus.denied =>
          'Phone permission is required for direct calling.',
          CallPermissionStatus.granted => 'Phone permission is available.',
        };

        return CallOperationResult.failure(
          status: status,
          message: message,
          phoneNumber: normalizedNumber,
          actionType: CallActionType.directCall,
        );
      }

      await _platform.makeDirectCall(normalizedNumber);

      return CallOperationResult.success(
        phoneNumber: normalizedNumber,
        actionType: CallActionType.directCall,
      );
    } on MissingPluginException {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformUnavailable,
        message: 'Direct calling is not connected to Android yet.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.directCall,
      );
    } on PlatformException catch (error) {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformError,
        message: error.message ?? 'Unable to make the call.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.directCall,
        errorCode: error.code,
      );
    } catch (error) {
      return CallOperationResult.failure(
        status: CallOperationStatus.platformError,
        message: 'Unable to make the call.',
        phoneNumber: normalizedNumber,
        actionType: CallActionType.directCall,
        errorCode: error.runtimeType.toString(),
      );
    }
  }

  /// Opens the dialer for a saved contact.
  Future<CallOperationResult> callContact(ContactModel contact) {
    final phoneNumber = contact.primaryPhoneNumber;

    if (phoneNumber == null || phoneNumber.trim().isEmpty) {
      return Future.value(
        CallOperationResult.failure(
          status: CallOperationStatus.invalidNumber,
          message: 'This contact does not have a phone number.',
        ),
      );
    }

    return openDialer(phoneNumber);
  }

  /// Directly calls a saved contact after explicit confirmation.
  Future<CallOperationResult> directCallContact({
    required ContactModel contact,
    required bool userConfirmed,
  }) {
    final phoneNumber = contact.primaryPhoneNumber;

    if (phoneNumber == null || phoneNumber.trim().isEmpty) {
      return Future.value(
        CallOperationResult.failure(
          status: CallOperationStatus.invalidNumber,
          message: 'This contact does not have a phone number.',
        ),
      );
    }

    return makeDirectCall(
      phoneNumber: phoneNumber,
      userConfirmed: userConfirmed,
    );
  }

  /// Validates and normalizes a phone number.
  ///
  /// Preserves a leading + for international numbers.
  /// Does not attempt to infer a country code.
  String? _normalizePhoneNumber(String input) {
    final value = input.trim();

    if (value.isEmpty) return null;

    // Accept common human-readable separators, but reject letters and other
    // characters rather than silently turning malformed input into a number.
    if (!RegExp(r'^\+?[0-9\s().-]+$').hasMatch(value)) {
      return null;
    }

    final hasLeadingPlus = value.startsWith('+');
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');

    // E.164 supports up to 15 digits. Do not infer or append a country code.
    if (digits.length < 3 || digits.length > 15) {
      return null;
    }

    return hasLeadingPlus ? '+$digits' : digits;
  }
}