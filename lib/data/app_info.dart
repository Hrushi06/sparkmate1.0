/// App-wide constants shown in Settings.
class AppInfo {
  AppInfo._();

  /// Keep in step with `version:` in pubspec.yaml.
  static const String version = "1.0.0";
  static const String build = "1";

  /// SparkMate's Instagram page, opened from Settings → Community.
  static const String instagramUrl = "https://www.instagram.com/sparkmate_official/";

  /// Public contact for support, privacy, and child safety.
  static const String supportEmail = "sparkmate.official@gmail.com";

  /// Public legal pages (hosting/*.html), linked from the Play listing.
  static const String privacyUrl = "https://$linkHost/privacy";
  static const String termsUrl = "https://$linkHost/terms";
  static const String childSafetyUrl = "https://$linkHost/child-safety";
  static const String deleteAccountUrl = "https://$linkHost/delete-account";

  /// Public link to a profile, used by Share profile and its QR code.
  /// Served by Firebase Hosting (hosting/u.html); the app opens it via app_links.
  static String profileLink(String uid) => "https://$linkHost/u/$uid";

  /// Firebase Hosting domain for shared links (also in AndroidManifest).
  static const String linkHost = "sparkmate1.web.app";
}
