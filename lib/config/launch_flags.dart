/// Switches that exist only while SparkMate is in testing.
///
/// Before the Play Store release, set every flag here back to its
/// launch value (noted on each one).
class LaunchFlags {
  /// Lets new users finish signup without adding photos.
  ///
  /// TESTING ONLY. Set to `false` before the Play Store release, which
  /// removes the "Skip for now" button from the photos step.
  static const bool allowSkipPhotos = false;

  /// Sells Premium through Razorpay instead of Google Play Billing.
  ///
  /// Keep `false`: Play policy requires Play Billing for digital goods.
  /// Only turn on after enrolling in User Choice Billing (India), which
  /// also needs Play Billing offered side by side.
  static const bool useRazorpay = false;
}
