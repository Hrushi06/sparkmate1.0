import 'dart:io';

import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Service that wraps the RevenueCat purchases_flutter SDK for managing
/// in-app subscriptions and purchases in SparkMate.
class RevenueCatService {
  // ── API Keys ───────────────────────────────────────────────────────────
  // Public SDK keys from https://app.revenuecat.com → Project → API Keys.
  // Passed at build time so they never sit in git:
  //   flutter build appbundle --dart-define=REVENUECAT_GOOGLE_KEY=goog_xxx
  static const String _appleApiKey =
      String.fromEnvironment('REVENUECAT_APPLE_KEY');
  static const String _googleApiKey =
      String.fromEnvironment('REVENUECAT_GOOGLE_KEY');

  /// The RevenueCat entitlement identifier configured in the dashboard.
  static const String _premiumEntitlementId = 'premium';

  // ── Mock Mode Check ───────────────────────────────────────────────────
  /// True when no key was supplied for this platform: purchases are off.
  static bool get isMockMode =>
      (Platform.isIOS ? _appleApiKey : _googleApiKey).isEmpty;

  // ── 1. Initialization ─────────────────────────────────────────────────

  /// Initialize RevenueCat SDK. Call this once from `main()` after
  /// Firebase has been initialized.
  static Future<void> init() async {
    if (isMockMode) {
      debugPrint('RevenueCatService: Mock mode active. Skipping SDK configuration.');
      return;
    }
    try {
      // Enable verbose logging in debug builds for easier troubleshooting.
      if (kDebugMode) {
        await Purchases.setLogLevel(LogLevel.debug);
      }

      // Pick the correct API key based on platform.
      final apiKey = Platform.isIOS ? _appleApiKey : _googleApiKey;

      final configuration = PurchasesConfiguration(apiKey);
      await Purchases.configure(configuration);

      debugPrint('RevenueCatService: SDK configured successfully.');

      // If a Firebase user is already signed in, associate them with
      // RevenueCat so their purchase history follows them across devices.
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await syncUser(user.uid);
      }
    } catch (e) {
      debugPrint('RevenueCatService: init() error — $e');
    }
  }

  // ── 2. Fetch Offerings ────────────────────────────────────────────────

  /// Retrieve the available subscription / purchase packages configured
  /// in the RevenueCat dashboard.
  static Future<Offerings?> fetchOfferings() async {
    try {
      final offerings = await Purchases.getOfferings();
      debugPrint(
        'RevenueCatService: Fetched offerings — '
        'current: ${offerings.current?.identifier ?? 'none'}',
      );
      return offerings;
    } catch (e) {
      debugPrint('RevenueCatService: fetchOfferings() error — $e');
      return null;
    }
  }

  // ── 3. Purchase a Package ─────────────────────────────────────────────

  /// Attempt to purchase [package]. Returns `true` when the user is
  /// now premium, `false` otherwise (including user cancellation).
  static Future<bool> purchasePackage(Package package) async {
    try {
      final customerInfo = await Purchases.purchasePackage(package);

      final isPremium = customerInfo
              .entitlements
              .all[_premiumEntitlementId]
              ?.isActive ==
          true;

      if (isPremium) {
        debugPrint(
          'RevenueCatService: Purchase successful — '
          'package: ${package.identifier}',
        );
        // Firestore is updated by the revenueCatWebhook Cloud Function.
      }

      return isPremium;
    } on PlatformException catch (e) {
      // RevenueCat wraps errors in PlatformException. Check the error code
      // to handle user cancellation gracefully (no error log needed).
      final errorCode = PurchasesErrorHelper.getErrorCode(e);
      if (errorCode == PurchasesErrorCode.purchaseCancelledError) {
        debugPrint('RevenueCatService: Purchase cancelled by user.');
        return false;
      }
      debugPrint('RevenueCatService: purchasePackage() error — $e');
      return false;
    } catch (e) {
      debugPrint('RevenueCatService: purchasePackage() error — $e');
      return false;
    }
  }

  /// Buys a consumable (e.g. a boost). Returns `true` if the store charged
  /// the user; the server grants the item via the RevenueCat webhook.
  static Future<bool> purchaseConsumable(Package package) async {
    try {
      await Purchases.purchasePackage(package);
      return true;
    } on PlatformException catch (e) {
      final errorCode = PurchasesErrorHelper.getErrorCode(e);
      if (errorCode != PurchasesErrorCode.purchaseCancelledError) {
        debugPrint('RevenueCatService: purchaseConsumable() error — $e');
      }
      return false;
    }
  }

  // ── 4. Check Premium Status ───────────────────────────────────────────

  /// Query RevenueCat for the current user's premium status and sync the
  /// result to Firestore.
  static Future<bool> checkPremiumStatus() async {
    if (isMockMode) {
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null) {
          final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
          final isPremium = doc.data()?['isPremium'] == true;
          debugPrint('RevenueCatService (Mock): Premium status from Firestore — $isPremium');
          return isPremium;
        }
      } catch (e) {
        debugPrint('RevenueCatService (Mock): checkPremiumStatus() error — $e');
      }
      return false;
    }
    try {
      final customerInfo = await Purchases.getCustomerInfo();
      final isPremium = customerInfo
              .entitlements
              .all[_premiumEntitlementId]
              ?.isActive ==
          true;

      debugPrint('RevenueCatService: Premium status — $isPremium');

      return isPremium;
    } catch (e) {
      debugPrint('RevenueCatService: checkPremiumStatus() error — $e');
      return false;
    }
  }

  // ── 5. Restore Purchases ──────────────────────────────────────────────

  /// Restore previous purchases (e.g. after re-install or device switch).
  /// Returns `true` if the premium entitlement was restored.
  static Future<bool> restorePurchases() async {
    if (isMockMode) {
      // Nothing to restore without a real store connection — and the app is
      // not allowed to grant premium itself.
      debugPrint('RevenueCatService (Mock): restore unavailable.');
      return false;
    }
    try {
      final customerInfo = await Purchases.restorePurchases();
      final isPremium = customerInfo
              .entitlements
              .all[_premiumEntitlementId]
              ?.isActive ==
          true;

      debugPrint('RevenueCatService: Restore result — isPremium: $isPremium');

      // Firestore is updated by the revenueCatWebhook Cloud Function.
      return isPremium;
    } catch (e) {
      debugPrint('RevenueCatService: restorePurchases() error — $e');
      return false;
    }
  }

  // ── 6. Sync User ──────────────────────────────────────────────────────

  /// Associate the given Firebase [uid] with RevenueCat so purchases are
  /// tied to the correct account.
  static Future<void> syncUser(String uid) async {
    if (isMockMode) return;
    try {
      await Purchases.logIn(uid);
      debugPrint('RevenueCatService: Logged in user — $uid');
    } catch (e) {
      debugPrint('RevenueCatService: syncUser() error — $e');
    }
  }

  // ── 7. Logout ─────────────────────────────────────────────────────────

  /// Log the current user out of RevenueCat. Call this alongside
  /// `FirebaseAuth.instance.signOut()`.
  static Future<void> logout() async {
    if (isMockMode) return;
    try {
      await Purchases.logOut();
      debugPrint('RevenueCatService: User logged out.');
    } catch (e) {
      debugPrint('RevenueCatService: logout() error — $e');
    }
  }
}
