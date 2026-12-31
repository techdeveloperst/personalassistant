import 'package:flutter/services.dart';

import '../models/contact_model.dart';

/// WhatsApp application variants supported by Kutty.
enum WhatsAppAppType {
  regular,
  business,
}

/// Result status for WhatsApp operations.
enum WhatsAppOperationStatus {
  success,
  invalidPhoneNumber,
  emptyMessage,
  appNotInstalled,
  noCompatibleApp,
  userCancelled,
  platformUnavailable,
  platformError,
  unsupported,
}

/// Result returned by WhatsAppService.
class WhatsAppOperationResult {
  const WhatsAppOperationResult({
    required this.status,
    required this.message,
    this.phoneNumber,
    this.appType,
    this.errorCode,
  });

  final WhatsAppOperationStatus status;
  final String message;
  final String? phoneNumber;
  final WhatsAppAppType? appType;
  final String? errorCode;

  bool get isSuccess => status == WhatsAppOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory WhatsAppOperationResult.success({
    required String phoneNumber,
    required WhatsAppAppType appType,
    String? message,
  }) {
    return WhatsAppOperationResult(
      status: WhatsAppOperationStatus.success,
      phoneNumber: phoneNumber,
      appType: appType,
      message: message ?? 'WhatsApp opened successfully.',
    );
  }

  factory WhatsAppOperationResult.failure({
    required WhatsAppOperationStatus status,
    required String message,
    String? phoneNumber,
    WhatsAppAppType? appType,
    String? errorCode,
  }) {
    return WhatsAppOperationResult(
      status: status,
      message: message,
      phoneNumber: phoneNumber,
      appType: appType,
      errorCode: errorCode,
    );
  }
}

/// Contract for the native WhatsApp integration.
abstract class WhatsAppPlatform {
  Future<bool> isWhatsAppInstalled({
    required WhatsAppAppType appType,
  });

  Future<void> openWhatsAppChat({
    required String phoneNumber,
    String? message,
    required WhatsAppAppType appType,
  });
}

/// Android MethodChannel implementation.
///
/// Kotlin must implement:
/// - isWhatsAppInstalled
/// - openWhatsAppChat
class MethodChannelWhatsAppPlatform implements WhatsAppPlatform {
  MethodChannelWhatsAppPlatform({
    MethodChannel? channel,
  }) : _channel = channel ??
      const MethodChannel(
        'com.personalassistant.kutty/whatsapp',
      );

  final MethodChannel _channel;

  @override
  Future<bool> isWhatsAppInstalled({
    required WhatsAppAppType appType,
  }) async {
    try {
      return await _channel.invokeMethod<bool>(
        'isWhatsAppInstalled',
        <String, dynamic>{
          'appType': _appTypeToNative(appType),
        },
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
  Future<void> openWhatsAppChat({
    required String phoneNumber,
    String? message,
    required WhatsAppAppType appType,
  }) async {
    await _channel.invokeMethod<void>(
      'openWhatsAppChat',
      <String, dynamic>{
        'phoneNumber': phoneNumber,
        'message': message,
        'appType': _appTypeToNative(appType),
      },
    );
  }

  String _appTypeToNative(WhatsAppAppType appType) {
    switch (appType) {
      case WhatsAppAppType.regular:
        return 'regular';
      case WhatsAppAppType.business:
        return 'business';
    }
  }
}

/// Service responsible for preparing and opening WhatsApp chats.
///
/// This service does not send messages automatically.
///
/// It opens WhatsApp with a phone number and, optionally, a
/// prefilled message. The user must review and send the message
/// inside WhatsApp.
class WhatsAppService {
  WhatsAppService({
    WhatsAppPlatform? platform,
  }) : _platform = platform ?? MethodChannelWhatsAppPlatform();

  final WhatsAppPlatform _platform;

  /// Checks whether regular WhatsApp is installed.
  Future<bool> isWhatsAppInstalled() async {
    return _isInstalled(WhatsAppAppType.regular);
  }

  /// Checks whether WhatsApp Business is installed.
  Future<bool> isWhatsAppBusinessInstalled() async {
    return _isInstalled(WhatsAppAppType.business);
  }

  Future<bool> _isInstalled(WhatsAppAppType appType) async {
    try {
      return await _platform.isWhatsAppInstalled(
        appType: appType,
      );
    } catch (_) {
      return false;
    }
  }

  /// Opens a WhatsApp chat without a prefilled message.
  ///
  /// The user can type and send the message inside WhatsApp.
  Future<WhatsAppOperationResult> openChat({
    required String phoneNumber,
    WhatsAppAppType appType = WhatsAppAppType.regular,
  }) async {
    final normalizedPhone = _normalizePhoneNumber(phoneNumber);

    if (normalizedPhone == null) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.invalidPhoneNumber,
        message: 'Please provide a valid phone number with country code.',
      );
    }

    return _openChat(
      phoneNumber: normalizedPhone,
      appType: appType,
    );
  }

  /// Opens a WhatsApp chat with a prefilled message.
  ///
  /// This does not send the message automatically.
  Future<WhatsAppOperationResult> openChatWithMessage({
    required String phoneNumber,
    required String message,
    WhatsAppAppType appType = WhatsAppAppType.regular,
  }) async {
    final normalizedPhone = _normalizePhoneNumber(phoneNumber);

    if (normalizedPhone == null) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.invalidPhoneNumber,
        message: 'Please provide a valid phone number with country code.',
      );
    }

    final normalizedMessage = message.trim();

    if (normalizedMessage.isEmpty) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.emptyMessage,
        message: 'Please enter a message before opening WhatsApp.',
        phoneNumber: normalizedPhone,
        appType: appType,
      );
    }

    return _openChat(
      phoneNumber: normalizedPhone,
      message: normalizedMessage,
      appType: appType,
    );
  }

  /// Opens WhatsApp for a saved contact.
  Future<WhatsAppOperationResult> openContactChat({
    required ContactModel contact,
    WhatsAppAppType appType = WhatsAppAppType.regular,
  }) async {
    final phoneNumber = contact.primaryPhoneNumber;

    if (phoneNumber == null || phoneNumber.trim().isEmpty) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.invalidPhoneNumber,
        message: 'This contact does not have a phone number.',
      );
    }

    return openChat(
      phoneNumber: phoneNumber,
      appType: appType,
    );
  }

  /// Opens WhatsApp for a saved contact with a prefilled message.
  Future<WhatsAppOperationResult> messageContact({
    required ContactModel contact,
    required String message,
    WhatsAppAppType appType = WhatsAppAppType.regular,
  }) async {
    final phoneNumber = contact.primaryPhoneNumber;

    if (phoneNumber == null || phoneNumber.trim().isEmpty) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.invalidPhoneNumber,
        message: 'This contact does not have a phone number.',
      );
    }

    return openChatWithMessage(
      phoneNumber: phoneNumber,
      message: message,
      appType: appType,
    );
  }

  /// Common implementation for opening a WhatsApp chat.
  Future<WhatsAppOperationResult> _openChat({
    required String phoneNumber,
    String? message,
    required WhatsAppAppType appType,
  }) async {
    try {
      final installed = await _platform.isWhatsAppInstalled(
        appType: appType,
      );

      if (!installed) {
        return WhatsAppOperationResult.failure(
          status: WhatsAppOperationStatus.appNotInstalled,
          message: appType == WhatsAppAppType.regular
              ? 'WhatsApp is not installed on this device.'
              : 'WhatsApp Business is not installed on this device.',
          phoneNumber: phoneNumber,
          appType: appType,
        );
      }

      await _platform.openWhatsAppChat(
        phoneNumber: phoneNumber,
        message: message,
        appType: appType,
      );

      return WhatsAppOperationResult.success(
        phoneNumber: phoneNumber,
        appType: appType,
        message: message == null
            ? 'WhatsApp chat opened successfully.'
            : 'WhatsApp opened with your prepared message. Review and send it there.',
      );
    } on MissingPluginException catch (error) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.platformUnavailable,
        message: 'WhatsApp integration is not connected to Android yet.',
        phoneNumber: phoneNumber,
        appType: appType,
        errorCode: error.toString(),
      );
    } on PlatformException catch (error) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.platformError,
        message: error.message ?? 'Unable to open WhatsApp.',
        phoneNumber: phoneNumber,
        appType: appType,
        errorCode: error.code,
      );
    } catch (error) {
      return WhatsAppOperationResult.failure(
        status: WhatsAppOperationStatus.platformError,
        message: 'Something went wrong while opening WhatsApp.',
        phoneNumber: phoneNumber,
        appType: appType,
        errorCode: error.runtimeType.toString(),
      );
    }
  }

  /// Normalizes an international phone number.
  ///
  /// Important:
  /// - A country code is required.
  /// - A leading + is optional.
  /// - Spaces, hyphens and brackets are removed.
  /// - No country code is guessed automatically.
  String? _normalizePhoneNumber(String input) {
    final value = input.trim();

    if (value.isEmpty) return null;

    // Accept a leading plus and common formatting characters only.
    // Reject alphabetic input rather than silently converting it.
    if (!RegExp(r'^\+[0-9\s().-]+$').hasMatch(value)) {
      return null;
    }

    // WhatsApp click-to-chat requires an international number.
    // Reject local numbers rather than guessing the country code.
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.length < 7 || digits.length > 15) {
      return null;
    }

    // The first digit after the + is the country calling code; a leading
    // zero is not valid for this international representation.
    if (digits.startsWith('0')) {
      return null;
    }

    return digits;
  }
}
