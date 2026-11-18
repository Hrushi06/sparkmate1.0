import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DeviceSafetyService {
  static final DeviceSafetyService _instance = DeviceSafetyService._internal();
  factory DeviceSafetyService() => _instance;
  DeviceSafetyService._internal();

  String? _cachedDeviceId;

  /// Retrieves a unique device identifier
  Future<String> getDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId!;

    final deviceInfo = DeviceInfoPlugin();
    String deviceId = 'unknown_device';

    try {
      if (kIsWeb) {
        final webInfo = await deviceInfo.webBrowserInfo;
        deviceId = webInfo.vendor! + webInfo.userAgent! + webInfo.hardwareConcurrency.toString();
      } else if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        // androidId is considered mostly unique
        deviceId = androidInfo.id;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceId = iosInfo.identifierForVendor ?? 'unknown_ios';
      }
    } catch (e) {
      debugPrint("Error getting device ID: $e");
    }

    _cachedDeviceId = deviceId;
    return deviceId;
  }

  /// Links this device to the signed-in account (stored hashed, server-side).
  /// Signs the user out if the device is banned or over the account limit.
  Future<void> bindDeviceToUser(String uid) async {
    final deviceId = await getDeviceId();
    if (deviceId.contains('unknown')) return;
    Map<String, dynamic> result;
    try {
      result = await Backend.call('registerDevice', {'deviceId': deviceId});
    } catch (e) {
      debugPrint("Error registering device: $e");
      return; // Don't lock people out if the check itself fails.
    }
    if (result['allowed'] == false) {
      await FirebaseAuth.instance.signOut();
      throw _deviceError(result['reason'] as String?);
    }
  }

  /// Duplicate-account check before sign-up. Throws if the device is
  /// banned or has hit the account limit.
  Future<void> checkDeviceEligibility() async {
    final deviceId = await getDeviceId();
    if (deviceId.contains('unknown')) return; // Can't reliably check

    Map<String, dynamic> result;
    try {
      result = await Backend.call('checkDevice', {'deviceId': deviceId});
    } catch (e) {
      debugPrint("Error checking device eligibility: $e");
      return;
    }
    if (result['allowed'] == false) {
      throw _deviceError(result['reason'] as String?);
    }
  }

  FirebaseAuthException _deviceError(String? reason) => reason == 'device-banned'
      ? FirebaseAuthException(
          code: 'device-banned',
          message:
              'A banned account is associated with this device. You cannot create a new account.',
        )
      : FirebaseAuthException(
          code: 'device-blocked',
          message:
              'Too many accounts have been created from this device. For safety reasons, further sign-ups are blocked.',
        );
}
