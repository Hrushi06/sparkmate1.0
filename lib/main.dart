import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sparkmate/services/profile_link_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'screens/auth_gate.dart';
import 'screens/onboarding_screen.dart';
import 'screens/launch_animation_screen.dart';
import 'services/revenue_cat_service.dart';
import 'providers/theme_provider.dart';
import 'services/app_navigator.dart';
import 'services/incoming_call_service.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(
    RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Incoming call while the app is closed: show the ringing call screen.
  final type = message.data['type'];
  if (type == 'call' || type == 'call_ended') {
    await IncomingCallService.handlePush(message.data);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // No debug logging in store builds.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Crash reports go to Firebase Crashlytics in release builds only.
  await FirebaseCrashlytics.instance
      .setCrashlyticsCollectionEnabled(kReleaseMode);
  FlutterError.onError = (FlutterErrorDetails details) {
    if (kReleaseMode) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    } else {
      FlutterError.dumpErrorToConsole(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kReleaseMode) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    }
    return kReleaseMode;
  };

  // App Check proves calls come from the real app (Play Integrity /
  // App Attest). Debug builds print a debug token to register in the
  // Firebase console. Enforcement is switched on in the console.
  await FirebaseAppCheck.instance.activate(
    androidProvider:
        kReleaseMode ? AndroidProvider.playIntegrity : AndroidProvider.debug,
    appleProvider:
        kReleaseMode ? AppleProvider.appAttest : AppleProvider.debug,
  );

  FirebaseMessaging.onBackgroundMessage(
    _firebaseMessagingBackgroundHandler,
  );

  // Accept / Decline on the native incoming-call screen.
  await IncomingCallService.init();

  // Initialize RevenueCat for in-app purchases
  await RevenueCatService.init();

  // Shared profile links (QR codes, messages).
  ProfileLinkService.start();

  // Check if onboarding already done
  final prefs = await SharedPreferences.getInstance();
  final onboardingDone = prefs.getBool('onboarding_done') ?? false;

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeProvider(),
      child: SparkMateApp(showOnboarding: !onboardingDone),
    ),
  );
}

class SparkMateApp extends StatelessWidget {
  final bool showOnboarding;
  const SparkMateApp({super.key, required this.showOnboarding});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'SparkMate',
          themeMode: themeProvider.themeMode,
          theme: ThemeProvider.lightTheme,
          darkTheme: ThemeProvider.darkTheme,
          home: LaunchAnimationScreen(
            next: showOnboarding
                ? const OnboardingScreen()
                : const AuthGate(),
          ),
        );
      },
    );
  }
}