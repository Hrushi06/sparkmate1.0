import 'package:cloud_functions/cloud_functions.dart';

/// Thin wrapper around SparkMate's Cloud Functions (region asia-south1).
///
/// Anything involving money, status, matching or other users' data goes
/// through here — the Firestore rules block the app from writing it directly.
class Backend {
  static final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'asia-south1');

  static Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic>? data,
  ]) async {
    final result = await _functions.httpsCallable(name).call(data ?? {});
    final value = result.data;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  /// Rounds a coordinate to 2 decimals (≈1.1 km). The Firestore rules reject
  /// anything more precise on the public profile.
  static double? coarse(double? value) =>
      value == null ? null : (value * 100).roundToDouble() / 100;
}
